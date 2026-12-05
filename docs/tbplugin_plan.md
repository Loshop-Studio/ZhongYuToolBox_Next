# TbPlugin 计划：Go 插件 SDK、全量 Flutter/MD3 映射与可变组件树

> 目标：插件作者只用 Go 写 `TbPlugin` 程序，在进程内**建立一棵可变的组件树**，
> 直接改节点属性；Flutter 宿主自动收到增量并更新对应 Widget。
> 同时把 TB 的界面、事件、文件选择、画板、视频全部暴露给插件。
> manifest 不再声明页面/按钮，注册全部写进 Go 代码（static / dynamic 两种）。

---

## 0. 结论与范围

| 项 | 决定 |
| --- | --- |
| 插件形态 | 普通 Go 可执行文件，stdio 上跑 NDJSON；Android 由 `pluginhost` APK（已实现）执行 |
| 组件树 | **宿主侧镜像 + 稳定 node id + 增量 patch**，不是每次全量 render |
| 组件覆盖 | 从 Flutter SDK 源码生成 schema，覆盖全部公开 Widget/构造参数；"宁滥毋缺" |
| 布局/属性 | 由 schema 生成 JSON 编码器 + Dart 工厂 + Go 类型化 API |
| 复合组件 | 画板渲染/编辑、视频、PDF/PPTX/HTML/WebView 等作为宿主复合节点 |
| 注册 | manifest 只留 id/name/version/runtime/bin；页面/按钮在 Go 代码里声明 |
| static | 安装时用 `--declare` 跑一遍，输出写到 `static.json` |
| dynamic | 触发条件时用 `--query` 询问插件（或复用已打开会话） |
| 文件 | 宿主选文件，插件拿 `FileRef`；大文件由 pluginhost 落地成插件可读路径 |
| TB 界面/事件 | 导航到所有宿主路由 + 可嵌入的宿主组件 + 全局事件总线 |

非目标（本计划不做）：

- 把 Flutter 的 InheritedWidget / RenderObjectWidget 原样暴露（用复合组件代替）；
- 让插件直接操作 `Widget`/`Element` 对象（跨进程不可能）；
- 在 Android 上绕过 `pluginhost` 直接 exec（已确认不可行）。

---

## 1. 总体架构

```
┌──────────────────────────── Flutter 主 App（target 35）────────────────────────────┐
│  TbHost                                                                             │
│   ├─ PluginSession（stdio/socket 传输、NDJSON 编解码）                                │
│   ├─ NodeStore：node id → TbNodeModel（props/children/values）                        │
│   ├─ TbWidgetFactory：schema 生成的 Widget 工厂                                       │
│   ├─ CompositeRegistry：BoardView / BoardEditor / VideoPlayer / HtmlView …            │
│   ├─ HostBridge：nav / files / events / account / http / storage                     │
│   └─ RegistryStore：static.json + dynamic query 缓存                                  │
└───────────────▲──────────────────────────────────────────────────────────────────────┘
                │ AIDL（签名校验） + loopback TCP
┌───────────────┴──────────── PluginHost APK（target 28）──────────────────────────────┐
│  解压插件 → chmod → ProcessBuilder → 字节原样转发（已实现）                            │
└───────────────▲──────────────────────────────────────────────────────────────────────┘
                │ stdio NDJSON
┌───────────────┴──────────────── Go 插件进程（TbPlugin SDK）──────────────────────────┐
│  App / Registry / Ctx / Node（可变树） / Files / Commands                            │
└──────────────────────────────────────────────────────────────────────────────────────┘
```

要点：

- 插件和 Flutter 之间只有 JSON；两边各自维护树。
- 插件侧 `Node.Set*` 立即产生 patch；宿主只更新受影响节点，不整页重建。
- 复合组件（画板/视频）不经过 JSON 逐帧传输，只传数据/资源引用和事件。

---

## 2. 可变组件树（核心）

### 2.1 模型

插件侧：

```go
root := tb.Column(tb.Padding(16), tb.Gap(12))
title := root.Add(tb.Text("点击 0 次"))
btn := root.Add(tb.FilledButton("加一", func(ctx *tb.Ctx) {
    n := ctx.State("count").Int()
    n++
    ctx.State("count").Set(n)
    title.SetText(fmt.Sprintf("点击 %d 次", n))   // 直接改属性
    btn.SetEnabled(n < 10)
}))
```

