#!/usr/bin/env python3
"""把 installer/c.rtf（GBK 编码的安装协议）转成 App 内使用的纯文本资源。

运行时不读 RTF：`assets/legal/client_agreement.txt` 是生成物，随代码一起提交。
协议内容有改动时，改 `installer/c.rtf` 后重跑：

    python tool/legal/build_agreement.py

生成格式（供 lib/features/oobe/oobe_agreement.dart 解析）：

    中育Toolbox 客户端安装协议
    版本: 2.0
    生效日期: 2026 年 12 月 6 日
    ...
    ## 引言
    ...
    ## 第一条 定义
    ...

文件末尾以 `// ` 开头的行是生成说明，App 解析时会跳过。
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
RTF_PATH = REPO_ROOT / "installer" / "c.rtf"
OUT_PATH = REPO_ROOT / "assets" / "legal" / "client_agreement.txt"

# 整组丢弃的 RTF destination（`{\fonttbl ...}`、`{\*\generator ...}` 等）
SKIP_DESTINATIONS = {
    "fonttbl",
    "colortbl",
    "stylesheet",
    "info",
    "pict",
    "objdata",
    "object",
    "header",
    "headerl",
    "headerr",
    "headerf",
    "footer",
    "footerl",
    "footerr",
    "footerf",
    "generator",
    "listtable",
    "listoverridetable",
    "listtext",
    "rsidtbl",
    "xmlnstbl",
    "themedata",
    "colorschememapping",
    "datastore",
    "latentstyles",
    "mmathpr",
    "fldinst",
}

PARAGRAPH_WORDS = {"par", "pard", "line", "sect", "page"}


def extract_text(rtf: str) -> str:
    """按 RTF 语法抽纯文本（GBK 字节转中文、丢弃格式与字段指令）。"""
    out: list[str] = []
    pending_bytes = bytearray()
    skip_stack = [False]
    at_group_start = True
    i = 0
    length = len(rtf)

    def skipping() -> bool:
        return any(skip_stack)

    def flush_bytes() -> None:
        if not pending_bytes:
            return
        text = pending_bytes.decode("gbk", errors="replace")
        pending_bytes.clear()
        if not skipping():
            out.append(text)

    while i < length:
        char = rtf[i]

        if char == "{":
            flush_bytes()
            skip_stack.append(False)
            at_group_start = True
            i += 1
            continue

        if char == "}":
            flush_bytes()
            if len(skip_stack) > 1:
                skip_stack.pop()
            at_group_start = False
            i += 1
            continue

        if char == "\\":
            nxt = rtf[i + 1] if i + 1 < length else ""

            # \'hh：一个 GBK 字节
            if nxt == "'":
                hex_pair = rtf[i + 2 : i + 4]
                if len(hex_pair) == 2 and all(c in "0123456789abcdefABCDEF" for c in hex_pair):
                    pending_bytes.append(int(hex_pair, 16))
                    i += 4
                    at_group_start = False
                    continue

            # \\ \{ \}：转义字符
            if nxt in ("\\", "{", "}"):
                flush_bytes()
                if not skipping():
                    out.append(nxt)
                i += 2
                at_group_start = False
                continue

            # 行尾的 \ 只是续行
            if nxt in ("\r", "\n"):
                i += 2
                continue

            # \* 标记「这个组是目的地，可以整组忽略」
            if nxt == "*":
                flush_bytes()
                skip_stack[-1] = True
                i += 2
                continue

            match = re.match(r"\\([a-zA-Z]+)(-?\d+)? ?", rtf[i:])
            if match:
                flush_bytes()
                word = match.group(1).lower()
                param = match.group(2)
                i += match.end()

                if word == "*":
                    # 可忽略的 destination 标记
                    skip_stack[-1] = True
                    at_group_start = False
                    continue

                if at_group_start and word in SKIP_DESTINATIONS:
                    skip_stack[-1] = True
                elif at_group_start and word in ("field", "fldrslt"):
                    pass

                if word in PARAGRAPH_WORDS:
                    if not skipping():
                        out.append("\n")
                elif word == "tab":
                    if not skipping():
                        out.append("\t")
                elif word == "u" and param is not None:
                    if not skipping():
                        out.append(chr(int(param) % 65536))

                at_group_start = False
                continue

            # 其它反斜杠序列：忽略
            flush_bytes()
            i += 2
            at_group_start = False
            continue

        # 原始 CR/LF 在 RTF 里只是排版，丢弃
        if char in "\r\n":
            flush_bytes()
            i += 1
            continue

        if not skipping():
            pending_bytes.append(ord(char) & 0xFF)
        i += 1
        at_group_start = False

    flush_bytes()
    return "".join(out)


def paragraphs(text: str) -> list[str]:
    """一行一段：解析器产出的换行都来自 \\par，是真正的段落边界。"""
    blocks: list[str] = []
    for raw in text.split("\n"):
        line = re.sub(r"[ \t\u3000]+", " ", raw).strip()
        # 丢掉只剩空白 / 零宽字符的行
        if not re.search(r"[\w\u4e00-\u9fff]", line):
            continue
        blocks.append(line)
    return blocks


SECTION_RE = re.compile(r"^(引言|第[一二三四五六七八九十百]+条)(\s|$)")


def format_document(blocks: list[str]) -> list[str]:
    result: list[str] = []
    if not blocks:
        return result

    title = blocks[0]
    result.append(title)

    index = 1
    meta: list[str] = []
    while index < len(blocks) and not SECTION_RE.match(blocks[index]):
        meta.append(blocks[index])
        index += 1

    version = ""
    date = ""
    for line in meta:
        if line.startswith("文档版本"):
            version = line.split(":", 1)[-1].strip().lstrip("vV")
        elif line.startswith("生效日期"):
            date = line.split(":", 1)[-1].strip()

    if version:
        result.append(f"版本: {version}")
    if date:
        result.append(f"生效日期: {date}")

    seen_website = False
    for line in meta:
        if line.startswith("文档版本") or line.startswith("生效日期"):
            continue
        # 协议里「项目主页」后面还跟了一个裸链接，就是官网
        if line.startswith("http") and not seen_website:
            seen_website = True
            result.append(f"官网: {line}")
            continue
        result.append(line)

    in_list = False
    for block in blocks[index:]:
        if SECTION_RE.match(block):
            result.append("")
            result.append(f"## {block}")
            in_list = False
            continue

        # 列举条款：句子以「:」开头列举，后面几条以分号结尾，最后一条以句号收尾。
        if in_list and not block.startswith("特别提示"):
            result.append(f"- {block}")
            if not block.endswith(";"):
                in_list = False
            continue

        result.append(block)
        in_list = block.endswith(":") or block.endswith("：")

    return result


def main() -> int:
    raw = RTF_PATH.read_bytes()
    text = extract_text(raw.decode("latin-1"))
    blocks = paragraphs(text)
    lines = format_document(blocks)
    if not lines:
        print("没有从 RTF 里抽到正文", file=sys.stderr)
        return 1

    lines.append("")
    lines.append("// 本文件由 tool/legal/build_agreement.py 从 installer/c.rtf 生成，请勿手改。")
    lines.append("// 重新生成：python tool/legal/build_agreement.py")

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")

    headings = [line for line in lines if line.startswith("## ")]
    print(f"已写入 {OUT_PATH.relative_to(REPO_ROOT)}：{len(lines)} 行，"
          f"{len(headings)} 个小标题，正文 {sum(len(x) for x in lines)} 字符")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
