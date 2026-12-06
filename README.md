# 中育Toolbox · Next

由 `ZhongYuToolBox_Web`（Vue3 + Element Plus）移植而来的跨平台客户端，支持 **Windows / Android / iOS**。

## 信息架构

5 个底部 / 侧边 tab，窗口宽度 ≥ 900 时自动切换为桌面布局（左侧 NavigationRail）。

| tab  | 内容                                                                                                |
| ---- | --------------------------------------------------------------------------------------------------- |
| 资源 | 顶部「云笔记 / 图库」切换；笔记目录、搜索、回收站、桌面端左右分栏；图库网格 + 大图                  |
| 测评 | 新测评列表 → 题目（HTML）/ 概览 / 分析；右上角进入错题本                                           |
| 主页 | 账号卡片、切换用户、未完成测评统计、功能入口（含修改密码）；设置与关于收在右上角 |
| 学习 | 在线专栏（学科 → 专栏 → 文章 HTML）、我的收藏，顶部按钮进入优客畅学（在学课程 / 公开课程）        |
| 问答 | 随身答（领域筛选、会话列表、会话详情、回复、提问；画板 ZIP 静态显示与录制回放；官方同款画板编辑器） |

登录为账号列表式：首次「添加账号」（选学校 → 输入用户名密码），之后打开应用或切换用户都会用本地保存的凭据自动登录。

预设学校：`sxz`（江苏省锡中）、`sxzbh`（省锡中滨湖分校）、`bjsbsz`、`sxzxx`（江苏省锡山高级中学锡西分校）、`sxzsyxx`，也可输入其它学校代码走 discover。

> `bjsbsz` 当前在 discovery 网关返回 `{"name":"Unknown"}`（无 server），作为预设保留，登录时会提示「该校服务暂不可用」，待确认正确代码。

## 目录结构

```
lib/
  core/        config（常量 / 学校预设 / AES key）、crypto、network、storage、theme、responsive、util
  data/        api（auth/note/picture/exam/mistake/column/lesson/quora）、models
  features/    auth / shell / resources / assessment / home / study / qa / settings
  shared/      widgets
```

## 分支约定

- `dev` 是唯一的开发分支：所有人的改动直接提交并推送到 `dev`，不再开 `xxx_dev` 分支，也不再走「`xxx_dev` → `dev` 自动合并」的 PR 流程（原 `dev-auto-merge` 工作流已移除）。
- `main` 只用于发版：`prepare-release` 从 `dev` 读版本、写入版信息后同步到 `main`，由 `main` 触发构建与发布。
- `homepage` 由 CI 从 `site/` 强制推送生成，不要手动提交。

## 环境要求

1. Flutter 3.35+（当前使用 Dart 3.10）
2. **Windows 构建必须开启开发者模式**（插件需要符号链接支持）：
   `start ms-settings:developers` → 打开「开发人员模式」
3. **Windows 构建需要 `nuget.exe` 在 PATH 中**：`flutter_inappwebview_windows`
   在 CMake 阶段会用它拉取 WebView2 / WIL / nlohmann.json。若报
   `Nuget is not installed!`，下载 https://dist.nuget.org/win-x86-commandline/latest/nuget.exe
   放到任意目录并加入 PATH 即可（本机已放到 `%LOCALAPPDATA%\Programs\NuGet`）。
4. 不需要 VS 的 C++ ATL 组件：已移除 `flutter_secure_storage`（其 Windows 插件依赖 `atlstr.h`）；
   账号数据改用 `path_provider` 写入应用数据目录，也不再使用 `shared_preferences`。
5. 国内镜像（已为本机用户配置，换机器时重新执行）：

```powershell
[Environment]::SetEnvironmentVariable('PUB_HOSTED_URL','https://pub.flutter-io.cn','User')
[Environment]::SetEnvironmentVariable('FLUTTER_STORAGE_BASE_URL','https://storage.flutter-io.cn','User')
```

## 运行与构建

```powershell
flutter pub get
flutter run -d windows      # 桌面端
flutter run -d <android-id> # 移动端
flutter build windows --release
flutter build apk --release
```

iOS 需在 macOS 上 `flutter build ios`。

Windows 产物自带 VC++ 运行库：`windows/CMakeLists.txt` 在 `install` 阶段把 VS 自带的
`msvcp140*.dll` / `vcruntime140*.dll` / `concrt140.dll` / `vccorlib140.dll` 拷到 exe 旁边
（app-local 部署）。否则没装过「Microsoft Visual C++ 2015-2022 可再发行组件包」的计算机会在
启动时直接报「找不到 vcruntime140_1.dll」。找不到运行库时 CMake 只打 warning，可以加
`-DMSVC_CRT_DIR=<...\Microsoft.VC143.CRT>` 指定目录；`flutter build windows` 之后的
`cmake --build ... --target INSTALL` 会把它们装进 `build/windows/x64/runner/Release`。