- 每个节点有稳定 id（`n1`、`n2`…），由 SDK 分配；
- `Add/Insert/Remove/Move/Clear` 改结构，`SetX` 改属性；
- 所有修改写入一个 **op 队列**，在事件回调返回后 / 16ms 节流后 flush 一次 `patch`；
- 同一节点同一属性在一次 flush 内只保留最后一次（coalesce）；
- 宿主按 op 顺序应用，保证最终一致。

### 2.2 宿主侧

- `TbNodeModel`：`id, type, props, children, values`；
- 每个节点对应一个 `StatefulWidget`，监听自己的 `ValueNotifier`：
  - `set` 只通知该节点 → 只重建该 Widget；
  - 结构变化通知父节点；
- key = node id，保证 `TextField` 光标、滚动位置、动画状态不丢；
- 输入类组件的 controller / focusNode / scrollController 由宿主按 node id 管理，插件只收发 value/事件。

### 2.3 patch 协议

```json
{"t":"patch","payload":{"seq":12,"ops":[
  {"op":"set","id":"n7","props":{"text":"点击 1 次"}},
  {"op":"insert","parent":"n3","index":2,"node":{"id":"n9","type":"Divider","props":{}}},
  {"op":"remove","id":"n10"},
  {"op":"move","id":"n4","parent":"n3","index":0},
  {"op":"replace","id":"n5","node":{...}}
]}}
```

- 首帧仍是 `open` 后的一次全量 `tree`；之后全部走 `patch`；
- 每个 op 校验：id 存在、父节点存在、index 合法；非法 op 返回错误并标记插件异常；
- 大列表（>500 节点）先保证正确性，后续再做虚拟化/分片。

### 2.4 事件

- 宿主 → 插件：`{"t":"event","payload":{"node":"n7","event":"press","args":[]}}`；
- 插件 SDK 按 node id + event 名找 handler；
- 输入事件带值：`change` → `["text"]`，`submit`、`longPress`、`secondaryTap`、`scroll` 等；
- 事件回调在插件主循环执行；长任务必须 `go func()`，完成后调用 `ctx.Refresh(node)` 或改属性触发 patch。

---

## 3. 全量 Flutter/MD3 映射（"宁滥毋缺"）

### 3.1 不手写几百个组件，用 schema 生成

Flutter 没有运行期反射，但可以在**构建期**从 SDK 源码提取：

```
tool/tb_schema/
  analyze.dart        # 用 analyzer 解析 Flutter SDK 的 widgets/material/cupertino
  schema.json         # 单一事实来源：widget/constructor/参数/类型/默认值
  generate_dart.dart  # 生成 tb_widget_factory.g.dart
  generate_go.dart    # 生成 TbPlugin 的类型化组件 API
  coverage_report.md  # 覆盖率与未映射参数清单
```

流程：

1. 读取 `FLUTTER_ROOT/packages/flutter/lib/src/{widgets,material,cupertino}/*.dart`；
2. 找出所有公开的 `Widget` 子类及其公开构造参数；
3. 参数类型映射到 JSON 类型系统（见 3.3）；
4. 生成：
   - Dart：`Widget buildTbWidget(String type, Map props, List<Widget> children)` 的 `switch`；
   - Go：`tb.Text(...)`、`tb.FilledButton(...)` 等构造函数与 `SetX` 方法；
   - 属性元数据：枚举值、默认值、是否必填、是否子节点；
5. CI 对比生成结果，Flutter 升级导致 schema 变化时给出 diff。

**"宁滥毋缺"的落地标准**：

- 默认收录所有公开 Widget；只有明确不可序列化的才进 denylist，且必须在
  `coverage_report.md` 写明原因；
- 参数默认全量映射；无法映射的类型必须显式标记 `unsupported`，CI 统计数量；
- 每个 Flutter 版本升级后重新生成，覆盖率不能下降。

### 3.2 覆盖范围

