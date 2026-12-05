"""TbPlugin 最终交付报告图。"""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "report", "tbplugin_final2.png")
FONT = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"

W, H = 1500, 1500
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
    d.text(
        (70, 42),
        "TbPlugin 交付：schema 工厂 · Android 桥 · 账号 · 复合组件",
        font=font(38, True),
        fill="#FFFFFF",
    )
    d.text(
        (70, 108),
        "Flutter SDK 自动扫描 680 Widget / 4929 参数；Dart 工厂 337 个可编译 Widget",
        font=font(23),
        fill="#E8EBFF",
    )
    d.text(
        (70, 156),
        "2026-12-03 · Android Kotlin 编译通过 · Windows 构建通过 · 8 项测试通过",
        font=font(20),
        fill="#D7DCFF",
    )

    card(d, (60, 250, 800, 830))
    d.text((95, 278), "已完成", font=font(27, True), fill=ACCENT)
    bullets(
        d,
        95,
        326,
        [
            "schema 扫描：680 Widget / 4929 构造参数（docs/tb_widget_schema.json）",
            "Dart 工厂：337 个 Widget 可编译，已接入 builder 的兜底分支",
            "Android：AIDL 客户端、PackageInstaller 安装、首次进入提示、GH Action 打包 APK 进 assets",
            "Android 编译：:app:compileDebugKotlin BUILD SUCCESSFUL（未打 APK）",
            "复合组件：PDF / PPTX / WebView / NoteView",
            "登录提供方：Provider 声明 + --auth + 账号存储/页面/刷新 token",
            "动态注册预取 + 插件菜单合并；8 项测试通过",
        ],
        650,
    )

    card(d, (830, 250, 1440, 830))
    d.text((865, 278), "仍需继续", font=font(27, True), fill="#C2410C")
    bullets(
        d,
        865,
        326,
        [
            "Dart 工厂 337/680，未达到全量；复杂参数（controller/delegate/generic）仍被跳过",
            "Android 只验证编译，未真机验证安装/绑定/exec/悬浮窗",
            "画板编辑器内核与自定义工具按你的要求未做",
            "插件账号已写入主账号列表，切换账号会重新向插件要 token",
        ],
        510,
    )

    card(d, (60, 860, 1440, 1440))
    d.text((95, 888), "关键文件", font=font(27, True), fill=ACCENT)
    bullets(
        d,
        95,
        936,
        [
            "tool/tb_schema/gen_schema.py、gen_factory.py、iterate.py、excluded.json",
            "lib/core/plugins/runtime/tb_generated_factory.dart（生成）",
            "lib/core/plugins/runtime/js_widget_builder.dart（兜底）",
            "android/.../PluginHostBridge.kt、IPluginHost.aidl、plugin_host_bridge.dart",
            ".github/workflows/publish-release.yml（pluginhost APK → assets）",
            "lib/features/settings/plugin_accounts_page.dart、session_manager.dart",
            "lib/core/plugins/runtime/tb_composites.dart（PDF/PPTX/WebView/Note）",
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

