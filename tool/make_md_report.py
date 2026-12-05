"""把 docs/plugin_node_bridge.md 渲染成分页 PNG，供中育图库上传。

用法：
    python tool/make_md_report.py
输出：
    docs/report/plugin_node_bridge/page-01.png ...
"""

from __future__ import annotations

import os
import re
import sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs", "plugin_node_bridge.md")
OUT_DIR = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "docs", "report", "plugin_node_bridge")
FOOTER = os.path.basename(SRC)
FONT = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"
MONO = r"C:\Windows\Fonts\consola.ttf"

W = 1400
H = 3600
MARGIN = 80
CONTENT = W - MARGIN * 2
BG = "#FFFFFF"
INK = "#1B1F2A"
MUTED = "#5B6472"
ACCENT = "#4F6BED"
CODE_BG = "#F3F5FA"
LINE = "#E3E7F0"


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_BOLD if bold else FONT, size)


def mono(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(MONO, size)


def clean(text: str) -> str:
    text = re.sub(r"!\[([^\]]*)\]\([^)]+\)", r"\1", text)
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)
    text = re.sub(r"<[^>]+>", "", text)
    text = text.replace("**", "").replace("`", "")
    return text.strip()


def wrap(text: str, fnt: ImageFont.FreeTypeFont, width: int) -> list[str]:
    lines: list[str] = []
    current = ""
    for char in text:
        if char == "\n":
            lines.append(current)
            current = ""
            continue
        if fnt.getlength(current + char) > width and current:
            lines.append(current)
            current = char
        else:
            current += char
    if current:
        lines.append(current)
    return lines or [""]


class Pager:
    def __init__(self):
        self.pages: list[Image.Image] = []
        self.page = None
        self.draw = None
        self.y = 0
        self.new_page()

    def new_page(self):
        self.page = Image.new("RGB", (W, H), BG)
        self.draw = ImageDraw.Draw(self.page)
        self.y = MARGIN
        self.pages.append(self.page)

    def fail_if_needed(self, height: int):
        if self.y + height > H - MARGIN:
            self.new_page()

    def text(self, x, y, s, fnt, fill=INK):
        self.draw.text((x, y), s, font=fnt, fill=fill)

    def paragraph(self, text, size=22, color=INK, indent=0, leading=32, gap=14):
        fnt = font(size)
        lines = wrap(text, fnt, CONTENT - indent)
        self.fail_if_needed(len(lines) * leading + gap)
        for line in lines:
            self.text(MARGIN + indent, self.y, line, fnt, color)
            self.y += leading
        self.y += gap

    def code(self, lines):
        # 代码块里也有中文/箭头，Consolas 会渲染成豆腐块，统一用微软雅黑。
        fnt = font(19)
        rendered: list[str] = []
        for line in lines:
            rendered.extend(wrap(line, fnt, CONTENT - 32) or [""])
        height = len(rendered) * 26 + 24
        self.fail_if_needed(height)
        self.draw.rounded_rectangle(
            (MARGIN, self.y, W - MARGIN, self.y + height),
            radius=10,
            fill=CODE_BG,
        )
        yy = self.y + 12
        for line in rendered:
            self.text(MARGIN + 16, yy, line, fnt, "#28303F")
            yy += 26
        self.y += height + 16

    def heading(self, text, level):
        size = {1: 38, 2: 30, 3: 25}.get(level, 24)
        fnt = font(size, True)
        color = ACCENT if level <= 2 else INK
        lines = wrap(clean(text), fnt, CONTENT)
        height = len(lines) * (size + 14) + 18
        self.fail_if_needed(height)
        for line in lines:
            self.text(MARGIN, self.y, line, fnt, color)
            self.y += size + 14
        if level == 1:
            self.draw.line((MARGIN, self.y, W - MARGIN, self.y), fill=ACCENT, width=3)
            self.y += 12
        self.y += 8

    def bullets(self, text, indent=24):
        fnt = font(22)
        lines = wrap(clean(text), fnt, CONTENT - indent - 18)
        self.fail_if_needed(len(lines) * 32 + 8)
        self.draw.ellipse(
            (MARGIN + indent, self.y + 12, MARGIN + indent + 8, self.y + 20),
            fill=ACCENT,
        )
        for line in lines:
            self.text(MARGIN + indent + 20, self.y, line, fnt, INK)
            self.y += 32
        self.y += 6

    def quote(self, text):
        fnt = font(21)
        lines = wrap(clean(text), fnt, CONTENT - 28)
        self.fail_if_needed(len(lines) * 30 + 16)
        self.draw.rounded_rectangle(
            (MARGIN, self.y, MARGIN + 4, self.y + len(lines) * 30),
            radius=2,
            fill=ACCENT,
        )
        for line in lines:
            self.text(MARGIN + 22, self.y, line, fnt, MUTED)
            self.y += 30
        self.y += 14

    def divider(self):
        self.y += 10
        self.fail_if_needed(20)
        self.draw.line((MARGIN, self.y, W - MARGIN, self.y), fill=LINE, width=2)
        self.y += 22

    def table(self, rows):
        if not rows:
            return
        cols = max(len(r) for r in rows)
        col_w = CONTENT / cols
        fnt = font(20)
        header = font(20, True)
        heights = []
        for i, row in enumerate(rows):
            cells = [wrap(clean(c), header if i == 0 else fnt, col_w - 20) for c in row]
            heights.append(max(len(c) for c in cells) * 28 + 16)
        total = sum(heights)
        self.fail_if_needed(total + 12)
        top = self.y
        self.draw.rectangle(
            (MARGIN, top, W - MARGIN, top + heights[0]),
            fill="#EEF1FF",
        )
        for i, row in enumerate(rows):
            x = MARGIN
            for j in range(cols):
                cell = row[j] if j < len(row) else ""
                lines = wrap(clean(cell), header if i == 0 else fnt, col_w - 20)
                yy = self.y + 8
                for line in lines:
                    self.text(x + 10, yy, line, header if i == 0 else fnt, INK)
                    yy += 28
                if j > 0:
                    self.draw.line((x, self.y, x, self.y + heights[i]), fill=LINE, width=1)
                x += col_w
            self.y += heights[i]
            self.draw.line((MARGIN, self.y, W - MARGIN, self.y), fill=LINE, width=1)
        self.draw.rectangle((MARGIN, top, W - MARGIN, self.y), outline=LINE, width=1)
        self.y += 18

    def save(self):
        os.makedirs(OUT_DIR, exist_ok=True)
        for old in os.listdir(OUT_DIR):
            if old.startswith("page-") and old.endswith(".png"):
                os.remove(os.path.join(OUT_DIR, old))
        total = len(self.pages)
        for i, page in enumerate(self.pages, start=1):
            draw = ImageDraw.Draw(page)
            draw.text(
                (MARGIN, H - 52),
                f"{FOOTER}  ·  {i} / {total}",
                font=font(18),
                fill=MUTED,
            )
            page.save(os.path.join(OUT_DIR, f"page-{i:02d}.png"), "PNG")
        print(f"{total} pages -> {OUT_DIR}")