| 类别 | 示例 | 策略 |
| --- | --- | --- |
| 基础 | Text/RichText/Icon/Image/Divider/Badge/Tooltip | 直接映射 |
| 布局 | Row/Column/Stack/Wrap/Flex/Expanded/Align/Padding/SizedBox/AspectRatio/ConstrainedBox/Intrinsic* | 直接映射 |
| 滚动 | ListView/GridView/PageView/SingleChildScrollView/CustomScrollView + Sliver* | 直接映射；Sliver 用 slivers 属性 |
| MD3 结构 | Scaffold/AppBar/NavigationBar/NavigationRail/Drawer/BottomSheet | 直接映射；弹层走命令 |
| MD3 按钮 | Filled/Filled.tonal/Elevated/Outlined/Text/Icon/FAB/ExtendedFAB | 直接映射（variant 属性） |
| MD3 选择 | SegmentedButton/Chip/FilterChip/ChoiceChip/Checkbox/Radio/Switch/Slider/RangeSlider | 直接映射 |
| MD3 输入 | TextField/SearchBar/DropdownMenu/MenuAnchor/DatePicker(命令)/TimePicker(命令) | 直接映射 + 宿主 controller |
| MD3 展示 | Card.filled/outlined/elevated/ListTile/ExpansionTile/Stepper/DataTable | 直接映射 |
| 反馈 | ProgressIndicator/SnackBar(命令)/Dialog(命令)/Banner | 组件 + 命令 |
| 动效 | AnimatedContainer/AnimatedOpacity/AnimatedSwitcher/AnimatedPadding/AnimatedAlign/AnimatedCrossFade/Hero(受限) | 直接映射 |
| 手势 | GestureDetector/InkWell/Draggable/Dismissible/ReorderableListView | 事件映射 |
| 绘制 | CustomPaint/CustomPainter/ShaderMask/ClipPath | 不支持任意 painter；提供宿主复合组件/Canvas 指令 |
| 平台 | PlatformView/WebView/Video/Board | 复合组件 |

明确排除（有替代）：

- `InheritedWidget`、`InheritedModel`、`Theme`/`MediaQuery` 等上下文类：宿主统一提供；
- `RenderObjectWidget` 子类（如 `Flow`）除非构造参数可序列化；
- 需要 `BuildContext` 才能工作的回调、`CustomPainter`、`TickerProvider`。

### 3.3 属性类型系统

| Dart 类型 | JSON | 说明 |
| --- | --- | --- |
| String/int/double/bool | 原样 | |
| Color | `"#AARRGGBB"` 或语义 token `"primary"` | 语义 token 跟主题 |
| EdgeInsets(Geometry) | `number` / `[h,v]` / `[l,t,r,b]` | |
| Alignment/AlignmentDirectional | 字符串枚举 | |
| MainAxisAlignment/CrossAxisAlignment/… | 字符串枚举 | 未知值→默认 + 警告 |
| TextStyle | 对象子集 + 扁平快捷属性（fontSize/color/weight/height/letterSpacing） | |
| BoxDecoration/ShapeBorder | 对象（color/gradient/borderRadius/border/shadow） | |
| 枚举 | 字符串（camelCase） | 生成允许值列表 |
| 回调 | `{"$event":"press"}` | 宿主回传 node id + event |
| Widget/List<Widget> | 子节点 | |
| 其他对象 | `unsupported` + 原因 | 覆盖率报告 |

### 3.4 未映射兜底

- 开发期：宿主返回 `error`（带 widget/参数名），插件崩溃可见；
- 运行期：未知 **属** 忽略并记日志；未知 **组件** 渲染占位块（与现在一致）；
- `tb.Raw` 逃生舱：允许插件传 `type + props`，仍走同一工厂；不存在"任意 Flutter 代码"。

### 3.5 版本

- manifest/declare 记录 `tbApi: 2`、`flutter: 3.38.7`、`schemaHash`；
- 宿主只接受匹配的 `tbApi`；schemaHash 不匹配时给出明确错误；
- 生成器与宿主同仓，CI 保证一致。

---

## 4. 复合组件：画板、编辑、视频、其他

这些不走通用 schema，由宿主手写适配器，props/events/commands 固定。

### 4.1 `BoardView`（zip 画板渲染/回放）

宿主实现：复用 [BoardZipViewer](../packages/zy_board_renderer/lib/src/board_zip_viewer.dart)。

```go
view := tb.BoardView(tb.BoardSource{
    URL: "https://.../answer.zip",   // 或 File: <FileRef> / Bytes: []byte
    AutoPlay: true, Loop: false, Fit: "contain",
})
view.On("ready", func(ctx *tb.Ctx, info tb.BoardInfo) { ... })
view.On("ended", func(ctx *tb.Ctx) { ... })
```

