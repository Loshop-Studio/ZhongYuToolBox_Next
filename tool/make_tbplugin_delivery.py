"""生成 TbPlugin 交付/修复报告图。"""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "report", "tbplugin_delivery.png")
FONT = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"

W, H = 1500, 1400
BG = "#F4F6FB"
CARD = "#FFFFFF"
INK = "#1B1F2A"
MUTED = "#5B6472"
ACCENT = "#4F6BED"


def font(size, bold=False):
    return ImageFont.truetype(FONT_BOLD if bold else FONT, size)


def gradient(size, top, bottom):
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


def bullets(d, x, y, items, width, size=21, leading=31):
    fnt = font(size)
    for item in items:
        d.ellipse((x, y + 10, x + 9, y + 19), fill=ACCENT)
        for line in wrap(item, fnt, width):
            d.text((x + 20, y), line, font=fnt, fill=INK)
            y += leading
        y += 8
    return y


def main():
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    img.paste(gradient((W, 210), "#4F6BED", "#7C4DFF"), (0, 0))
    d.text((70, 44), "TbPlugin 交付与修复报告", font=font(46, True), fill="#FFFFFF")
    d.text(
        (70, 112),
        "Go 可执行插件 + stdio JSON：可变组件树、patch、static 注册、Windows 端到端",
        font=font(24),
        fill="#E8EBFF",
    )
    d.text(
        (70, 160),
        "2026-12-03 · 修复插件页溢出/占位 URL/插件目录锁 · 已在本机安装并打开",
        font=font(20),
        fill="#D7DCFF",
    )

    card(d, (60, 250, 820, 800))
    d.text((95, 278), "这次修好的", font=font(28, True), fill=ACCENT)
    bullets(
        d,
        95,
        330,
        [
            "插件页从 Column 改为 ListView，消除 BOTTOM OVERFLOWED 黄黑条",
            "移除 example.invalid 的画板/视频占位，避免 SocketException 错误块",
            "插件进程 cwd 移到 .zytb-data，页面打开时也能更新插件",
            "安装期 --declare 强制 UTF-8，页面/按钮中文不再乱码",
            "更新后重新安装、打开均通过，plugin.exe 正常拉起",
        ],
        690,
    )

    card(d, (60, 830, 820, 1300))
    d.text((95, 858), "已交付", font=font(28, True), fill=ACCENT)
    bullets(
        d,
        95,
        910,
        [
            "Go SDK：可变 Node/稳定 id/patch/事件/状态/RPC/文件",
            "Static 注册 + --declare → static.json，manifest 不再写页面",
            "Dart 宿主：Go 进程会话、tree/patch 应用、TbPluginPage",
            "画板渲染、视频、HTML 复合组件接入",
            "示例插件打包 1.9MB；5 项测试通过；Windows 构建通过",
        ],
        690,
    )

    card(d, (860, 250, 1440, 1300))
    d.text((895, 278), "下一阶段（未完成）", font=font(26, True), fill="#C2410C")
    bullets(
        d,
        895,
        330,
        [
            "Flutter schema 生成器：自动解析 SDK，生成全量 Widget/属性工厂",
            "画板编辑器内核抽成可嵌入 View + 插件自定义工具通道",
            "Android 主 App ↔ pluginhost 的 AIDL 客户端接入",
            "动态注册 UI（菜单触发时 --query/会话查询）",
            "PDF/PPTX/WebView/NoteView 复合组件与真实资源联调",
        ],
        500,
    )

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG")
    print(OUT)


if __name__ == "__main__":
    main()
