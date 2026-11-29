# 云笔记编辑器（Flutter 复刻）

`lib/features/note_editor/` 是云笔记 App 编辑器的 Flutter 复刻版，入口在
**资源 → 笔记编辑器**（路由 `/note-editor`），也可以直接由其它页面 push。

## 功能

- 画布：2200×1389 页面，米色方格/横线/白/黑/深蓝/深绿背景，平移/缩放（触摸工具、滚轮、右下角按钮）
- 笔：手写、直线、虚线、荧光笔；3 档笔宽；8 色
- 橡皮：擦笔画 / 整块擦除；3 档大小
- 插入：文字（对话框）、图片（文件选择 + 解码）、矩形、椭圆、三角形
- 选择：点选、拖动、四角缩放、旋转、删除
- 撤销/重做（整篇文档快照）
- 多页：新增、复制、删除、页面抽屉、页码切换
- 保存：写入本地云笔记目录的 **ObjectBox mdb**（`page_mdb/data.mdb`）
- 打开已有笔记：本地预览右上角“编辑”，把 mdb/snapshot 反向加载为可编辑元素后重新保存
- 导出当前页 PNG

## 保存后的目录

```text
<zytb 笔记目录>/<fileId>/
  .cloud_note_resource_index.json
  <versionId>/                       # 一页一个版本目录
    <pageId>/
      snapshot.bin                   # PageSnapshot（GraphSnapshot 树）
      screenshot.png                 # 编辑器渲染的整页截图
    page_mdb/
      data.mdb                       # ObjectBox：Page/Header/Touch/Text/Geometry/File
      lock.mdb
    res/image/*                      # 页内图片
```

保存按钮第一次生成 `fileId`，之后重复保存会替换该编辑器笔记的目录（本地草稿语义）。
保存成功后的 SnackBar 可以直接“打开”本地预览。

## mdb 写入实现

- ObjectBox 模型从 Android APK 的 `AbstractC8355a` 提取，实体/属性/关系的 ID、UID、索引
  与客户端一致；生成后的 model 在 `lib/features/note_editor/mdb/note_mdb.g.dart`。
- 使用 ObjectBox Dart runtime 打开/创建 `page_mdb`，写入 `PageEntity`、`HeaderEntity`、
  `BackgroundLineConfigEntity`、`MoveConfigEntity`、`RecordEntity` 及
  `Touch/Text/Geometry/File` 记录实体；关系同时写入父级 `ToMany` 回链，保证 Android
  读取时的 `recordId` 和列表关系都成立。
- `snapshot.bin` 由 `note_snapshot_writer.dart` 手写 protobuf；每条笔迹/文字/图形/图片
  引用数据库记录的 `fileName` + `sourceId`。
- 图片写到 `res/image`，`FileInfo.validate` 为图片 SHA-256；截图由
  `note_editor_painter.dart` 的 `renderNotePage` 生成。

### 原生库

Windows 构建不再从 GitHub 下载 objectbox-c：`windows/CMakeLists.txt` 通过
`FETCHCONTENT_SOURCE_DIR_OBJECTBOX-DOWNLOAD` 指向 `third_party/objectbox`，
其中包含 `objectbox.dll` / `objectbox.lib`。测试用同一份 DLL（复制到临时工作目录的
`lib/` 下加载），不修改工程 `lib/`。

## 已知限制

- 相机按钮暂用文件选择替代；音频未实现。
- 保存是“替换该编辑器笔记”的本地语义，不上传云端；打开已有笔记保存时会替换原笔记目录，如果之后接同步，需要改成按版本追加。
- `snapshot.bin` 的图元 id 每次保存重新生成；如需与 Android 端保持稳定图元 id 需要再补。
- 图形只支持矩形/椭圆/三角形；原笔记中的任意多边形会按点数近似为矩形/三角形。