## 接口与加密

接口、字段与加密协议完全沿用旧项目，未做任何服务端改动：

- 学校发现：`GET https://hagateway.zykj.org/api/discovery/{schoolCode}`
- 登录：`POST {server}/api/TokenAuth/Login`、`GET /api/services/app/User/GetInfoAsync`、`POST /api/TokenAuth/RefreshToken`；新设备登录返回 `needSmsVerification: true` 时先 `POST /api/TokenAuth/SendNewDeviceSmsVerificationCode` 发送验证码，再带 `smsVerificationCode` 重新登录
- 云笔记：`/CloudNotes/api/Notes/*`、`/CloudNotes/api/Resources/*`
  - 参数与响应体都是 **AES-ECB/PKCS7 + Base64**，key 由当天日期动态生成（`lib/core/config/app_config.dart` 的 `generateZyAesKey`，与旧实现一致）
  - GET 参数密文直接拼在 `?` 之后，不带参数名
- 其余：图库 `PictureLibrary/*`、测评 `Task/*` + `LearningSituations/*`、错题本 `MistakeBook/*`、专栏 `appWebSite/*`、优客畅学 `/SelfStudy/api/Learn/*`（含 `startQuiz` / `updateQuiz` / `CompleteQuiz` / `showQuiz`）+ `Channel/All`、随身答 `Quora/*`、网阅联考 `/api/dn/GetDnUrl`

401 时统一走「refreshToken → 本地凭据重登 → 重试一次」，失败清空会话回登录页。

## 本期已实现

- 多账号登录/切换/删除，凭据保存在应用数据目录的 JSON 文件（`accounts.json` / `session.json` / `settings.json`），设置页可查看数据目录路径；新设备登录走短信验证码（自动发送、60 秒冷却、验证后带 `smsVerificationCode` 重登），登录页与添加账号页都会弹验证码框
- 登录上报与封禁拦截（`tbapi.loshop.com.cn`），命中封禁全屏阻断
- 资源：文件夹导航、面包屑、全部笔记视图、搜索、回收站、重命名、移动、移入回收站、新建文件夹 / 新建笔记、笔记导出 PDF、笔记下载 zip
- 图库：网格分页、FAB →「上传图片」→ 相册/拍照（OSS STS 直传 + `AddPictureAsync`）、大图详情（打开原图 / 下载 / 移入回收站）
- 图片预览：全局统一灰色遮罩，支持拖拽 / 双指 / Ctrl+滚轮缩放，左上关闭、右上下载；内容图片和 WebView 里的 `<img>` 都接入（头像、课程封面除外）
- 测评：已完成/待处理/全部三个作业列表、题目（题干/答案/解析/知识点）、自动识别本人错题、加入官方错题本（WebView 截图上传缩略图）、导出客观题答案 xlsx、概览（总分/均分/最高最低 + 五项进度 + 学生成绩表）、题目分析（分组递归 + 错误学生姓名）
- 错题本：books → items → 详情（解析题干/答案/解析 + 笔记截图 + 图片笔记）
- 学习：在线专栏（学科/专栏/搜索 + 文章 HTML 附件卡片）、我的收藏、我的消息（含已读上报）、优客畅学（在学课程 / 公开课程、订阅与取消订阅、课程目录、章节、习题做题 / 查看解析 / 画板作答）
  - 附件处理：`<img>` 代理、`<video>`/`.pdf-wrapper` → 附件卡片、章节内 `<object>`/`<video>`/ppt/pdf/image-block/习题 改写，点击拦截到附件查看器，支持下载与「下载源文件 .rcf」
  - 附件预览：PDF（pdfx/PDFium）、视频（media_kit）、图片、PPT（内置 `@vue-office/pptx` 在 WebView 中渲染，支持文字/图片/表格/组合/图表，无需 Office），右上角均可下载
  - 未知格式：进入 App 内文件信息页，提供显式「下载文件」按钮，不再自动跳系统浏览器
