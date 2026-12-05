"""生成「JS 插件运行时落地报告」图片，供中育图库上传。

用法：
    python tool/make_js_plugin_report.py
输出：
    docs/report/js_plugin_runtime_report.png
"""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "report", "js_plugin_runtime_report.png")
SHOT = os.path.join(ROOT, "docs", "images", "js_md3_demo.png")
FONT_REG = r"C:\Windows\Fonts\msyh.ttc"
FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"

W, H = 1500, 1780
BG = "#F4F6FB"
INK = "#1B1F2A"
MUTED = "#5B6472"
ACCENT = "#4F6BED"
ACCENT2 = "#7C4DFF"
CARD = "#FFFFFF"


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_BOLD if bold else FONT_REG, size)


def gradient(size, top, bottom) -> Image.Image:
    w, h = size
    base = Image.new("RGB", (1, h))
    draw = ImageDraw.Draw(base)
    t = tuple(int(top[i : i + 2], 16) for i in (1, 3, 5))
    b = tuple(int(bottom[i : i + 2], 16) for i in (1, 3, 5))
    for y in range(h):
        k = y / max(1, h - 1)
        draw.point((0, y), fill=tuple(int(t[i] + (b[i] - t[i]) * k) for i in range(3)))
    return base.resize((w, h))


def wrap(text: str, fnt: ImageFont.FreeTypeFont, width: int) -> list[str]:
    lines: list[str] = []
    current = ""
    for char in text:
        if char == "\n":
            lines.append(current)
            current = ""
            continue
        trial = current + char
        if fnt.getlength(trial) > width and current:
            lines.append(current)
            current = char
        else:
            current = trial
    if current:
        lines.append(current)
    return lines


def card(draw: ImageDraw.ImageDraw, box, radius=24, fill=CARD, shadow=True):
    x0, y0, x1, y1 = box
    if shadow:
        for i in range(6, 0, -1):
            draw.rounded_rectangle(
                (x0 - i, y0 - i + 4, x1 + i, y1 + i + 4),
                radius=radius + i,
                fill="#E6EAF5",
            )
    draw.rounded_rectangle(box, radius=radius, fill=fill)


def section(draw, x, y, title, items, width=880, size=27, gap=54):
    draw.text((x, y), title, font=font(34, True), fill=ACCENT)
    y += 58
    for item in items:
        draw.ellipse((x + 2, y + 14, x + 14, y + 26), fill=ACCENT)
        lines = wrap(item, font(size), width - 40)
        for line in lines:
            draw.text((x + 30, y), line, font=font(size), fill=INK)
            y += 40
        y += gap - 40
    return y