def main():
    with open(SRC, encoding="utf-8") as handle:
        lines = handle.read().splitlines()

    pager = Pager()
    i = 0
    paragraph: list[str] = []

    def flush():
        nonlocal paragraph
        if paragraph:
            pager.paragraph(clean(" ".join(paragraph)))
            paragraph = []

    while i < len(lines):
        line = lines[i]
        stripped = line.strip()

        if stripped.startswith("```"):
            flush()
            i += 1
            block = []
            while i < len(lines) and not lines[i].strip().startswith("```"):
                block.append(lines[i])
                i += 1
            pager.code(block)
            i += 1
            continue

        if stripped.startswith("|"):
            flush()
            rows = []
            header_cols = None
            while i < len(lines) and lines[i].strip().startswith("|"):
                cells = [c.strip() for c in lines[i].strip().strip("|").split("|")]
                if not all(re.fullmatch(r":?-{2,}:?", c) for c in cells if c):
                    if header_cols is None:
                        header_cols = len(cells)
                    elif len(cells) > header_cols:
                        # 单元格里出现未转义的 |，合并回最后一列，避免列错位。
                        cells = cells[: header_cols - 1] + [
                            "|".join(cells[header_cols - 1 :])
                        ]
                    rows.append(cells)
                i += 1
            pager.table(rows)
            continue

        if not stripped:
            flush()
            i += 1
            continue

        if stripped.startswith("#"):
            flush()
            level = len(stripped) - len(stripped.lstrip("#"))
            pager.heading(stripped[level:].strip(), level)
        elif stripped.startswith(">"):
            flush()
            pager.quote(stripped[1:].strip())
        elif stripped in ("---", "***"):
            flush()
            pager.divider()
        elif stripped.startswith("- ") or stripped.startswith("* "):
            flush()
            pager.bullets(stripped[2:])
        elif re.match(r"^\d+\.\s", stripped):
            flush()
            pager.bullets(re.sub(r"^\d+\.\s*", "", stripped), indent=8)
        else:
            paragraph.append(stripped)
        i += 1

    flush()
    pager.save()


if __name__ == "__main__":
    main()