| props | 说明 |
| --- | --- |
| `url` / `file` / `bytes` | 三种来源；URL 由宿主带登录态下载，file 走 FileRef |
| `autoPlay` / `loop` / `fit` / `background` | 播放控制 |
| `startPage` / `maxPages` | 分页 |

| events | |
| --- | --- |
| `ready` | `{pages, duration, size}` |
| `ended` / `pageChanged` / `error` | |

| commands | |
| --- | --- |
| `play/pause/seek/nextPage/prevPage` | 通过 node id 下发 |

### 4.2 `BoardEditor`（编辑渲染 + 插件自定义工具）

宿主实现：抽出 [BoardEditorPage](../lib/features/qa/board_editor_page.dart) 的编辑内核，
做成可嵌入的 `BoardEditorView(sessionId, submit)`。

- props：`sessionId`、`background`、`tools`（宿主工具 + 插件工具）、`initialDraft`；
- events：`draftChanged`（节流，带 zip/png 或增量）、`submitted`、`cancelled`、`error`；
- commands：`undo/redo/clear/setTool/setColor/exportPng/exportZip`；
- 大对象（笔迹、图片）不逐点走 JSON：宿主持有草稿，事件只传 `draftId` + 版本号，
  插件需要数据时用 `ctx.Board.Draft(draftId)` 拉取或导出。

**插件自定义工具**（已拍板支持）：

```go
editor := tb.BoardEditor(tb.BoardEditorProps{SessionID: draftID})
editor.AddTool(tb.BoardTool{
    ID: "arrow", Name: "箭头", Icon: "arrow",
    OnDown: func(c *tb.ToolCtx, p tb.Point) { c.Begin(p) },
    OnMove: func(c *tb.ToolCtx, p tb.Point) { c.Extend(p) },
    OnUp:   func(c *tb.ToolCtx, p tb.Point) { c.End(p) },
    // 实时预览：宿主画在草稿上方，不进 draft
    Preview: func(c *tb.ToolCtx) []tb.DrawOp {
        return []tb.DrawOp{tb.Line(c.Start(), c.Current(), c.Style())}
    },
    // 提交：变成 draft 里一个可撤销的 op
    Commit: func(c *tb.ToolCtx) tb.BoardOp {
        return tb.StrokeOp(c.Points(), c.Style())
    },
})
```

数据流：

```
宿主画布（指针事件，板坐标 + 压力/时间）
   → event: tool.down/move/up（60Hz 节流）
      → 插件 ToolCtx 累积
         → command: tool.preview（DrawOp 列表，宿主画预览层）
            → tool.up 时 command: tool.commit（BoardOp，宿主写入 draft、可撤销）
```

约束：

- `DrawOp` 是有限集合（polyline/line/rect/ellipse/text/image），不是任意绘制代码；
- 预览 ops 有大小/点数上限，宿主做坐标与点数校验；
- 工具提交的 `BoardOp` 进入宿主的 undo 栈，和宿主工具行为一致；
- 工具栏按钮由宿主根据 `BoardTool` 的 `ID/Name/Icon` 渲染，插件不写 UI；
- 插件工具可以调 `ctx.Board.Draft()` 读取当前草稿（只读快照），但不能直接改宿主内存。

### 4.3 `VideoPlayer`

宿主实现：复用 [NativeVideoView](../lib/features/study/video_player_page.dart)（media_kit）。

| props | |
| --- | --- |
| `url` / `file` | 网络或本地 |
| `autoPlay` / `loop` / `muted` / `controls` / `aspectRatio` | |

| events | |
| --- | --- |
| `ready`、`position`、`ended`、`error` | position 节流 |

| commands | |
| --- | --- |
| `play/pause/seek/volume/setSpeed` | |

### 4.4 其他可嵌入宿主组件

`HtmlView`（现有 ContentHtmlView）、`WebView`、`PdfView`、`PptxView`、
`NoteView`（笔记渲染器）、`ImageView`、`Markdown`。

每个复合组件都要：

- 声明 `props/events/commands`；
- 资源释放：节点移除 / 页面关闭时 dispose player/controller；
- 错误可降级：加载失败显示宿主错误块，不炸整页。

---

## 5. TB 界面与事件暴露

### 5.1 导航（所有宿主页面，路由表自动生成）

插件不复制 TB 页面，直接调宿主路由：