- 问答：官方 M3 TabBar 领域分类（最左收藏分类，可横向滚动：Shift+滚轮 / 鼠标拖动 / 手势拖动，桌面靠左，指示条带动画）、关键词 M3 搜索框（桌面在分类栏右侧 / 移动端为 AppBar 搜索按钮）、学科/更新时间/参与时间/关注状态筛选（桌面弹窗 / 移动端底部抽屉）、未读角标（底部问答 tab 数字、分类 tab、卡片未读态；进入详情调 ResetReadState，返回刷新）、图片搜索问题（FAB → 相册/拍照 → OSS → SearchQuora 独立结果页）、收藏（卡片/详情星标、收藏列表懒加载 GetCollectSessions）、滚动懒加载与自动填充、消息卡片（快照图预览 + 画板入口 + 文字回复）
- 问答分类：`GetCatalogs` 里 `sort == 0` 的「讨论中 / 已归档」是系统分类，固定在最前，不可改名、删除或参与拖动排序；自定义分类按 `sort` 升序。桌面端右击分类栏、移动端长按分类栏打开「编辑分类」（桌面弹窗 / 移动底部抽屉）：`AddCatalog` 新建、`UpdateCatalog` 改名、`DeleteCatalog` 删除、`AlterQuoraCatalogSortAsync` 拖动每行左侧「三」图标排序；右侧编辑/删除按钮固定在行尾，关闭后重拉 `GetCatalogs` 校正 tab 条与未读角标
- 问答移动：桌面端右击、移动端长按问题卡片进入多选（AppBar 显示「已选 N 项」，支持全选/取消），点「移动到分类」选择目标分类后调 `Quora/MultiChangeCatalog`（`catalogId` + `sessionIds` 批量提交）；桌面弹窗 / 移动底部抽屉，自动排除当前分类，成功后重载列表并刷新分类角标。收藏列表是虚拟分类，不支持移动（长按/右击会提示）
- 问答画板编辑器：对齐官方随身答工具集——手写/直线/虚线/荧光笔，三档粗细，官方黑 `#000000` / 灰 `#EEEEEE` / 红 `#FF4931` + 自定义取色；橡皮三档；选择/移动/缩放/旋转（非文字对象四角缩放 + 顶部旋转手柄，文字单手柄调整换行宽度）；手势与按钮缩放、平移；插入相册/拍照图片（桌面走 file_picker）、文本框、矩形/椭圆/三角形；背景白/黑/蓝/绿 + 横线/网格；录制时间线与录音；录制裁剪（起止时间，录音只能裁结尾）
  - 选中对象后，选择框底部浮出操作列表：笔迹/文字「编辑」、图形「边框」、图片「删除」，以及「删除」；编辑可改颜色与粗细/字号
  - MD3 Expressive：无阴影、描边面板、大圆角；返回/保存/缩放浮在画板之上，画板铺满可用区域
  - 保存时自动按内容适配页面尺寸，避免竖屏画板导出成下方大片空白的长条；ZIP 结构仍为官方 `quora_v2`（`page_router.bin` + `<uuid>/{header,router,snapshot,screenshot}` + `*_touch.bin`/`*_command.bin`，录制时含 `res/audio`）
  - 入口：详情页 FAB「回复」、列表 FAB「提问」
- 问答「懂了」：进入本人发起的会话详情时，右上角显示「懂了」（`Quora/SetSessionState`，`state: 2`）；已标记的会话显示「已懂了」。本人判定用 `GetSessionById` 的 `askUserId` 与当前登录用户比对
- 问答提问：列表 FAB「+」→「提问」→ 选择课程并填写标题（`StudentUser/CoursesSubscribed`，仅显示 `allowQuora && state == 1` 的课程名称；桌面/平板弹窗，手机底部抽屉）→ 画板作答 → 画板 ZIP 与预览图上传 OSS（`quora_v2`）→ `Quora/CreateSession`（`courseId`、`content`、`snapshot`、`summary`）→ 打开新建会话
  - 请求头与官方学生端一致：`AppName: com.zykj.student.dialogue`、`AppVersion: 10104`
