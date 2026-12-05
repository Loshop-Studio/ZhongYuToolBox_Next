"""TbPlugin 第二轮交付报告图。"""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "report", "tbplugin_round2.png")
FONT = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"

W, H = 1500, 1450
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
        y += 7
    return y


def main():
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    img.paste(grad((W, 210), "#4F6BED", "#7C4DFF"), (0, 0))
    d.text((70, 44), "TbPlugin 第二轮交付", font=font(46, True), fill="#FFFFFF")
    d.text(
        (70, 112),
        "schema 工厂子集 · Android 插件主机桥 · PDF/PPTX/WebView/Note · 登录提供方",
        font=font(23),
        fill="#E8EBFF",
    )
    d.text(
        (70, 160),
        "2026-12-03 · Windows 构建通过 · 8 项测试通过 · Android 未执行构建",
        font=font(20),
        fill="#D7DCFF",
    )

    card(d, (60, 250, 800, 860))
    d.text((95, 278), "已完成", font=font(27, True), fill=ACCENT)
    bullets(
        d,
        95,
        326,
        [
            "schema 扫描器：Flutter SDK 680 个 Widget / 4929 个构造参数",
            "Dart 工厂生成器：生成可编译子集（Text/Icon/Padding/… 9 个）并接入 builder 兜底",
            "Android：AIDL 客户端、PackageInstaller 安装、首次进入插件页提示安装",
            "GH Action：Android 打包前构建 pluginhost 并塞进 assets",
            "PDF/PPTX/WebView/NoteView 复合组件接入宿主现有组件",
            "登录提供方：Static.Provider + --auth，宿主 Manager.requestAuth",
            "dynamic 注册预取：启动后按位置 --query 合并进插件菜单",
        ],
        650,
    )

    card(d, (830, 250, 1440, 860))
    d.text((865, 278), "验证与限制", font=font(27, True), fill="#C2410C")
    bullets(
        d,
        865,
        326,
        [
            "8 项测试通过；flutter analyze 无 error；Windows 构建通过",
            "Android 按你的要求没有执行 flutter build apk，Kotlin 只做了代码接入",
            "Dart 工厂目前只覆盖 9 个可编译 Widget，覆盖率仍低",
            "NoteView 是整页 NoteDetailPage 嵌入，会自带一层 Scaffold",
            "插件登录提供方有 API 和 demo，尚未接入账号列表 UI",
        ],
        510,
    )

    card(d, (60, 890, 1440, 1390))
    d.text((95, 918), "代码位置", font=font(27, True), fill=ACCENT)
    bullets(
        d,
        95,
        966,
        [
            "schema：tool/tb_schema/gen_schema.py、gen_factory.py、docs/tb_widget_schema.json",
            "工厂：lib/core/plugins/runtime/tb_generated_factory.dart（生成）、js_widget_builder.dart 兜底",
            "Android：android/.../PluginHostBridge.kt、aidl/.../IPluginHost.aidl、plugin_host_bridge.dart",
            "安装提示：plugin_runtime_page.dart；打包：.github/workflows/publish-release.yml",
            "复合组件：tb_composites.dart；登录：sdk/go/tb/registry.go、run.go、plugin_manager.dart",
        ],
        1270,
        size=19,
        leading=28,
    )

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG")
    print(OUT)


if __name__ == "__main__":
    main()