```go
ctx.Nav().Push("/note/123")
ctx.Nav().OpenExam(taskID, "题干")
ctx.Nav().OpenNote(fileID)
ctx.Nav().OpenRoute("/study/column/42")
ctx.Nav().List()   // 返回宿主路由表（启动时同步给插件）
```

**路由表自动生成**（已拍板）：

```
tool/tb_routes/gen_routes.dart   # 用 analyzer 解析 lib/router.dart 的 GoRoute
   → assets/tb_routes.json       # path / 参数名 / 是否 shell / 页面标题
   → lib/core/plugins/generated/tb_routes.g.dart  # 类型化 Nav 方法
```

- CI 在 `router.dart` 变更时重新生成，diff 不一致直接失败；
- 每个路由带参数 schema，插件可以校验参数后 `Push`；
- 插件自己的 `/plugin/:id/:page` 路由排除在外；
- `Nav.List()` 从 `tb_routes.json` 读取，安装新版本 App 后自动更新；
- 无法自动识别的动态参数（`state.extra`）在生成时标记为 `extra: true`，
  插件需传 `map[string]any`。

### 5.2 可嵌入的宿主组件

白名单：笔记列表行、测评卡片、图库缩略图、账号卡、专栏卡、题目卡、评论列表。
用 `tb.Host("NoteTile", tb.Props{...})` 引用，宿主实现与主题一致。

### 5.3 全局事件总线

```go
ctx.Events().On("account.changed", func(e tb.AccountEvent) {...})
ctx.Events().On("theme.changed", ...)
ctx.Events().On("network.state", ...)
ctx.Events().On("plugin.willClose", ...)
```

宿主发布：登录/切换账号、主题/深浅色、网络恢复、页面进入/离开、插件停用/更新。

### 5.4 宿主能力

`HTTP`（代理、注入 token）、`Storage`、`Account`、`Profile`、`Toast`、`SnackBar`、
`Dialog`、`BottomSheet`、`Share`、`Clipboard`、`Haptics`、`OpenURL`、
`Files`（见 §6）、`Log`、`Metrics`。

---

## 6. 文件接口（content:// 归宿主）

插件进程读不了 Flutter 拿到的 `content://`，因此：

```
插件: ref, err := ctx.Files().Pick(tb.PickOptions{Types: []string{"zip","png"}, Multiple: false})
      data, _ := ref.ReadAll(64 << 20)      // 小文件：RPC 分块
      path, _ := ref.Path()                  // 大文件：宿主让 pluginhost 落地，返回可读路径
```

`FileRef`：

| 字段/方法 | 说明 |
| --- | --- |
| `ID` / `Name` / `Size` / `MIME` | 元数据，不含 URI |
| `Read(offset, length)` | 分块读（base64），适合 <8MB |
| `ReadAll(max)` | 一次性读，超限报错 |
| `Path()` | 大文件落地到 pluginhost data，插件直接 `os.Open` |
| `Save(name, data)` | 宿主弹保存框/写 SAF，插件不接触 URI |

落地流程（Android）：

1. Flutter 用 file_picker 拿到 `content://`，读或直接开 PFD；
2. Flutter → PluginHost：`importFile(pfd)`（AIDL 新增方法），PluginHost 写入
   `files/imports/<uuid>`；
3. PluginHost 返回路径；Flutter 把路径通过 RPC 告诉插件；
4. 插件 `os.Open(path)`（与 PluginHost 同 UID）。

Windows：宿主直接复制到插件 `--data` 目录，返回路径。

约束：

- 只允许插件访问**用户明确选择**的文件；
- `Path()` 返回的目录在会话结束/定时清理；
- 写回宿主用 `Save`，不允许插件任意写主 App 目录。

---

## 7. 注册模型（取消 manifest 页面/按钮）

### 7.1 新 manifest

```json
{
  "id": "com.example.go",
  "name": "示例",
  "version": "1.0.0",
  "runtime": "go",
  "api": 2,
  "bin": {
    "windows-amd64": "bin/windows-amd64/plugin.exe",
    "arm64-v8a": "bin/arm64-v8a/plugin"
  }
}
```

没有 `pages`、`actions`。

### 7.2 static：安装时声明

插件实现：

```go
func main() {
    tb.Run(tb.App{
        Static: func(r *tb.Registry) {
            r.Page("home", "主页", tb.Icon("home"), Home)
            r.Action("tools", tb.PosNoteDetail, "工具", tb.Icon("build"), ToolsPage)
            r.Permissions("http", "files.read")
        },
    })
}
```

