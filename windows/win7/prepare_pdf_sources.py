"""Regenerate the Win7 PDF sources from pdfx 2.11.1's Windows sources."""
from pathlib import Path
import sys

source, dest = map(Path, sys.argv[1:])
dest.mkdir(parents=True, exist_ok=True)
for name, before, after in [
    ("pdfx_plugin.cpp", "result->Success(mp);", "result->Success(flutter::EncodableValue(mp));"),
    ("pdfx.cpp", "throw std::exception(", "throw std::runtime_error("),
]:
    original = (source / name).read_bytes()
    if before.encode() not in original:
        raise ValueError(f"Unexpected upstream source: {name}")
    (dest / name).write_bytes(original.replace(before.encode(), after.encode()))
