# 云笔记（com.friday.cloudsnote）渲染说明

本目录实现「中育云笔记」本地缓存的解析与矢量渲染，代码集中在
`lib/features/resources/cloud_note_*.dart`。

> 磁盘格式的完整说明（两代布局、字段表、为什么会有两种格式）见
> [cloud_note_note_format.md](cloud_note_note_format.md)。

## 磁盘布局

笔记根目录下每个时间戳目录对应一个版本（通常一页，也可能含重复页面目录）：

```
<note>/<timestamp>/<page-uuid>/
  snapshot.bin          # EzyPageSnapshot（GraphSnapshot + cameraMatrix）
  screenshot.png        # 安卓端导出的整页截图，用于校验/回退
  header.bin            # 旧布局：页设置（宽高、背景、网格线、MoveConfig）
  router.bin            # 旧布局：声明本页用到的记录文件
  <uuid>_touch.bin      # TouchSource
  <uuid>_file.bin       # FileSource（页内图片）
  <uuid>_geometry.bin   # GeometrySource
  <uuid>_text.bin       # TextSource
  <uuid>_matrix.bin     # MatrixSource
<note>/<timestamp>/page_mdb/data.mdb   # 新布局：ObjectBox，源数据存在库里
<note>/<timestamp>/res/image/*         # 页内图片资源
```

因此有两套源数据容器：

- **MDB 布局**：`page_mdb/data.mdb` 的 `*RecordEntity/*InfoEntity`，
  由 `CloudNoteMdbSourceIndex` 读取。
- **记录文件布局**：`router.bin` + 每类一个 `*_bin` 文件，
  由 `CloudNoteFileSourceIndex` 读取。

`loadCloudNoteLocalPageContent()` 会自动选择：有 `data.mdb` 用 MDB，否则用
`router.bin`+记录文件；两者都拿不到源数据时回退到 `screenshot.png`，
避免画出缺墨的页面。`canRenderCloudNoteVector()` 判断一页是否可完整矢量化。

## 与原生一致的关键点

- **RGB565**：安卓把页面绘制到 RGB565 表面再导出 PNG，所以
  `#FFF6F0E9` 存成 `#FFF7EFE6`、`#B0AEAE` 存成 `#ADAEAD`（R/B 各降 3 级）。
  `CloudNoteSnapshotRasterizer` 在导出路径上复现 5/6/5 量化。
- **背景网格**：`BackgroundView` 的 `Paint` 默认 `strokeWidth=3`，
  `header.bin` 没存线宽时保持 3px；hairline 会让网格只有半透明。
- **页内图片**：`ImageGraph` 用 `inSampleSize = outWidth / outRect.width()`
  解码，`loadCloudNotePageImages` 用同样的采样比。
- **文字字体**：安卓用设备默认字体 `Paint.getTextPath` 绘制。
  这批笔记的设备字体是 **HarmonyOS Sans SC**（OS/2 typo 上升 1.056 em、
  行高 1.327 em、拉丁字宽与原生逐字吻合）。整套字体已放进
  `packages/zy_board_renderer/assets/fonts/HarmonyOS-Sans/`，应用只打包
  `HarmonyOS_Sans_SC_Regular.ttf`（约 8 MB），其余字重/字集留作备用。
  `CloudNoteTextFonts.ensureLoaded()` 在启动时用 `FontLoader` 注册该字体；
  需要换成别的设备字体时可用 `CLOUD_NOTE_TEXT_FONT_PATH` 指定文件，
  最终回退到内置 Roboto Flex（配合 1.04 缩放标定）。

## PDF 导出（矢量）

`NoteExportService.buildPdf` 不再拼接截图，而是把本地原生数据写成真正的
矢量 PDF（A4，12pt 页边距，内容等比居中）：

- 页面背景、网格线、笔迹（含二次贝塞尔平滑、虚线）、几何图形（矩形/椭圆/多边形）
  写成 PDF 路径；笔画宽度、端点与虚线间距按页面坐标输出，缩放不失真。
- 文字逐行布局（与屏幕渲染同一套换行与基线算法），用**内嵌的
  HarmonyOS Sans SC 子集字体**绘制，因此可选中、可搜索、可复制；
  `get_text()` 可还原原文（`笔记编辑` → U+7B14/8BB0/7F16/8F91）。
  字体字节来自 `CloudNoteTextFonts.fontBytesFor()`，外部字体/回退字体同样生效。
- `res/image` 里的图片按原始字节嵌入（PNG/JPEG/WebP，带 alpha 的走 SMask），
  位置与裁切由图片节点的矩阵决定；图片本身仍是位图，这是 PDF 图片的固有属性。
- 导出前会等 `NoteApi.syncLocalResources(waitForAll: true)` 把该笔记的
  `page_mdb`/`res/image` 全部落盘；只有本地确实缺矢量数据的页才回退成
  整页截图位图（混合 PDF）。

实现：`lib/features/resources/cloud_note_pdf_exporter.dart`。
验证：

```
$env:CLOUD_NOTE_NOTES_ROOT='C:\...\userNote\30875\note'
flutter test --no-pub -r expanded test/cloud_note_pdf_sample_test.dart
```

导出结果写入系统临时目录的 `cloud_note_pdf_export`；单元测试
`test/cloud_note_pdf_exporter_test.dart` 断言路径/字体/图片操作符与页数。

## 校验

```
$env:CLOUD_NOTE_NOTES_ROOT='C:\...\userNote\30875\note'
flutter test --no-pub -r expanded test/cloud_note_notes_sample_comparison_test.dart
```

逐页渲染并与 `screenshot.png` 比较，验收阈值：矢量内容、尺寸一致、
前景匹配 ≥97%、近像素（≤8 级）≥98%、变化像素 ≤1%。
对比图与指标写入系统临时目录的 `cloud_note_notes_compare`，
`summary.txt` 为逐页数据。`flutter test` 全量回归见
`test/cloud_note_*_test.dart`。

## 已知残差

- **文字抗锯齿**：设备端用 `Paint.getTextPath()` 绘制**带 TrueType hinting 的轮廓**
  （笔画对齐像素网格）；Flutter 只能做无 hinting 的字形栅格化。
  实测字形掩码比原生重约 9%，改用轮廓路径填充又轻约 8%，且无法复现 hinting
  的像素对齐，因此保留字形掩码方案。残差约为每页 0.3–0.6% 的像素、集中在字形边缘，
  肉眼几乎无差别。中文页（`a3f0568f`）近像素匹配可达 99.7%。
- **`1f59bc63` 页**：`res/image` 里的图片与当年生成 `screenshot.png` 时的素材不是同一份
  （面板底色 255,251,255 vs 248,248,248），属于素材变更，不是渲染差异。