宿主安装时执行：

```
plugin --declare --json
```

输出：

```json
{"api":2,"pages":[...],"actions":[...],"permissions":[...]}
```

- 运行在独立进程，超时 5s，无 UI、无宿主会话；
- 结果写入 `plugins/<id>/static.json`，启动时读取；
- 失败则安装失败并展示 stderr；
- **注意**：declare 会执行插件代码（原生），安装确认页必须明确。

**权限语义（已拍板）**：

- 权限只在插件代码的 `Static` 里声明，由 Go 库生成 `permissions` JSON 发给宿主；
- 安装页展示完整清单，用户只能"全部同意"或"拒绝安装"，没有逐项开关；
- 宿主按声明给 RPC 方法做门禁（未声明 `files.read` 就拒绝 `files.*`）；
- 必须诚实说明：插件是原生可执行文件，权限是**知情同意 + 宿主能力门禁**，
  不是沙箱；它仍然可以直接读写文件/发网络。信任边界靠签名与安装确认。

### 7.3 dynamic：按条件询问

```go
Dynamic: func(q *tb.Query) []tb.Entry {
    if q.Position == tb.PosNoteDetail {
        return []tb.Entry{ tb.Action("export", "导出", tb.Icon("download"), Export) }
    }
    return nil
}
```

宿主在需要时执行：

```
plugin --query --json --context <base64>
```

或对已打开会话发 `{"t":"registry.query",...}`（省一次进程启动）。

**默认查询策略（待你最终确认）**：页面已打开 → 复用会话查询；
没有打开 → 起 `--query` 进程，超时 2s，结果按位置缓存到会话结束。

- 查询上下文：位置、当前页面上下文、账号、主题、时间；
- 结果不落盘，按会话/位置缓存（可配置 TTL）；
- 超时 2s，失败则视为无条目并记日志。

### 7.4 注册种类

| 种类 | 用途 |
| --- | --- |
| `page` | 完整页面（打开时起会话） |
| `action` | 菜单/按钮入口，指向 page 或 handler |
| `slot` | 向宿主指定位置嵌入组件 |
| `menu` | 动态菜单项 |
| `settings` | 设置项 |
| `command` | 无 UI，供其它插件/快捷方式调用 |

---

## 8. 协议 v2

新增/调整：

| 方向 | `t` | 说明 |
| --- | --- | --- |
| 宿主→插件 | `open` | 打开页面（含 pageId、context、host） |
| 宿主→插件 | `event` | `{node,event,args}` |
| 宿主→插件 | `patchAck` | 可选，确认 seq（调试用） |
| 宿主→插件 | `registry.query` | 动态注册查询 |
| 宿主→插件 | `file.result` / `rpcResult` | 文件/RPC 返回 |
| 宿主→插件 | `command` | 宿主发起的动作（如宿主菜单） |
| 插件→宿主 | `declared` | declare 模式输出 |
| 插件→宿主 | `tree` | 首帧全量 |
| 插件→宿主 | `patch` | 增量 |
| 插件→宿主 | `rpc` | HTTP/存储/文件/导航/账号 |
| 插件→宿主 | `registry.entries` | 动态注册结果 |
| 插件→宿主 | `log` / `error` | |

所有消息保持一行一条 JSON；错误带 `code/message/stack`。

---

## 9. TbPlugin Go 库

目录：

```
sdk/go/tb/
  run.go          Run(App) / 参数解析 / stdio 主循环
  app.go          App{Static,Dynamic,OnStart,OnStop}
  registry.go     页面/动作/slot 注册
  node.go         Node：Add/Insert/Remove/Move/Set/On
  state.go        会话状态（按 key）
  ctx.go          Ctx：Nav/Files/HTTP/Storage/Events/Commands
  props.go        属性编码（颜色/边距/枚举/回调）
  ui/             生成的全量组件 API（Text/Column/FilledButton/…）
  composite/      BoardView/BoardEditor/Video/Html…
```

关键 API 约定：

- `tb.Run` 负责握手、`--declare`/`--query` 分支、事件循环、patch flush；
- 所有 `Node` 方法线程安全（内部 mutex + 脏队列）；
- 回调里的 panic 被捕获成 `error` 消息，进程不退出；
- `ctx.Refresh(n)` 手动触发某子树重发（用于非属性数据变化）；
- 事件/命令/文件都有超时与错误返回。

