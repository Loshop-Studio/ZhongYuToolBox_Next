# 云笔记「教师分享」：类型、接口与实现

学习页右上角的「教师分享」入口，复刻官方云笔记（`com.friday.cloudsnote` 1.12.1）
学生端的「分享给我」。本文记录反编译得到的类型表、SuperShare 接口的真实行为
（已用 `24wuyixuan` 账号实测），以及本项目里各文件的分工，方便以后扩展。

---

## 1. `type` 是什么：官方 FileType 表

`type` 是整数，客户端内部全部按字符串比较。定义在
`com.friday.common.entity.FileType`（jadx 反编译）：

| type | 常量 | 含义 | 本项目归类 |
| --- | --- | --- | --- |
| 0 | `FOLDER` | 文件夹 | 文件夹（可逐层进入） |
| 1 | `NOTE` | 云笔记（旧版） | 云笔记 |
| 2 | `PAGE` | 笔记页 | 云笔记（按页资源） |
| 3 | `PPT` | PPT | 源文件 |
| 4 | `WORD` | Word | 源文件 |
| 5 | `PDF` | PDF | 源文件 |
| 6 | `TXT` | 纯文本 | 源文件 |
| 7 | `PICTURE` | 图片 | 源文件 |
| 8 | `VIDEO` | 视频 | 源文件 |
| 9 | `AUDIO` | 音频 | 源文件 |
| 10 | `EXCEL` | Excel | 源文件 |
| 11 | `MICRO_CLASS` | 微课，`fileUrl` 是 `.zip` | 微课 |
| 12 | `NEW_NOTE` | 云笔记（新版，新建笔记默认） | 云笔记 |

也就是说分享内容实际只有三种存储形态：

1. **云笔记格式**（1 / 2 / 12）：服务端按页存 `screenshot.png`、`snapshot.bin`、
   `page_mdb/data.mdb` 等资源，用 `GetResourceByFileId` 拉清单；
2. **微课 zip**（11）：`<fileId>/<fileId>.zip`，随身答/画板的板式录制包，
   用 `BoardZipViewer` 渲染/回放（见第 4 节）；
3. **源文件**（3–10）：直接把原始文件放 OSS，office 文件旁边再放一份转换后的 PDF。

官方还提供了一些派生判断，本项目照抄：

- `isOfficeFile()` = type 3 / 4 / 10；
- `isMicroClass()` = type 11；
- `isAV()` = type 8 / 9；
- `getOthersPath()` 对 11 用 `.zip`、对 office 用 `.pdf`、其余用原扩展名；
- `getMicroClassCoverUrl()` 把 `.zip` 换成 `.jpg` 作为封面。

---

## 2. SuperShare 接口

反编译 `n2.b` 得到的定义（Retrofit，GET）：

| 路径 | 参数 | 返回 |
| --- | --- | --- |
| `CloudNotes/api/SuperShare/SharedToMe` | `keyword`（可空） | `StudentShareEntity` |
| `CloudNotes/api/SuperShare/RetrieveTeachers` | 无 | `TchListEntity` |
| `CloudNotes/api/SuperShare/GetSharedToMeByTeacher` | `teacherId` | `StudentShareEntity` |
| `CloudNotes/api/SuperShare/GetByParentId` | `parentId`、`ownerId`、`isNoteNode` | `StudentShareEntity` |
| `CloudNotes/api/SuperShare/GetResourceByFileId` | `fileId`、`ownerId` | `GetResourceEntity` |
| `CloudNotes/api/SuperShare/GetShareFileById` | `id`、`ownerId` | `ShareFile` |

`StudentShareEntity` = `{ totalCount, shareFileList[] }`；
`ShareFile` 字段：`shareId / ownerId / ownerName / shareTime / fileId / fileName /
fileUrl / parentId / type / createTime / updateTime / version / shared /
isRecycleBin / expirationTimeStamp`（无 `isNoteNode` 字段，`shared` 在文件夹子项上
可能是 `false`，不能用来过滤）。

### 2.1 查询串必须整体 AES 加密（实测）

和 `Notes/GetByParentId` 一样，**不是** `?k=v` 明文：

```text
GET .../SuperShare/GetByParentId?<Base64(AES-ECB-PKCS7("parentId=0&ownerId=32296&isNoteNode=false"))>
```

- 明文 `?parentId=0&ownerId=...` → HTTP 500；
- 加密后的整串（含 `+ / =`，不做 URL 编码）→ HTTP 200 `code:0`；
- 不带参数时直接不带 `?`（`SharedToMe` / `RetrieveTeachers`）。