- 问答回复：详情右下 FAB「+」→「回复」；画完板后上传 ZIP/预览图 → `Quora/AddMessage`（`content`、`sessionId`、`snapshot`）→ 刷新并定位到最新消息
- 主页：账号卡片、未完成测评统计、功能入口（选课 / 网阅联考 / 问卷调查 / 应用下载 / 修改密码 / 开发工具 / MCP 服务）；「设置」只留在右上角 AppBar，设置页里再进「关于」，功能区不再重复放这两个入口
- 修改密码：主页「修改密码」→ 填当前密码、新密码、确认新密码 → `POST /api/services/app/User/ChangePasswordAsync`（`{"oldPassword","password"}`；ABP 业务失败也是 HTTP 200，只能看 `success` 与 `error.message`）→ 成功后把新密码同步写回本机 `accounts.json`，自动登录与 401 恢复不会再拿旧密码；插件登录的账号不显示该表单
- MCP 服务：主页「MCP 服务」卡片 + 管理页。内置本地 Streamable HTTP MCP 服务（JSON-RPC 2.0，令牌鉴权，仅监听 127.0.0.1），把账号、云笔记、图库、测评、错题本、专栏、优客畅学、随身答、消息、应用下载、插件等能力封装为 `tb_*` 工具；App 内所有业务 WebView 都会注册，MCP 可实时读取页面 `innerText` 与 `document.documentElement.outerHTML`，也支持执行 JS、跳转、刷新、前进/后退，并以 `webview://<id>/text|html` resources 暴露。Android 端开启 MCP 时自动启动前台服务 + 常驻通知，并支持授权后显示可拖动的 MCP 状态悬浮窗，避免切后台被系统回收。详见 [docs/mcp.md](docs/mcp.md)
- 网阅联考：主页「网阅联考」→ `GET /api/dn/GetDnUrl?clientType=2`（`AppName: com.zykj.insight`、`AppVersion: 1`）换取东泥免登录地址 → 内置 WebView 打开官方移动端，支持刷新、页面后退、浏览器打开；入口地址带有效期，加载失败重试时重新取地址
- 问卷调查：主页「问卷调查」→ 内置 WebView 打开学校网页端 `{webServer}/index.html?time=…&apiHost=…&apiToken=…&schoolCode=…#index/questionnaireQuery`（与旧版满意度 App 同一页面；`webServer` 缺失时按 `apiHost` 推导 `school` 域名，dev/test 走演示环境）。网页接口 401 时调 `window.JsToJava.refreshToken()`，原生侧按「refreshToken → 本地凭据重登」恢复登录态后带新 token 重载当前路由；支持刷新、页面后退，加载失败重试重新生成地址
- 启动/加载画面：使用旧版优客畅学 `splash.9.png`（Android 原生启动图用九宫格；iOS 启动图、Windows 窗口底色和 Flutter 首屏使用同源无标记图）
- Windows 托盘：关闭窗口默认隐藏到系统托盘而不退出程序，MCP / 下载 / 登录态继续运行；单击或双击托盘图标恢复窗口，右键菜单提供「显示主窗口 / 退出中育Toolbox」，首次隐藏会弹出提示；资源管理器重启后自动恢复托盘图标。点「退出」时先通过 `zhongyu_toolbox/app` 通道通知 Dart 侧收尾（`AppExitCoordinator`，等正在进行的笔记保存/上传），再由原生侧 `TerminateProcess` 硬退出——不走窗口销毁那套优雅析构，因为部分显卡驱动在销毁 ANGLE/D3D11 设备时会死循环，导致进程残留在任务管理器里。
- 其它：中育应用下载（`CheckUpdateAsync` + APK 完整性/包名校验 + SHA-256）、关于与检查更新、OSS 上传调试、云笔记 API 解密（粘贴 URL / 响应 JSON / 密文，按日期生成密钥并支持前后 7 天自动探测）
- 设置 / 关于（M3E）：两页都改成 Material 3 Expressive 版式——26dp 圆角色调面板、40dp tonal 图标块、组内不画分隔线（`lib/shared/widgets/md3e_surfaces.dart`）。关于页顶部是 M3E 的「曲奇 / 花」形状家族底纹（`md3e_shapes.dart`，极坐标扇贝形 + 缓慢旋转呼吸），中央叠 TB logo 徽标；徽标字形是从 `assets/icon/icon.png` 抠出的透明白色字形 `assets/icon/logo_mark.png`，按主题色着色。背景音乐换成 `assets/about_theme.ogg`（DYNAMITE 的 XM 经 libmodplug 转码，循环播放、音量 45%）
- 问题反馈：独立页面 `/feedback`（不再用弹窗）——问题描述、联系方式、最多 9 张截图，截图先传中育 OSS 再把 URL 交给 `Application/Feedback/ProblemReport`；关于页与设置页都进这个页面

## 后续计划（需要额外决策）

- 云笔记「导入 PDF 文档」：需要把 PDF 渲染成图片（pdfium / Android PDFRenderer），会引入原生库，需三端分别验证
- 笔记矢量画板渲染（`snapshot.bin` + `data.mdb`）：需移植 ezy-board-viewer 解析器，已留 `NoteBoardRenderer` 抽象
- 一键订正（`examAutoReview`）
- 领创（linspirer）与本地分享（ShareView）

详细方案见 [PLAN.md](PLAN.md)。

## 插件开发与上架

- [详细插件开发指南、教程与官方上架流程](docs/plugin_development.md)
- [Flutter/EVC 插件模板](plugin/template/README.md)
- [获取用户名示例插件](plugin/example/README.md)

## MCP 接入

- [MCP 服务使用说明、客户端配置与工具目录](docs/mcp.md)

## 官网页面

`site/` 是纯静态的下载页 + 更新日志（首屏 / 功能 / 下载 / 更新日志），版式参考
[FlClash 官网](https://github.com/chen08209/FlClash)（GPL-3.0）并按 MD3E 配色改写，
文案、安装包列表与版本数据都来自本仓库。发布数据由
`node site/tools/build-data.mjs` 从 GitHub Releases 生成，发版后重跑一次即可。

站点发布在本仓库的 `homepage` 分支；安装包同时发布到自建 Gitea
（`LoshopStudio/ToolboxRelease`），下载链接指向那里。细节见 [site/README.md](site/README.md)。
