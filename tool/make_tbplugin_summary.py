"""生成 TbPlugin 计划/落地总结图，供中育图库上传。"""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "report", "tbplugin_summary.png")
FONT = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"

W, H = 1500, 1500
BG = "#F4F6FB"
CARD = "#FFFFFF"
INK = "#1B1F2A"
MUTED = "#5B6472"
ACCENT = "#4F6BED"


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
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
    lines = []
    cur = ""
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


def card(draw, box, radius=22):
    for i in range(5, 0, -1):
        draw.rounded_rectangle(
            (box[0] - i, box[1] - i + 3, box[2] + i, box[3] + i + 3),
            radius=radius + i,
            fill="#E6EAF5",
        )
    draw.rounded_rectangle(box, radius=radius, fill=CARD)


def bullets(draw, x, y, items, width, size=22, leading=34, gap=10):
    fnt = font(size)
    for item in items:
        draw.ellipse((x, y + 10, x + 9, y + 19), fill=ACCENT)
        for line in wrap(item, fnt, width):
            draw.text((x + 20, y), line, font=fnt, fill=INK)
            y += leading
        y += gap
    return y


def main():
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    img.paste(gradient((W, 220), "#4F6BED", "#7C4DFF"), (0, 0))
    d.text((70, 46), "TbPlugin · 计划与落地总结", font=font(48, True), fill="#FFFFFF")
    d.text(
        (70, 118),
        "插件 = Go 可执行文件 + stdio JSON；可变组件树 + patch；注册全部写进 Go 代码",
        font=font(25),
        fill="#E8EBFF",
    )
    d.text(
        (70, 168),
        "2026-12-02 · Windows 端到端已跑通 · Android 插件主机已独立",
        font=font(21),
        fill="#D7DCFF",
    )

    # Decisions
    card(d, (60, 260, 860, 700))
    d.text((95, 288), "已拍板", font=font(30, True), fill=ACCENT)
    bullets(
        d,
        95,
        340,
        [
            "InheritedWidget / RenderObjectWidget 只做复合组件，不硬映射",
            "画板编辑器支持插件自定义工具（DrawOp 预览 + BoardOp 提交）",
            "权限在 Static 里声明，Go 库生成 JSON；用户只能全部同意/拒绝",
            "TB 路由表自动生成（解析 router.dart）",
            "dynamic 默认：已打开会话复用，否则 --query 起进程",
        ],
        730,
        size=21,
        leading=31,
    )

    # Landed
    card(d, (60, 730, 860, 1290))
    d.text((95, 758), "已落地代码", font=font(30, True), fill=ACCENT)
    bullets(
        d,
        95,
        810,
        [
            "Go SDK：可变 Node、稳定 id、事件、状态、RPC、静态/动态注册",
            "UI 构造器：Scaffold/AppBar/列表/按钮/输入/画板/视频/HTML",
            "Dart 宿主：Go 进程会话、tree/patch、事件、文件选择",
            "安装：--declare 生成 static.json；按钮/页面来自 Go 代码",
            "Windows 端到端：安装 → 打开页面 → 改属性 → 增量更新",
            "测试：manifest/节点树/Go 进程会话 5 项通过",
        ],
        730,
        size=21,
        leading=31,
    )

    # Stats
    stats = [("2.25", "MB 插件 exe"), ("1.9", "MB 插件包"), ("5", "测试全过")]
    for i, (value, label) in enumerate(stats):
        x = 900 + i * 195
        card(d, (x, 260, x + 175, 420), radius=18)
        d.text((x + 18, 292), value, font=font(32, True), fill=ACCENT)
        d.text((x + 18, 360), label, font=font(18), fill=MUTED)

    # Next
    card(d, (900, 450, 1440, 1290))
    d.text((935, 478), "下一步（P1/P2）", font=font(27, True), fill=ACCENT)
    bullets(
        d,
        935,
        530,
        [
            "Flutter schema 生成器：全量 Widget/属性 + Dart 工厂/Go API",
            "画板编辑器内核抽成可嵌入 View + 自定义工具通道",
            "Android pluginhost 客户端接入（AIDL + socket）",
            "动态注册 UI（菜单触发时询问插件）",
            "文件桥大文件落地（importFile PFD）与保存",
            "Delete 旧 JS/Goja 运行时与旧插件",
        ],
        470,
        size=20,
        leading=30,
    )

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG")
    print(OUT)


if __name__ == "__main__":
    main()