密钥与 Notes 接口相同：`generateZyAesKey()`（按当天日期生成）。
响应体固定 `{code, msg, data}`，`data` 是同一把密钥加密的 JSON，解密后才是
`shareFileList`。

请求头带官方值即可正常工作：

```text
AppName: com.friday.cloudsnote
AppVersion: 11306
```

### 2.2 `ownerId` 不能省

`fileUrl` 是相对 OSS 键（如 `cloudnote/notes/sxz/30946/xxx.pptx`）或绝对地址
（`http://sxz.alicdn.zykj.org/note_v2/res/...`），打开别人的资源时服务端要靠
`ownerId` 定位：

- `GetResourceByFileId?fileId=0be1...&ownerId=` → `code:1001`；
- 带上真实 `ownerId` → 正常返回 `resourceList`。

### 2.3 文件夹嵌套（实测）

分享列表是「根目录 + 文件夹逐层」的模型，不是一棵一次性返回的树：

```text
SharedToMe                  → type 0「新建文件夹」+ 一批文件（parentId = "0"）
GetByParentId(folderId, ownerId) → 文件夹里的 type 12「新建笔记」
```

因此 UI 必须保留 `ownerId`，按 `parentId + ownerId` 一层层取；
面包屑回退时也用同一组参数重取上一层。

---

## 3. 分享的云笔记怎么预览 / 导出

`GetResourceByFileId(fileId, ownerId)` 返回 `resourceList`，字段与本人笔记的
`Resources/GetByFileId` 一致（`id`、`ossImageUrl`、`pageIndex`、`resourceType`…），
但 `id` 的本地路径前缀可能是老师的设备目录：

```text
/storage/emulated/0/Android/data/com.zykj.teacher.center/files/Resources/<fileId>/<version>/<page>/screenshot.png
```

所以本项目的分享笔记预览**不落本地缓存、不做原生矢量还原**，只取
`ossImageUrl` 按页渲染截图；导出 PDF 也用同一批截图：

1. 按 `pageIndex` 分组（复用 `groupNotePages`）；
2. 逐页下载 `screenshot.png`；
3. `CloudNotePdfExporter.build(pages: [CloudNotePdfPage.bitmap(...)])` 生成 A4 PDF；
4. `FileSaver.save('<笔记名>.pdf')`。

本人笔记的「导出 PDF」走的是矢量路径（本地 `snapshot.bin` + 字体），
分享笔记只有截图，所以是位图页——同样的导出器、同样的字体回调，观感一致。

---

## 4. 微课（type 11）：随身答的板式录制包

`fileUrl` 形如
`http://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/note_v2/res/32296/20261104/<fileId>/<fileId>.zip`，
封面是同目录同名 `.jpg`。包内是一页**画板/板书**的录制数据，和
`assets/blackbroad.zip`、问答里随身答答案的画板包是同一容器：

```text
page_router.bin
<pageId>/snapshot.bin
<pageId>/header.bin
<pageId>/router.bin
<pageId>/<uuid>_command.bin     # 画面指令（GRAPH_ADD / GRAPH_MATRIX…，带 delay/duration）
<pageId>/<uuid>_matrix.bin
<pageId>/<uuid>_text.bin
<pageId>/<uuid>_touch.bin       # 板书笔迹
<pageId>/res/image/*            # 图片素材（如有）
<pageId>/<uuid>_audio.bin       # 录音（如有，按时间轴回放）
```

所以**不能**用云笔记的 `CloudNoteLocalPreviewPage` 去渲染：那一套读的是
`page_mdb` / 记录文件布局的页面模型，而微课是画板 sketch 的录制包。正确做法是
交给项目里已有的画板渲染/回放组件 `BoardZipViewer`
（`packages/zy_board_renderer`，问答里随身答画板用的就是它）：

- 有录音的微课 → 按 `command`/`audio` 时间轴播放，带进度条、暂停、全屏；
- 没有录音的包（例如临时画的测试页）→ 显示板书快照，可缩放平移。

`/teacher-share/micro?url=&name=` 就是这层包装：下载 zip → `BoardZipViewer`。

---

## 5. office 源文件：优先 OSS 上的同名 PDF

官方 `StudentShareViewModel.downloadOthers` 的逻辑：

1. 把 `fileUrl` 的扩展名换成 `.pdf`，直接去 OSS 取（不经过转换服务）；
2. 404 时调用 `http://sfs.zykj.org:8085/OfficeConvertToPdf/Convert?pptUrl=<绝对地址>`，
   返回 `{Success, Data, Error}`；
3. 成功后再取第 1 步的 `.pdf`。