---

## 10. 宿主 Dart 侧改造

| 模块 | 改造 |
| --- | --- |
| `PluginSession` | 改为 socket/stdio 会话；接收 `tree`/`patch`/`registry.entries` |
| `NodeStore` | id→模型 + 每节点 `ValueNotifier`，应用 patch |
| `TbWidgetFactory` | 由 schema 生成的 `build(type, props, children)` |
| `CompositeRegistry` | BoardView/Editor/Video/Html 等适配器 |
| `HostBridge` | nav/files/events/account/http/storage |
| `RegistryStore` | 读 `static.json`；dynamic 查询与缓存 |
| 安装 | 校验 manifest/bin；执行 `--declare`；写 static.json |
| 删除 | 删插件目录、注册缓存、临时文件 |
| 旧代码 | 移除 JS/EVC 运行时、`buildJsNode` 逐步替换为 schema 工厂 |

---

## 11. 性能与测试

目标：

- patch 平均 < 2 KB，单次 flush < 8 ms；
- 1000 节点页面首帧 < 150 ms（Go 进程已启动）；
- 属性修改只重建对应节点；
- 画板/视频不经过 JSON 逐帧。

测试：

- schema 生成器单测 + 覆盖率门禁；
- Dart 工厂 golden 测试（每个 Widget 一组 props 快照）；
- 协议 patch 应用单测（insert/remove/move/set 乱序/非法）；
- Go SDK 单测（节点树、flush、事件）；
- 端到端：真机/Windows 起插件、改属性、看 UI；
- 画板/视频在 Windows + Android 各跑一遍。

---

## 12. 迁移阶段

| 阶段 | 内容 | 验收 |
| --- | --- | --- |
| P0 | 协议 v2 + 可变树 + patch + 20 个核心组件 + static 声明 | Windows 跑通示例，改属性即时更新 |
| P1 | schema 生成器 + 全量组件/属性 + Go 类型化 API | 覆盖率报告；golden 测试 |
| P2 | 复合组件（BoardView/Editor/Video/Html）+ 文件桥 | 真机打开画板/视频/选文件 |
| P3 | dynamic 注册 + TB 路由/事件总线 + 宿主组件 | 菜单/按钮动态出现 |
| P4 | Android pluginhost 联调、CI、文档、删旧运行时 | 端到端安装/运行 |

---

## 13. 风险与决策

| 风险 | 说明 | 应对 |
| --- | --- | --- |
| "全量映射"是长期维护 | Flutter 升级会加参数 | schema 生成 + CI diff + 版本锁 |
| 生成代码体积 | 数百 Widget 的工厂 | 按需拆分/懒加载；Dart 编译可承受 |
| 可变树与 Flutter 状态 | controller/焦点/动画 | 宿主按 node id 管理瞬态状态 |
| 画板编辑嵌入 | 原页面是整页 | 抽内核为可嵌入 View；大对象走 draftId |
| 视频平台差异 | media_kit 各平台 | 复合组件内部降级 |
| 安装期执行 declare | 原生代码 | 安装确认、签名、超时、日志 |
| Android target 28 | 未来豁免可能收紧 | 保留 c-shared/WASM 退路 |
| 文件路径共享 | 跨 UID | 由 pluginhost 落地，路径只在 helper/插件间 |

已拍板：

1. `InheritedWidget` / `RenderObjectWidget` **只做复合组件，不硬映射**。
2. 画板编辑**支持插件自定义工具**（DrawOp 预览 + BoardOp 提交，见 §4.2）。
3. 权限在插件代码的 `Static` 里声明，Go 库生成 JSON；用户只能全部同意/拒绝。
4. TB 路由表**自动生成**（analyzer 解析 `router.dart`，见 §5.1）。

待确认（默认值已写进设计）：

- dynamic 查询默认"已打开会话复用、否则起 `--query` 进程"；
  如果你更想要"每次起进程"或"永远复用"，告诉我再改。

---

## 附：与现状的关系

- 复用：`pluginhost` APK、stdio/socket 协议骨架、`AppTheme`、`BoardZipViewer`、
  `NativeVideoView`、`BoardEditorPage` 内核；
- 替换：manifest 的 pages/actions、JS/Goja 运行时、全量树 render；
- 新增：schema 生成器、Go `TbPlugin` SDK、NodeStore/patch、复合组件注册、文件桥。