def main() -> None:
    img = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(img)

    # Header
    header = gradient((W, 300), "#4F6BED", "#7C4DFF")
    img.paste(header, (0, 0))
    draw.text((80, 62), "中育工具箱 · JS 插件运行时", font=font(56, True), fill="#FFFFFF")
    draw.text(
        (80, 146),
        "Node + 声明式 UI 树：插件变成普通 npm 包，EVC 正式退役",
        font=font(30),
        fill="#E8EBFF",
    )
    draw.text(
        (80, 214),
        "落地报告 · 2026-12-01 · Windows 可用 / Android 桥已就绪",
        font=font(24),
        fill="#D7DCFF",
    )

    # Left: architecture
    card(draw, (64, 340, 980, 600))
    draw.text((104, 372), "架构一句话", font=font(32, True), fill=INK)
    lines = wrap(
        "JS 只产出 JSON 节点树，宿主把它物化成真正的 Flutter Widget；"
        "事件用 handler id 回传，HTTP / 存储 / 个人信息走宿主代理，"
        "插件拿不到 token 和签名密钥。",
        font(28),
        820,
    )
    y = 430
    for line in lines:
        draw.text((104, y), line, font=font(28), fill=INK)
        y += 44

    # Left: done
    card(draw, (64, 630, 980, 1120))
    done = [
        "Manifest v2：只认 runtime: node，旧 EVC 包直接拒绝",
        "安装：入口文件校验 + esbuild 单文件 / npm 依赖两种模式",
        "路由：/plugin/:id/:page 全量走 NodePluginRuntimePage",
        "运行时：asset 解压、node.exe 多级定位、CMake 随包",
        "打包：zytb pack + plugin/template-node 模板",
        "插件迁移：获取用户名、个人信息（含换头像 / 改姓名）",
        "Android：JsHostChannel + Kotlin JNI 桥 + 单实例守护进程",
        "修复：个人信息头像 Image 缺失；ui 未知组件自动兜底",
        "测试：9 个插件用例覆盖 manifest / 桥 / 会话 / 组件",
    ]
    section(draw, 104, 662, "这次写完的", done, width=820, size=27, gap=42)

    # Left: install/run flow
    card(draw, (64, 1150, 980, 1435))
    draw.text((104, 1180), "安装到运行", font=font(30, True), fill=ACCENT)
    steps = ["解压 + 校验", "无需 npm", "路由到页面", "Node 首帧"]
    step_w = 190
    for i, step in enumerate(steps):
        x = 104 + i * 205
        draw.rounded_rectangle((x, 1240, x + step_w, 1305), radius=18, fill="#EEF1FF")
        draw.text((x + 16, 1256), step, font=font(22), fill=INK)
        if i < len(steps) - 1:
            draw.text((x + step_w + 12, 1257), "›", font=font(34, True), fill=ACCENT)
    draw.text(
        (104, 1345),
        "只有声明 dependencies 的插件才在桌面端 npm i（--ignore-scripts）；安卓一律预装。",
        font=font(21),
        fill=MUTED,
    )

    # Left: stats
    stats = [("39", "UI 原语"), ("335 / 100", "ms 冷/热首帧"), ("66.6", "MB node.exe")]
    box_w = 270
    for i, (value, label) in enumerate(stats):
        x = 64 + i * 305
        card(draw, (x, 1470, x + box_w, 1620), radius=22)
        draw.text((x + 24, 1497), value, font=font(40, True), fill=ACCENT)
        draw.text((x + 24, 1565), label, font=font(24), fill=MUTED)

    # Left: limits
    draw.text((64, 1665), "边界", font=font(30, True), fill=ACCENT)
    limits = [
        "Android 需把 nodejs-mobile 的 libnode.so 放进 android/node-runtime/jniLibs",
        "动画 / 手势 / Sliver / 自定义绘制待补；弹窗菜单走命令通道",
        "不兼容 EVC：旧插件必须按新 ABI 重写（个人信息已迁移）",
    ]
    y = 1715
    for item in limits:
        for line in wrap("· " + item, font(22), 1380):
            draw.text((64, y), line, font=font(22), fill=MUTED)
            y += 32

    # Right: screenshot
    shot = Image.open(SHOT).convert("RGB")
    target_w = 430
    shot_h = int(shot.height * target_w / shot.width)
    shot = shot.resize((target_w, shot_h), Image.LANCZOS)
    x = W - target_w - 70
    y = 340
    draw.rounded_rectangle((x - 12, y - 12, x + target_w + 12, y + shot_h + 12), radius=26, fill="#FFFFFF")
    img.paste(shot, (x, y))
    draw.text((x, y + shot_h + 26), "JS 节点树渲染出的 MD3 页面", font=font(24), fill=MUTED)
    draw.text((x, y + shot_h + 62), "真实 Node 会话 + Flutter 渲染", font=font(21), fill=MUTED)

    # Right: key files card
    card(draw, (x - 30, y + shot_h + 110, x + target_w + 30, y + shot_h + 400), radius=22)
    draw.text((x - 6, y + shot_h + 132), "核心文件", font=font(26, True), fill=INK)
    files = [
        "lib/core/plugins/node/",
        "assets/jsplugin_runtime/",
        "plugin/js-profile/",
        "tool/plugin_pack.dart",
    ]
    fy = y + shot_h + 178
    for item in files:
        draw.text((x - 6, fy), item, font=font(21), fill=MUTED)
        fy += 38

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG")
    print(OUT)


if __name__ == "__main__":
    main()