实测 `cloudnote/notes/sxz/30946/9221f131....pdf` 直接 `HEAD 200`
（`application/pdf`，5.5 MB），所以绝大多数情况第 1 步就够。

本项目策略：

- `.pptx` 用内置 PPT 渲染器直接打开（不需要先转 PDF）；
- 其余 office（`.ppt/.doc/.docx/.xls/.xlsx`）先找同名 `.pdf`，找不到再调转换服务，
  都失败才退回「下载后查看」。

`fileUrl` 是相对键时先补 `AppConfig.ossBase`
（`http://friday-note.oss-cn-hangzhou.aliyuncs.com/`），与官方
`shareFile.getRealOssUrl()`（`http://friday-note.<oss-host>/<key>`）等价。

---

## 6. 界面与 Material 3 Expressive

入口（学习页 AppBar 右上角）：

- 「教师分享」和「优客畅学」共用 `Md3ExpressiveIconButton`：
  tonal 容器（`secondaryContainer`）、16dp 圆角、按压用效果弹簧缩到 0.92；
- 桌面端 `showLabel: true` → 图标 + 文字的胶囊按钮；窄屏只留图标 + tooltip；
- 优客畅学仍保留插件合并逻辑（有插件时点开 action 菜单），只是外观换成同一套按钮。

页面（`/teacher-share`）：

- 顶部：`Md3SearchReveal` + `Md3SearchField`（全圆角 tonal 搜索栏），按需展开；
- `SegmentedButton`（胶囊）切换「按老师 / 全部内容」；
- 大数字头部（老师数 / 分享份数）用 `displaySmall + primary`；
- 列表统一 `surfaceContainerLow` + 20dp 圆角分组容器，行内 38dp 图标块按类型着色
  （云笔记 `primaryContainer`、微课 `secondaryContainer`、文件夹 `tertiaryContainer`、
  源文件 `surfaceContainerHighest`）；
- 文件夹逐层进入 + 面包屑，系统返回键先逐层退回（`PopScope`），到根才离开页面；
- 空态 / 错误态 / 加载态复用项目公共组件，动效统一用 `AppMotion` 弹簧令牌。

---

## 7. 代码分工

| 文件 | 作用 |
| --- | --- |
| `lib/data/models/teacher_share.dart` | `ShareFileKind` 类型表、`TeacherShareFile`、`TeacherShareTeacher` |
| `lib/data/api/teacher_share_api.dart` | SuperShare 六个接口、加密查询串、解密、`ownerId` 透传 |
| `lib/features/study/teacher_share_page.dart` | 老师列表 / 全部内容 / 文件夹 / 搜索 |
| `lib/features/study/teacher_share_opener.dart` | 按类型分发打开：云笔记、微课（BoardZipViewer）、office→PDF、媒体、图片 |
| `lib/features/study/teacher_share_note_page.dart` | 分享云笔记预览 + 导出 PDF |
| `lib/features/study/teacher_share_micro_class_page.dart` | 微课 zip → `BoardZipViewer` 渲染/回放 |
| `lib/shared/widgets/md3_expressive_icon_button.dart` | M3E 图标按钮（学习页右上角共用） |
| `lib/shared/widgets/plugin_actions.dart` | `MergedPluginActionButton(expressive:)`，让优客畅学同风格 |
| `lib/router.dart` | `/teacher-share`、`/teacher-share/note`、`/teacher-share/micro` |

测试：

- `test/teacher_share_model_test.dart`：类型映射、OSS 地址推导、office PDF / 封面地址、排序；
- `test/teacher_share_page_test.dart`：老师 → 内容 → 文件夹 → 返回，全部内容、搜索；
- `test/teacher_share_entry_style_test.dart`：两个入口共用同一套 M3E 按钮；
- `test/micro_class_board_test.dart`：微课 zip 能被画板渲染器解析（需设置 `MICRO_CLASS_ZIP`）。

---

## 8. 已知边界

- 分享笔记的页面资源只有服务端已上传的截图，没有矢量数据，放大会糊；导出 PDF 也是位图页。
- `type 2`（PAGE）在样本里没有出现，目前归到「云笔记」但按未知文件兜底下载。
- 微课回放依赖录音：`BoardZipViewer` 只有在包里带 `*_audio.bin` 时才启用时间轴播放；
  没有录音的包只显示板书快照（可缩放/平移），与项目里随身答画板的行为一致。
- 微课包里 `command.bin` 的 `isPlay=false + duration>0`（矩阵动画）目前按快照处理，
  未复刻官方 `GraphTaskParseVersion*` 的逐版本时间轴插值。
