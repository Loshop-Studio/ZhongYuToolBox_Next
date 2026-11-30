"""列出 PE 文件的导入 DLL（用于判断产物最低 Windows 版本）。"""
import struct
import sys
from pathlib import Path


def u16(b, o):
    return struct.unpack_from("<H", b, o)[0]


def u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


def u64(b, o):
    return struct.unpack_from("<Q", b, o)[0]


def imports(path: Path):
    b = path.read_bytes()
    if b[:2] != b"MZ":
        return []
    pe = u32(b, 0x3C)
    if b[pe:pe + 4] != b"PE\0\0":
        return []
    coff = pe + 4
    nsect = u16(b, coff + 2)
    optsize = u16(b, coff + 16)
    opt = coff + 20
    magic = u16(b, opt)
    if magic == 0x20B:      # PE32+
        dd = opt + 112
    elif magic == 0x10B:    # PE32
        dd = opt + 96
    else:
        return []
    imp_rva, imp_size = u32(b, dd + 8), u32(b, dd + 12)
    if not imp_rva:
        return []
    sect = opt + optsize
    secs = []
    for i in range(nsect):
        s = sect + i * 40
        va, vsize = u32(b, s + 12), u32(b, s + 8)
        raw = u32(b, s + 20)
        secs.append((va, max(vsize, u32(b, s + 16)), raw))

    def rva2off(rva):
        for va, vsize, raw in secs:
            if va <= rva < va + vsize:
                return raw + (rva - va)
        return None

    out, seen = [], set()
    off = rva2off(imp_rva)
    if off is None:
        return []
    while True:
        name_rva = u32(b, off + 12)
        if not name_rva:
            break
        no = rva2off(name_rva)
        if no is None:
            break
        end = b.index(b"\0", no)
        dll = b[no:end].decode("ascii", "replace")
        if dll.lower() not in seen:
            seen.add(dll.lower())
            out.append(dll)
        off += 20
    return sorted(out, key=str.lower)


def pe_imports_full(path: Path):
    """返回 [(dll, [func, ...]), ...]"""
    b = path.read_bytes()
    if b[:2] != b"MZ":
        return []
    pe = u32(b, 0x3C)
    if b[pe:pe + 4] != b"PE\0\0":
        return []
    coff = pe + 4
    nsect = u16(b, coff + 2)
    optsize = u16(b, coff + 16)
    opt = coff + 20
    magic = u16(b, opt)
    if magic == 0x20B:
        dd = opt + 112
        thunk_size = 8
    elif magic == 0x10B:
        dd = opt + 96
        thunk_size = 4
    else:
        return []
    imp_rva = u32(b, dd + 8)
    if not imp_rva:
        return []
    sect = opt + optsize
    secs = []
    for i in range(nsect):
        s = sect + i * 40
        va, vsize = u32(b, s + 12), u32(b, s + 8)
        raw = u32(b, s + 20)
        secs.append((va, max(vsize, u32(b, s + 16)), raw))

    def rva2off(rva):
        for va, vsize, raw in secs:
            if va <= rva < va + vsize:
                return raw + (rva - va)
        return None

    def cstr(rva):
        o = rva2off(rva)
        if o is None:
            return ""
        return b[o:b.index(b"\0", o)].decode("ascii", "replace")

    out, seen = [], set()
    off = rva2off(imp_rva)
    if off is None:
        return []
    while True:
        oft, _, _, name_rva, ft = struct.unpack_from("<IIIII", b, off)
        if not name_rva:
            break
        dll = cstr(name_rva)
        funcs = []
        thunk = rva2off(oft or ft)
        if thunk:
            while True:
                if thunk_size == 8:
                    v = u64(b, thunk)
                    thunk += 8
                else:
                    v = u32(b, thunk)
                    thunk += 4
                if not v:
                    break
                if v >> (thunk_size * 8 - 1):   # ordinal import
                    funcs.append(f"#{v & 0xFFFF}")
                else:
                    funcs.append(cstr((v & 0x7FFFFFFF) + 2))
        key = dll.lower()
        if key not in seen:
            seen.add(key)
            out.append((dll, funcs))
        else:
            for dll2, f2 in out:
                if dll2.lower() == key:
                    f2.extend(x for x in funcs if x not in f2)
                    break
        off += 20
    return out


SUSPECT_DLLS = (
    "api-ms-win-core-path-l1-1-0.dll",   # Win8+
    "shcore.dll",                         # Win8.1+
    "dcomp.dll",                          # Win8+
    "api-ms-win-core-winrt",
    "api-ms-win-shcore",
)

SUSPECT_FUNCS = (
    "GetSystemTimePreciseAsFileTime",     # Win8+
    "SetThreadDescription",               # Win10 1607+
    "GetThreadDescription",               # Win10 1607+
    "GetDpiForWindow",                    # Win10 1607+
    "SetProcessDpiAwarenessContext",      # Win10 1703+
    "WaitOnAddress",                      # Win8+
    "WakeByAddressSingle",                # Win8+
    "DiscardVirtualMemory",               # Win8.1+
    "GetOverlappedResultEx",              # Win8+
    "CreateFile2",                        # Win8+
    "PathCchCombine",                     # Win8+ (path api set)
    "RoInitialize",                       # Win8+
)


def scan(path: Path):
    hits = []
    for dll, funcs in pe_imports_full(path):
        if dll.lower() in SUSPECT_DLLS:
            hits.append(f"依赖 {dll}（Win8+ 才有的 API set）")
        for f in funcs:
            if f in SUSPECT_FUNCS:
                hits.append(f"{dll}!{f}")
    return hits


if __name__ == "__main__":
    args = sys.argv[1:]
    if args and args[0] == "--scan":
        for p in args[1:]:
            path = Path(p)
            hits = scan(path)
            status = "!! needs Win8+/Win10+" if hits else "OK"
            print(f"\n=== {path.name}  [{status}]")
            for h in hits:
                print(f"    {h}")
        sys.exit(0)
    for p in args:
        path = Path(p)
        print(f"\n=== {path.name}")
        for d in imports(path):
            print(f"    {d}")


