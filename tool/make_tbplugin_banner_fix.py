"""注入横幅关闭修复报告。"""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "report", "tbplugin_banner_fix.png")
FONT = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"


def font(size, bold=False):
    return ImageFont.truetype(FONT_BOLD if bold else FONT, size)


def grad(size, top, bottom):
    w, h = size
    base = Image.new("RGB", (1, h))
    d = ImageDraw.Draw(base)
    t = tuple(int(top[i : i + 2], 16) for i in (1, 3, 5))
    b = tuple(int(bottom[i : i + 2], 16) for i in (1, 3, 5))
    for y in range(h):
        k = y / max(1, h - 1)
        d.point((0, y), fill=tuple(int(t[i] + (b[i] - t[i]) * k) for i in range(3)))
    return base.resize((w, h))


def wrap(text, fnt, width):
    lines, cur = [], ""
    for ch in text:
        if fnt.getlength(cur + ch) > width and cur:
            lines.append(cur)
            cur = ch
        else:
            cur += ch
    if cur:
        lines.append(cur)
    return lines


def card(d, box):
    d.rounded_rectangle(box, radius=20, fill="#FFFFFF")


def bullets(d, x, y, items, width, size=21, leading=32):
    fnt = font(size)
    for item in items:
        d.ellipse((x, y + 9, x + 8, y + 17), fill="#4F6BED")
        for line in wrap(item, fnt, width):
            d.text((x + 18, y), line, font=fnt, fill="#1B1F2A")
            y += leading
        y += 8


def main():
    W, H = 1500, 900
    img = Image.new("RGB", (W, H), "#F4F6FB")
    d = ImageDraw.Draw(img)
    img.paste(grad((W, 180), "#4F6BED", "#7C4DFF"), (0, 0))
    d.text((70, 38), "注入横幅关闭 · 修复确认", font=font(42, True), fill="#FFFFFF")
    d.text(
        (70, 104),
        "你截图里的“关闭”就是这次修的按钮：ctx.UI().CloseInjection()",
        font=font(22),
        fill="#E8EBFF",
    )

    card(d, (60, 220, 850, 760))
    d.text((95, 248), "调用链", font=font(26, True), fill="#4F6BED")
    bullets(
        d,
        95,
        300,
        [
            "插件按钮 → ctx.UI().CloseInjection()",
            "RPC injection.hide → 宿主 PluginSession",
            "PluginInjectionHost 把该 entry.hidden = true",
            "setState → 注入层不再渲染该插件",
            "插件进程不退出，页面/其他注入继续可用",
        ],
        690,
    )

    card(d, (880, 220, 1440, 760))
    d.text((915, 248), "验证", font=font(26, True), fill="#C2410C")
    bullets(
        d,
        915,
        300,
        [
            "新增测试：打开 banner → 点“关闭” → onHideInjection 触发",
            "Dart 10 项测试全部通过",
            "Go SDK 测试通过",
            "Windows 构建通过",
            "插件包已重新构建",
        ],
        470,
    )

    d.text(
        (70, 810),
        "如果你运行的是旧宿主，请重新安装最新构建；旧包没有 injection.hide 处理器，按钮会无反应。",
        font=font(19),
        fill="#5B6472",
    )

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG")
    print(OUT)


if __name__ == "__main__":
    main()
