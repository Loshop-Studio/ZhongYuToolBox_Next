"""TbPlugin 浮层/注入修复报告。"""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "report", "tbplugin_fix3.png")
FONT = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"

W, H = 1500, 1350
BG = "#F4F6FB"
CARD = "#FFFFFF"
INK = "#1B1F2A"
ACCENT = "#4F6BED"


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
        if ch == "\n":
            lines.append(cur)
            cur = ""
            continue
        if fnt.getlength(cur + ch) > width and cur:
            lines.append(cur)
            cur = ch
        else:
            cur += ch
    if cur:
        lines.append(cur)
    return lines


def card(d, box, radius=22):
    for i in range(5, 0, -1):
        d.rounded_rectangle(
            (box[0] - i, box[1] - i + 3, box[2] + i, box[3] + i + 3),
            radius=radius + i,
            fill="#E6EAF5",
        )
    d.rounded_rectangle(box, radius=radius, fill=CARD)


def bullets(d, x, y, items, width, size=20, leading=30):
    fnt = font(size)
    for item in items:
        d.ellipse((x, y + 9, x + 8, y + 17), fill=ACCENT)
        for line in wrap(item, fnt, width):
            d.text((x + 18, y), line, font=fnt, fill=INK)
            y += leading
        y += 8
    return y


def main():
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    img.paste(grad((W, 210), "#4F6BED", "#7C4DFF"), (0, 0))
    d.text((70, 44), "TbPlugin 浮层与注入修复", font=font(44, True), fill="#FFFFFF")
    d.text(
        (70, 112),
        "返回后页面错乱 · 弹窗关闭空框 · 抽屉关闭无效 · 抽屉风格 · 注入横幅关不掉",
        font=font(22),
        fill="#E8EBFF",
    )
    d.text(
        (70, 160),
        "2026-12-04 · Windows 构建通过 · 9 项测试通过",
        font=font(20),
        fill="#D7DCFF",
    )

    card(d, (60, 250, 850, 700))
    d.text((95, 278), "根因与修复", font=font(27, True), fill=ACCENT)
    bullets(
        d,
        95,
        326,
        [
            "关于页返回后仍显示 B：同一进程共用一个页面树，B 的 tree 覆盖了 A；现在路由重新可见时自动 openPage 恢复 A",
            "弹窗关闭先变空框：关闭时提前清空内容；现在保留最后一帧，关闭动画结束再清",
            "底部抽屉关闭无效：showModalBottomSheet 默认不在 root navigator，却用 root 去 pop；现在统一 useRootNavigator: true",
        ],
        690,
    )

    card(d, (60, 730, 850, 1180))
    d.text((95, 758), "交互与样式", font=font(27, True), fill=ACCENT)
    bullets(
        d,
        95,
        806,
        [
            "抽屉改为和“创建随身答提问”一致的 M3 bottom sheet：圆角、拖拽手柄、SafeArea、最大 82% 高度",
            "弹窗/抽屉/底部弹层统一由按钮回调里的 ctx.UI() 决定",
            "注入横幅新增 ctx.UI().CloseInjection()：RPC injection.hide → 宿主隐藏该注入",
            "示例插件横幅增加“关闭”按钮，点击即可移除",
        ],
        690,
    )

    card(d, (880, 250, 1440, 1180))
    d.text((915, 278), "验证", font=font(27, True), fill="#C2410C")
    bullets(
        d,
        915,
        326,
        [
            "flutter analyze lib 无 error",
            "Dart 9 项测试通过",
            "Go SDK 测试通过",
            "Windows 构建通过",
            "重新构建插件包并安装",
        ],
        470,
    )

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG")
    print(OUT)


if __name__ == "__main__":
    main()
