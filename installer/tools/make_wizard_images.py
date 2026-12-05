"""生成 Inno Setup 左侧欢迎图（MD3E 风格）。

用法：python installer/tools/make_wizard_images.py
产物（installer/assets/）：
  wizard-164x314.png / wizard-328x628.png    左侧欢迎图（1x / 2x）
  wizard-small-55x55.png / wizard-small-110x110.png  右上角小图（1x / 2x）

配色沿用 MD3E（Material 3 Expressive）的 tonal palette：
  primary #2F6DF6 / primary-container #DDE1FF / surface #F7F6FB / on-surface #1B1B1F
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "installer" / "assets"
ICON = ROOT / "assets" / "icon" / "icon.png"
FONT_BOLD = Path("C:/Windows/Fonts/msyhbd.ttc")
FONT_REG = Path("C:/Windows/Fonts/msyh.ttc")

PRIMARY = (47, 109, 246)
PRIMARY_CONTAINER = (221, 225, 255)
SURFACE = (247, 246, 251)
ON_SURFACE = (27, 27, 31)
ON_SURFACE_VARIANT = (90, 93, 114)
OUTLINE = (198, 201, 220)

SCALE = 2
W, H = 164, 314
SMALL = 55


def font(path: Path, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(path), size)


def vertical_gradient(size: tuple[int, int], top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    w, h = size
    img = Image.new("RGB", (1, h))
    px = img.load()
    for y in range(h):
        t = y / max(1, h - 1)
        px[0, y] = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return img.resize((w, h), Image.BICUBIC)


def rounded_icon(size: int, radius_ratio: float = 0.22) -> Image.Image:
    icon = Image.open(ICON).convert("RGBA")
    icon = icon.resize((size, size), Image.LANCZOS)
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size * 4 - 1, size * 4 - 1), radius=int(size * 4 * radius_ratio), fill=255
    )
    mask = mask.resize((size, size), Image.LANCZOS)
    icon.putalpha(mask)
    return icon


def draw_center_text(draw: ImageDraw.ImageDraw, box: tuple[int, int, int, int], text: str,
                     f: ImageFont.FreeTypeFont, fill: tuple[int, int, int]) -> int:
    left, top, right, _ = box
    width = draw.textlength(text, font=f)
    x = left + (right - left - width) / 2
    draw.text((x, top), text, font=f, fill=fill)
    return int(top + f.size * 1.25)


def build_wizard() -> Image.Image:
    s = SCALE
    w, h = W * s, H * s
    base = vertical_gradient((w, h), PRIMARY_CONTAINER, SURFACE).convert("RGBA")
    draw = ImageDraw.Draw(base)

    # 白色圆角卡片（MD3E 的 surface container）
    card = (10 * s, 16 * s, (W - 10) * s, 254 * s)
    card_mask = Image.new("L", (card[2] - card[0], card[3] - card[1]), 0)
    ImageDraw.Draw(card_mask).rounded_rectangle(
        (0, 0, card_mask.size[0] - 1, card_mask.size[1] - 1), radius=20 * s, fill=255
    )
    base.paste((255, 255, 255, 240), card[:2], card_mask)
    draw = ImageDraw.Draw(base)

    # 图标
    icon_size = 84 * s
    icon = rounded_icon(icon_size, 0.26)
    icon_x = (w - icon_size) // 2
    base.alpha_composite(icon, (icon_x, 30 * s))
    draw = ImageDraw.Draw(base)

    # 应用名（16pt，卡片内居中）
    title_font = font(FONT_BOLD, 16 * s)
    title_w = draw.textlength("中育Toolbox", font=title_font)
    draw.text(((w - title_w) / 2, 124 * s), "中育Toolbox", font=title_font, fill=ON_SURFACE)

    # 一句话卖点（两行居中）
    body_font = font(FONT_REG, 10 * s)
    for i, line in enumerate(("云笔记 · 图库 · 测评", "错题本 · 专栏 · 随身答")):
        tw = draw.textlength(line, font=body_font)
        draw.text(((w - tw) / 2, (158 + i * 16) * s), line, font=body_font, fill=ON_SURFACE_VARIANT)

    # 分隔线 + 授权说明（卡片内底部）
    draw.line((34 * s, 204 * s, (W - 34) * s, 204 * s), fill=OUTLINE, width=max(1, s - 1))
    foot_font = font(FONT_REG, 9 * s)
    for i, line in enumerate(("开源 · 无广告", "GPL-3.0")):
        tw = draw.textlength(line, font=foot_font)
        draw.text(((w - tw) / 2, (214 + i * 14) * s), line, font=foot_font, fill=ON_SURFACE_VARIANT)

    # 底部功能 chip（MD3E chip 样式）
    chips = ["MCP", "插件", "跨平台"]
    chip_font = font(FONT_REG, 9 * s)
    chip_h = 18 * s
    gap = 6 * s
    widths = [int(draw.textlength(c, font=chip_font)) + 18 * s for c in chips]
    total = sum(widths) + gap * (len(chips) - 1)
    x = (w - total) // 2
    chip_y = 272 * s
    for chip, cw in zip(chips, widths):
        draw.rounded_rectangle(
            (x, chip_y, x + cw, chip_y + chip_h), radius=chip_h // 2,
            fill=(255, 255, 255, 210), outline=OUTLINE, width=1,
        )
        tw = draw.textlength(chip, font=chip_font)
        draw.text((x + (cw - tw) / 2, chip_y + 3 * s), chip, font=chip_font, fill=PRIMARY)
        x += cw + gap

    return base.convert("RGB")


def build_small() -> Image.Image:
    size = SMALL * SCALE
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=int(size * 0.28), fill=PRIMARY_CONTAINER
    )
    icon = rounded_icon(int(size * 0.68), 0.26)
    offset = (size - icon.size[0]) // 2
    img.alpha_composite(icon, (offset, offset))
    # 保留透明通道：小图是圆角方块，四角要能透出向导背景
    return img


def main() -> None:
    ASSETS.mkdir(parents=True, exist_ok=True)
    wizard = build_wizard()
    wizard.save(ASSETS / "wizard-328x628.png")
    wizard.resize((W, H), Image.LANCZOS).save(ASSETS / "wizard-164x314.png")

    small = build_small()
    small.save(ASSETS / "wizard-small-110x110.png")
    small.resize((SMALL, SMALL), Image.LANCZOS).save(ASSETS / "wizard-small-55x55.png")

    for name in ("wizard-164x314.png", "wizard-328x628.png", "wizard-small-55x55.png", "wizard-small-110x110.png"):
        p = ASSETS / name
        print(f"{name}: {p.stat().st_size} bytes")


if __name__ == "__main__":
    main()
