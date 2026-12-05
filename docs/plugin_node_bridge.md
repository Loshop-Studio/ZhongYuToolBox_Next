# JS 插件运行时（Node）方案

> 把插件从「Dart 源码 → EVC 字节码 → flutter_eval 解释执行」换成
> 「普通 npm 包 → 内置 Node 运行 → 声明式 UI 树桥 → 宿主物化成 Flutter Widget」。
>
> 本文包含：现状诊断、Auto.js 的可迁移部分、桥的协议设计、包与安装流程、
> 安全与体积代价、迁移路线，以及本次已经跑通的 spike。

---

## 0. 结论先行

1. **现在的插件确实累赘，但根因不是“用 Dart”，而是“插件代码要在宿主进程里解释任意 Dart，并直接返回 Widget”。**
   为了做到这一点，必须把 Flutter 的构造函数逐个桥接、把入口限制成同步纯函数、把异步 HTTP 伪装成 `requestId` 轮询。
   这是 `dart_eval` 的能力边界，不是实现没写好。

2. **Auto.js 的桥之所以“薄”，是因为它根本没有跨语言边界。**
   Rhino 跑在 JVM 上，JS 里 `importClass(android.view.View)` 拿到的就是真正的 Java 对象；
   `ui.layout()` 把 XML 充气成真正的 `View`，`ui.<id>` 就是控件句柄，JS 直接调 setter。
   它的成本只有“跨线程”（脚本线程 → 主线程），没有“跨进程/跨运行时”。

3. **Flutter 抄不了这一套。** Widget 是不可变描述，不是控件句柄；Element/RenderObject 绑死在 UI isolate，
   别的线程/进程既不能构造也不能挂载；Flutter 也没有稳定的 setter API。
   所以正确的类比是 **React Native**，不是 Auto.js：
   **声明式节点树 + 宿主侧协调（reconcile）+ 事件 RPC + 少量命令通道。**

4. **推荐架构**：Windows 内置 `node.exe` sidecar，Android 内置 nodejs-mobile 的 `libnode`；
   插件就是普通 npm 包（`package.json` + `main`），**默认用 esbuild 打成单文件**，安装期不跑 npm；
   只有需要原生资源/动态 require 的插件才在桌面端 `npm i`。
   宿主只做三件事：起进程/给上下文、把 JSON 树物化成 Widget、把事件和宿主调用送回去。

5. **已经落地，不只是设计**：
   - 宿主桥：`lib/core/plugins/node/`
   - Node 运行时 + SDK：`assets/jsplugin_runtime/`
   - 示例插件（普通 npm 包）：`plugin/js-example/`、`plugin/js-profile/`
   - 正式接入：manifest 只认 node、安装校验入口、路由 `NodePluginRuntimePage`
   - 打包：`tool/plugin_pack.dart` + `plugin/template-node/`
   - Android：`JsHostChannel` + Kotlin 桥 + Gradle 条件打包（需自备 libnode）
   - 测试：`test/js_widget_builder_test.dart`、`test/js_plugin_session_test.dart`、
     `test/plugin_manifest_node_test.dart`
   - 本机实测：Node 20.18.0，冷启动到首帧 335 ms，热启动约 100 ms；
     挂载、`useState` 重渲染、宿主 HTTP（自动注入 Token）、插件私有存储全部跑通。

---

## 1. 现状拆解（为什么说它累赘）

### 1.1 执行链路

```
plugin.evc（dart_eval 字节码）
  → dart_eval Runtime（在 Flutter UI isolate 里同步解释）
  → 调用 manifest 指定的顶层函数
  → 函数必须返回 Flutter Widget
  → 宿主把它塞进导航栈
```

入口签名固定为四个参数（[plugin/template/lib/main.dart](../plugin/template/lib/main.dart)）：

```dart
Widget buildHome(
  Map<String, dynamic> pageContext,
  Map<String, dynamic> host,
  Map<String, dynamic> Function() getLatestHost,
  void Function(String pageId, Map<String, dynamic> context) openPage,
)
```

这个签名把三件事一起锁死了：**同步、无状态、只能用已桥接的 Widget**。

### 1.2 开发链路

[plugin/template/build.ps1](../plugin/template/build.ps1) 做了四件事：

1. `flutter pub get`（插件本身是一个 Flutter package）；
2. 从 **GitHub Release 的一个固定 asset id** 下载 `flutter_eval.json` bindings；
3. `dart pub global activate dart_eval 0.8.5`（全局装一个旧版本编译器）；
4. `dart_eval compile` 生成 `plugin.evc`，和 `manifest.json` 一起压成 zip。

也就是说，开发者要装 Flutter SDK、Dart、dart_eval，还要依赖一个随时可能 404 的 GitHub 资产。
这跟“写个 JS 包、`npm publish`”之间隔着三条工具链。

### 1.3 六条硬约束（都能在代码里找到）

| 约束 | 后果 | 证据 |
| --- | --- | --- |
| 入口必须**同步**返回 `Widget` | 不能用 `async/await`；请求只能“发起后由宿主重建页面” | `plugin_program_widget.dart` 的 `_executeCurrent()`；文档“不要在插件回调中使用 async/await” |
| 插件**没有自己的状态** | 连“点击次数 +1”都要靠宿主重建；输入框内容、滚动位置不可控 | 入口每次重渲染都从零算 Widget |
| Widget 必须**预先桥接** | 用到未注册的构造函数直接 `nonexistent external function`；`flutter_eval` 0.8.2 的覆盖面有限 | 文档“找不到外部函数”一节 |
| 在 **UI isolate 同步执行** | 死循环/大计算直接卡死整页，且无法抢占 | 文档“稳定性约束”：dart_eval 没有指令预算/取消接口 |
| 不能用 isolate / FFI / 平台通道 | 只能用纯 Dart 包；原生能力必须宿主先集成 | 文档“依赖选择和平台能力” |
| 版本**死锁** | `dart_eval 0.8.5` + `flutter_eval 0.8.2`（[pubspec.yaml](../pubspec.yaml) 47–48 行）都停在旧版本、上游更新极少，Flutter 一升级就可能整条链路崩 | — |

另外，HTTP 的设计也很绕（[plugin_http_service.dart](../lib/core/plugins/plugin_http_service.dart)）：
插件提交 `httpRequest(method, url, {requestId})` → 宿主异步请求 → 插件下次渲染时用 `getHttpResult(requestId)` 轮询状态。
这不是插件的错，是因为它没法 `await`。

### 1.4 “累赘”的量化感受

| 维度 | 现状（EVC） | JS/Node 目标 |
| --- | --- | --- |
| 开发者需要会 | Dart + Flutter + dart_eval 工具链 | JavaScript/TypeScript + npm |
| 一个“Hello World”要装 | Flutter SDK + Dart + dart_eval + 下载 bindings | Node（宿主内置） |
| 状态 | 无（宿主重建） | `useState` / 任意模块级状态 |
| 异步 | 不能 `await` | 原生 `async/await` |
| 生态 | 只能用宿主桥过的纯 Dart 包 | npm（纯 JS 包） |
| 调试 | EVC 堆栈 + 宿主日志 | Node 堆栈、Chrome DevTools（后续） |
| 新增一个组件 | 宿主升级 flutter_eval bindings | 宿主注册表加一条映射 |
| 发布 | 编译 `.evc` + zip + 索引站 | `npm pack` + zip + 索引站 |

---

## 2. Auto.js 到底该学什么

### 2.1 它的桥为什么“薄”

Auto.js / AutoX.js / AutoJs6 的脚本引擎是 **Rhino**（JVM 上的 JS 实现）。这带来两个直接结果：

- **JS 能看见整个 Java/Android 类库**：`importClass(android.widget.Button)`、`new android.widget.Button(ctx)`，
  不需要 IDL、不需要代码生成、不需要白名单。Rhino 的 Java 互操作是反射级的。
- **UI 是同一堆内存里的可变对象**：`ui.layout("标题", xml)` 把布局充气成真正的 `View`，
  XML 里的 `id` 直接变成 `ui.<id>` 句柄；`ui.btn.on("click", fn)` 就是 `setOnClickListener`。
  JS 改属性 = 改控件；不需要“重新渲染整棵树”。

所以 Auto.js 的“JS → UI 桥”几乎没有成本，它只有**线程纪律**（脚本线程 → 主线程 `ui.run`）。

### 2.2 一个容易被忽略的对照：Auto.js 自己的“插件”反而用了 JSON 协议

Auto.js 的第三方扩展不是同进程反射，而是**单独的 APK + 绑定 Service + SDK**，
参数以可序列化的 JSON 传递。原因很朴素：一旦跨进程，就只能传数据。

这条经验直接适用于我们：**跨进程的插件 ABI 必须是数据协议，而不是对象引用。**

### 2.3 Flutter 为什么不能照抄

| Auto.js 的前提 | Flutter 的现实 |
| --- | --- |
| View 是可变的原生对象 | Widget 是不可变描述，`build` 每次产生新对象 |
| JS 持有 View 引用，随时 setter | 没有稳定的“控件句柄”；`Element`/`RenderObject` 不对外承诺 |
| 主线程 = 脚本可以 post 过去 | UI isolate 独占 Element 树，别的 isolate 不能构造并挂载 Widget |
| 反射能覆盖整个 SDK | Dart 没有运行期反射，桥必须显式注册 |

结论：**对象桥不可行，必须走“数据桥”。**

### 2.4 可迁移的三件事

1. **一个薄但完整的宿主能力面**：UI 原语 + 宿主 API（HTTP/存储/导航/账号），不多不少。
2. **宿主侧物化 + 主线程纪律**：JS 永远不碰 UI 线程，所有 UI 变更都由宿主在 UI isolate 应用。
3. **协议可序列化、可版本化**：这样换引擎（Node / QuickJS / 未来的别的）不用改插件。

第 3 点是这次设计里最重要的决定：**我们把 ABI 定义在 JSON 上，而不是定义在 Node 上。**
Node 只是当前选定的运行时实现。

---

## 3. 目标架构

```
┌──────────────────────────── Flutter App（UI isolate） ────────────────────────────┐
│  JsPluginPage                                                                     │
│    ├─ NodePluginSession   ── 进程/通道生命周期、RPC 分发、超时、日志                 │
│    ├─ buildJsNode()       ── JSON 节点树 → Widget（组件注册表 + 属性规范化）          │
│    └─ JsRenderContext     ── 事件回传、TextEditingController 等瞬态 UI 状态          │
└───────────────────────────────────┬───────────────────────────────────────────────┘
                                    │  NDJSON（桌面 stdio / 安卓 channel）
┌───────────────────────────────────▼───────────────────────────────────────────────┐
│  Node 插件宿主（每插件一个进程 / 安卓为 libnode 内单实例 + 多 context）              │
│    host.js  ── 读协议、加载插件、转发 console、兜底异常                              │
│    sdk/     ── h()/ui.*、useState/useEffect、host.* RPC、渲染循环                    │
│    插件代码  ── 普通 npm 包，可 require 任意纯 JS 依赖                               │
└───────────────────────────────────────────────────────────────────────────────────┘
```

### 3.1 平台矩阵

| 平台 | 运行时 | 形态 | 说明 |
| --- | --- | --- | --- |
| Windows | Node 20 LTS `node.exe` | 子进程，stdio NDJSON | 最简单、崩溃隔离、能跑 `npm i` |
| Android | nodejs-mobile `libnode.so` | 应用进程内后台线程 + JNI/channel | 不能 spawn 子进程；stdio 换成 channel |
| iOS | 暂不提供（保留 EVC 或禁用插件） | — | nodejs-mobile 无 JIT + 商店审核风险 |
| macOS/Linux | 同 Windows（如果以后支持） | 子进程 | 无额外成本 |

> 安卓的 nodejs-mobile 目前跟进的 Node 版本落后于桌面 LTS（接入时要锁一个具体版本），
> 因此 SDK 需要把语法/内置模块限制在较低公共版本（建议以 Node 18 为基线）。

### 3.2 传输层

桌面端用 **stdin/stdout 上的 NDJSON**：

- 不需要监听端口，不触发防火墙；
- 一行一条消息，天然分帧；
- 插件里的 `console.*` 被 host.js 重定向成 `log` 消息，不会污染通道。

安卓端 nodejs-mobile 没有可用的 stdio 管道，改成它自带的 channel
（本质也是字符串消息），**消息体完全不变**。后续如果要更强的隔离/断线检测，
可以升级成 loopback socket + 一次性 token，协议仍不变。

### 3.3 启动时序

```
宿主                                     Node
 │  spawn(node host.js --root … --entry …) │
 │ ──────────────────────────────────────>│  加载 SDK、require 插件、mount()
 │ <───────────── {t:"ready", …} ─────────│
 │ ─────── {t:"init", page, host, env} ──>│  首次 render
 │ <──────────── {t:"render", tree} ──────│
 │  物化 Widget，页面可见                   │
 │ <────── {t:"rpc", method:"http"} ──────│  插件 await host.http(...)
 │ ───── {t:"rpcResult", ok, value} ─────>│  Promise resolve → setState
 │ <──────────── {t:"render", tree} ──────│
```

实测（本机 Windows，Node 20.18.0，示例插件）：
`spawn` → 首帧 **335 ms（冷）/ 97–109 ms（热）**。

---

## 4. UI 桥设计（核心）

### 4.1 三种可选模型

| 模型 | 做法 | 优点 | 致命问题 |
| --- | --- | --- | --- |
| A. 对象桥（Auto.js 式） | JS 持有 Widget 句柄，直接 setter | 增量更新最省 | Flutter 没有可变句柄；跨 isolate/进程不可能 |
| B. 命令式 handle | `create(type)` 返回 id，`setProp(id, k, v)` | 消息小 | 要在 JS 侧重造一套控件树/布局；状态归属混乱 |
| C. 声明式树 + reconcile | 每次 `render()` 返回整棵树，宿主 diff 成 Widget | 简单、异步友好、可测试、贴近 React | 大树序列化成本；需要 key 保持状态 |

选 **C**，并补一条**命令通道**（滚动、聚焦、弹 Toast 这类“非声明式”操作）：

```
{t:"command", payload:{target:"scroll:list1", name:"scrollTo", args:[0]}}
```

这不是妥协，是 React Native 走了十年的路：声明式描述 + 少量 imperative escape hatch。

### 4.2 节点协议

```json
{
  "type": "Column",
  "key": "root",
  "props": { "padding": 16, "gap": 12 },
  "children": [
    { "type": "Text", "props": { "text": "你好", "fontSize": 18 } },
    { "type": "FilledButton", "props": { "label": "加一",
        "onPress": { "$fn": "h3" } } }
  ]
}
```

约定：

- `type`：组件名，大小写敏感，当前 39 个（见 §5.1）。
- `key`：同一父节点下保持 Element/State 身份；输入框建议显式给。
- `props`：扁平属性，不做嵌套样式对象（跨语言最好传原始值）。
  - 颜色：`"#RRGGBB"` / `"#AARRGGBB"` / 整数；
  - 间距：`16` 或 `[水平, 垂直]` 或 `[左, 上, 右, 下]`；
  - 枚举：小驼峰字符串（`"center"`、`"spaceBetween"`），未知值回退默认；
  - 事件：`{"$fn":"h3"}`，`$fn` 是 SDK 分配的 handler id。
- `children`：字符串/数字会被 SDK 自动包成 `Text`，`null/false` 被丢弃。
- 未知 `type`：**降级成占位块并打日志**，不炸整页（见 §4.4）。

### 4.3 状态归属：谁拥有什么

这是桥设计里最容易翻车的地方。规则：

| 状态 | 归属 | 理由 |
| --- | --- | --- |
| 业务状态（计数、列表、表单语义） | JS | 插件作者用 `useState` 管理，重渲染即真相 |
| 瞬态 UI 状态（输入框光标/内容、滚动位置、焦点、动画） | 宿主 | Widget 重建时不能丢；JS 侧没有 controller 概念 |
| 登录态 / Token | 宿主 | 不进入 JS，`host.http` 代理时注入 |
| 插件私有数据 | 宿主（`storage` RPC） | 落在插件目录 `.zytb-data/`，可备份/卸载清理 |

输入框的具体做法：宿主用 `path + key` 作为稳定标识，`putIfAbsent` 一个 `TextEditingController`；
JS 只收 `onChange` 事件，`value` 只在首次创建时生效（受控模式以后再加 revision 协议）。
示例里的 `TextField` 连续输入不会丢字符，测试已覆盖。

### 4.4 未知组件为什么必须降级

`flutter_eval` 时代最痛的一条是：插件用了没桥接的构造函数，整页直接抛
`nonexistent external function`。动态语言插件应该允许“宿主版本旧 → 新组件不认识”，
所以映射表查不到时返回一个红色占位块 + `debugPrint`，页面其余部分照常工作。
这条在 `js_widget_builder.dart` 的 `default` 分支和 widget 测试里固定下来了。

### 4.5 事件流

- SDK 在序列化时遇到函数属性就分配 `h1/h2/...`，存进当前代的 handler 表；
- 宿主点击时发 `{t:"event", payload:{handler, args}}`；
- SDK 查表执行；查不到就静默丢弃（比如旧树上的按钮事件晚到）。
- 每次 render 会换一张新表，旧 id 自然失效；这比维护复杂引用计数更稳。

事件是“发后不管”的：插件若需要返回值/确认，走 `host.*` RPC（Promise）。

### 4.6 性能预算（首版够用，不提前优化）

- 示例页首帧 JSON 约 2.5 KB；100 个节点的列表约 10–20 KB。
- 本地 NDJSON 单次 < 1 ms，事件往返 1–3 ms（含进程调度），远低于 16 ms 帧预算。
- 超过 ~300 节点再考虑 patch 协议（保留 `key` 的 diff 或按子树 hash 跳过）。
- 宿主侧每次 render 都是整棵 `setState`；Flutter 的 Element 复用会兜住大部分成本。

---

## 5. 插件 API（SDK）

### 5.1 UI 原语（当前 39 个，含 MD3 组件）

```
布局   Scaffold AppBar Column Row Center Padding SizedBox Expanded Flexible
       Spacer Stack Wrap ListView SafeArea Divider
基础   Text Icon Image Card Container AnimatedContainer Opacity
交互   FilledButton(tonal) ElevatedButton TextButton OutlinedButton IconButton
       FloatingActionButton Chip ListTile SegmentedButton Switch Slider TextField
导航   NavigationBar Badge Tooltip
反馈   LinearProgressIndicator CircularProgressIndicator
```

属性是“语义优先”的：

- `color: 'primary' | 'onSurfaceVariant' | 'surfaceContainerHighest' …`，
  跟随宿主 MD3 主题（深色模式、动态取色都不用插件改）；
- `role: 'headlineSmall' | 'titleMedium' | 'labelLarge' …` 用 MD3 字体层级；
- `padding` / `gap` / `borderRadius` / `gradient` / `shadow` 都是普通值，
  序列化友好。

这套是“够用集”。真正要减少“每加一个功能就要升宿主”的，是第 2 层：

### 5.2 复合组件（宿主提供，插件零成本复用）

```
HtmlView      → 现有 ContentHtmlView（专栏/题目 HTML）
NoteList      → 笔记列表行
GalleryGrid   → 图库网格
UserCard      → 账号卡片
Markdown      → 轻量 markdown
WebView       → 现有 inappwebview
```

插件只需要 `{type:"HtmlView", props:{html:"…"}}`，不需要知道 Flutter 端怎么实现。
这也顺带解决“插件 UI 风格和宿主不一致”的问题。

### 5.3 hooks 与宿主 API

```js
const { mount, ui, useState, useEffect, host } = require('zytb-plugin');

function Home(ctx) {
  const [count, setCount] = useState(0);
  useEffect(() => { host.storage.set('last-run', Date.now()); }, []);
  return ui.Scaffold({ title: '示例' },
    ui.Column({ padding: 16, gap: 12 },
      ui.Text({ text: `你好，${ctx.host.displayName}` }),
      ui.FilledButton({ label: '加一', onPress: () => setCount(count + 1) }),
    ),
  );
}
mount(Home);
```

宿主 API（全部 Promise）：

| 方法 | 说明 |
| --- | --- |
| `host.http({method, path, headers, body})` | 宿主代理请求；相对路径拼 `apiBaseUrl`；同源自动注入 `Authorization` |
| `host.storage.get/set/remove` | 插件私有 JSON 存储（`pluginDir/.zytb-data/storage.json`） |
| `host.toast(message)` | 宿主 SnackBar |
| `host.openPage(pageId, context)` | 打开本插件注册的另一个 page |
| `host.account()` | 当前账号资料（不含 token） |
| `host.log(...)` | 写宿主日志 |

注意 `host.http` 的返回是 `{status, headers, body, json}`，
和现在 `plugin_http_service` 的响应结构保持一致，迁移时插件逻辑几乎不用改。

### 5.4 生命周期

`mount(component)` 只注册组件；`init` 消息到达后才首次 `render`。
页面关闭 → 宿主发 `dispose` → 进程退出，因此插件里的定时器、长任务会随进程一起结束，
不会跨页面泄漏。`useEffect` 的 cleanup 返回值暂未实现，下一迭代补。

### 5.5 表现力边界：能做出多复杂的 MD3 界面？

先看结果。下面这张图是真实链路产出的：起 Node 会话 → JS 渲染节点树 →
宿主物化成 Widget → Flutter 渲染管线光栅化（脚本见
[tool/js_md3_screenshot_test.dart](../tool/js_md3_screenshot_test.dart)）。

![JS 节点树渲染出的 MD3 页面](images/js_md3_demo.png)

图里没有一行宿主专有代码：渐变 Hero 卡、分段控件、统计卡、列表行、Chip、
进度条、Switch、FAB、底部导航，全部来自 JS 节点树；颜色和字号用的是语义
token，换主题/深色模式不用改插件。

结论：**视觉上限不取决于“桥”，而取决于宿主注册表**。因为最终物化的是真正的
Flutter Widget，圆角、阴影、ripple、字体、MD3 配色都是 Flutter 自己画的。

分三档看：

| 档位 | 典型界面 | 现状 |
| --- | --- | --- |
| 标准页面 | 列表 / 表单 / 详情 / 设置 / 卡片流 / 底部导航 | ✅ 39 个原语覆盖 |
| 复杂组合 | 渐变、阴影、圆角、徽标、分段控件、Chip、多栏布局 | ✅ 已支持 |
| 动效/手势/自定义 | Hero 转场、拖拽排序、折叠标题栏、自定义绘制、物理动画 | ⚠️ 需补 |

要补的四类能力（按性价比排序）：

1. **隐式动画**：`AnimatedContainer` 已可用；再补 `AnimatedOpacity` /
   `AnimatedSwitcher` / `AnimatedPadding`，“状态切换有过渡”就齐了。
2. **手势**：`onLongPress`、`onSecondaryTap`、`onPanUpdate` 和 `GestureDetector` 节点。
3. **Sliver**：`CustomScrollView` / `SliverAppBar` / `SliverList`，做折叠标题栏。
4. **自定义绘制**：给插件一个 `Canvas` 节点（路径/文字/图片的绘制指令列表），
   或者直接用宿主复合组件（图表、画板）替代。

不建议硬做的：

- 插件自定义 RenderObject / shader / 物理动画；
- 与宿主共享 Element 生命周期的 `Hero`；
- 直接调用任意 Flutter API（比如第三方主题扩展）。

这些统一用**复合组件**解决：宿主用 Dart 写 `Chart`、`NoteList`、`HtmlView`，
插件只传数据。插件拿到了原生表现力，桥也不用把整个 Flutter API 搬过来。

另外，弹窗/菜单/Toast 本质是“命令”而不是“树”，走命令通道：
`host.toast` 已实现，`showDialog` / `showMenu` 下一步加。

---

## 6. 包格式、安装与 `npm i`

### 6.1 插件 = 普通 npm 包

`plugin/js-example/package.json`：

```json
{
  "name": "zytb-plugin-demo",
  "version": "1.0.0",
  "main": "index.js",
  "peerDependencies": { "zytb-plugin": "*" },
  "zytb": {
    "id": "com.example.node.demo",
    "apiVersion": 2,
    "runtime": "node",
    "entry": "index.js",
    "permissions": ["http", "storage"],
    "pages": [{ "id": "home", "title": "JS 插件示例", "export": "Home" }],
    "actions": [{ "id": "open", "posId": "Homepage:Menu", "label": "JS 插件示例",
                  "icon": "code", "pageId": "home", "order": 10 }]
  }
}
```

- `zytb` 字段是唯一事实来源；
- `zytb pack`（后续提供）把它抽成 `manifest.json` 放进 zip，**现有 `PluginManager` 不用改解析逻辑**；
- 页面入口从 `library + function` 变成 `entry + export`，一个包可以有多个 page、每个 page 一个导出；
- `runtime: "node"`：**新版本只认这一种**，EVC 不再兼容，旧插件需要按新 ABI 重写
  （个人信息插件已移植，见 [plugin/js-profile](../plugin/js-profile/)）。

### 6.2 安装流程（接到现有实现上）

现有安装是 [plugin_manager.dart](../lib/core/plugins/plugin_manager.dart) 的 `_installPackage`：
校验 manifest → 解压到 staging → 换目录 → 写状态 → `reload()`。新增两步：

```text
1. 解压到 plugins/.<id>.installing
2. 校验 manifest / 入口文件存在
3. [新] 若声明了 dependencies 且未 bundle：desktop → npm i；mobile → 校验 node_modules 完整性
4. [新] 写入 install.lock.json（lockfile 哈希、npm 版本、时间）
5. 原子替换目录（现有逻辑）
6. 首次打开时的权限确认页（复用现有信任确认）
```

`npm i` 的调用方式（不依赖系统 PATH，全用内置运行时）：

```text
<runtime>/node.exe <runtime>/npm/bin/npm-cli.js install
  --omit=dev --ignore-scripts --no-audit --no-fund --prefer-offline
  --fetch-retries=2 --fetch-timeout=60000
```

- cwd = 插件目录；
- 超时 3 分钟，失败回滚 staging 并保留日志；
- 默认 `--ignore-scripts`：**绝不让依赖在安装时执行任意脚本**；
- 需要 postinstall 的包（esbuild/sharp 之类）在桌面端提示用户单独授权，
  安卓端直接拒绝（见下）。

### 6.3 `npm i` 的分平台策略（重要）

| | Windows | Android |
| --- | --- | --- |
| 安装期跑 npm | ✅ 可以 | ❌ 不建议 |
| 原因 | 有进程、有磁盘、有网络 | 无 shell/npm、脚本不能跑、几千文件、耗时分钟级、还要处理 ABI |
| 方案 | 真装，带缓存与回滚 | 发布期 `npm ci`，`node_modules` 打进包；宿主只校验 |
| 体积 | 依赖随包下载 | 包体变大，但安装瞬时、离线可用 |

如果一定要在安卓上跑 npm，技术上不是不可能（nodejs-mobile 是完整 Node），
但代价是：内置 npm（约 10 MB/上万文件）、首次安装几十秒、lifecycle scripts 全禁、
失败率高。**建议不做**。

替代方案（推荐给“不想让包变大”的插件）：发布期用 esbuild 打成单文件
`dist/index.js`，`package.json` 里声明 `"zytb": {"bundle": "esbuild"}`，
这样 `node_modules` 为 0，两端都不需要安装步骤。两种模式共存：

| 模式 | 适用 | 安装期 |
| --- | --- | --- |
| `bundle: "esbuild"`（推荐默认） | 绝大多数插件 | 不跑 npm |
| `dependencies` + `npm i` | 依赖有动态 require / 原生资源 / 不想打包 | 桌面跑，安卓预装 |

### 6.4 索引源 / zpi 的变化

现有 `index.txt` 那套（UUID + 版本 + 名称 + 介绍）可以原样保留，增量：

- 插件包内新增 `package.json`/`node_modules`（或单文件 bundle）；
- `detail.txt` 增加一行 `runtime: node`（可选，缺省按 manifest 判断）；
- 发布接口增加 `sha512`（SRI），安装时校验；
- 旧的 `evc` 包继续可装，宿主按 `runtime` 分派。

---

## 7. 安全模型

现在的插件已经是“完全信任”级别：文档明确写了“插件被授予完整文件系统权限……并可读取当前会话凭据”。
换成 Node 之后，这个边界只会更宽（`child_process`、`net`、任意 npm 依赖）。
必须明确：**这是信任边界，不是沙箱。**

分层措施：

1. **能力面收窄**：默认不把 `token` 交给 JS（spike 已实现，`host.http` 注入）；
   `fs` 只通过 `host.storage` 暴露插件目录，而不是 `require('fs')` 全盘。
2. **Node 权限模型**：桌面端可用 `--experimental-permission --allow-fs-read=<pluginDir> --allow-fs-write=<dataDir>`
   （Node 20 起可用），可挡住越界文件访问和 `child_process`。安卓端取决于 nodejs-mobile 的构建选项，需实测。
3. **安装期默认禁脚本**（`--ignore-scripts`），依赖变更要用户确认。
4. **签名/来源**：索引源 + `sha512` + 首次安装确认页展示权限清单（现有页面可扩展）。
5. **原生 addon 一律禁止**：`.node` 二进制和 nodejs-mobile 的 ABI 不兼容，也破坏跨平台。
6. **进程隔离**：桌面端一插件一进程，崩溃/死循环不影响主程序；安卓端至少用 `worker_threads` 包一层
   （需确认 nodejs-mobile 支持），否则一个 `while(true)` 会卡住整个 Node 实例。

---

## 8. 体积与性能

| 项 | 实测/估算 | 说明 |
| --- | --- | --- |
| `node.exe`（v20.18.0） | **66.6 MB** | 本机实测；可 UPX/压缩进安装包 |
| npm（含依赖） | ~10 MB | 只有桌面端需要 |
| `libnode.so`（Android arm64） | 约 25–35 MB / ABI | 未实测，接入时确认；建议只发 arm64-v8a |
| 裸 Node 工作集 | **27.6 MB** | 本机实测 `setInterval` 空跑 |
| 插件宿主（含 SDK+示例） | 估算 45–70 MB | 未精测 |
| 启动到首帧 | **335 ms 冷 / 100 ms 热** | 本机实测，5 次采样 |

对比现在的 EVC：几乎零额外体积，但开发体验和生态差一个数量级。
Windows 多 66 MB 对桌面安装包可以接受；Android 多 30 MB 需要产品决策
（如果只发 arm64，增量约 30 MB；可以做成“插件运行时”按需下载的扩展包）。

---

## 9. 迁移路线

### P0（本次已完成）：可行性 spike

- [x] 协议 + Node host + JS SDK
- [x] JSON 树 → Flutter Widget 映射（39 个原语、事件、未知组件降级）
- [x] `useState`/`useEffect`、`host.http`/`storage`/`toast`
- [x] 真实进程集成测试（挂载、点击、HTTP + Token 注入、存储）
- [x] 普通 npm 包形态的示例插件
- [x] MD3 组件集 + 展示页（截图见 §5.5，页面源码 [showcase.js](../plugin/js-example/showcase.js)）
- [x] 「个人信息」插件迁移到新 ABI（[plugin/js-profile](../plugin/js-profile/)，直接对齐 `user_profile_api.dart` 的签名接口）

### P1（已落地）：Windows 接入正式插件系统

- [x] [PluginManifest](../lib/core/plugins/plugin_models.dart)：只认 `runtime: node`，
      支持 `entry` / `export` / 页面级 `entry`，旧 EVC 包直接拒绝；
- [x] [PluginManager](../lib/core/plugins/plugin_manager.dart)：安装时校验所有入口文件，
      按 `zytb.bundle` 区分 esbuild / npm 两种依赖模式，桌面端才允许 `npm i`；
- [x] 路由 [NodePluginRuntimePage](../lib/core/plugins/node/node_plugin_runtime_page.dart)：
      查插件 → 校验会话 → 组装 host 信息 → `JsPluginPage`；
- [x] 运行时引导 [js_plugin_runtime.dart](../lib/core/plugins/node/js_plugin_runtime.dart)：
      asset 解压到应用数据目录、`node.exe` 多级定位、npm CLI 探测；
- [x] Windows 随包：CMake 复制 `windows/runner/runtime/node`，脚本
      [prepare_windows_node_runtime.ps1](../tool/prepare_windows_node_runtime.ps1)；
- [x] 打包：`dart run tool/plugin_pack.dart <dir>` 生成 `.zytbplugin`，
      模板 [plugin/template-node](../plugin/template-node/)。

### P2（代码已落地，缺 libnode 产物）：Android

- [x] [JsHostChannel](../lib/core/plugins/node/js_host_channel.dart) 抽象：
      桌面 stdio / Android loopback TCP，协议不变；
- [x] 单实例守护进程：`open` / `close` 切换插件页，Node 只启动一次；
- [x] Kotlin [NodeRuntimeBridge](../android/app/src/main/kotlin/org/zykj/zhongyu_toolbox/NodeRuntimeBridge.kt)
      + JNI 垫片 + Gradle 条件打包 jniLibs；
- [x] 产物安装脚本 [install_android_node_runtime.ps1](../tool/install_android_node_runtime.ps1)；
- [ ] **需要在构建机放入 nodejs-mobile 的 `libnode.so` 才能真机验证**
      （仓库不含二进制，见 [android/node-runtime/README.md](../android/node-runtime/README.md)）。

### P3（生态，未开始）

1. `zytb-plugin` 发到内部 registry（或直接随宿主提供，插件声明 peerDependency）；
2. `zytb dev`（宿主连本地 Node，热重载）与插件调试面板；
3. zpi 上架页支持 `runtime` + `sha512`；
4. 官方索引源整体替换旧 EVC 包。

### 兼容策略

已拍板：**EVC 直接不兼容**，不做双运行时过渡。

- manifest 的 `actions`/`pages`/`posId` 表不变，索引源与插件管理页复用；
- 新版本只接受 `runtime: node`，旧的 `.zytbplugin`（EVC）会被拒绝安装；
- 现有插件按新 ABI 重写。仓库内的两个样例已迁移：
  - 「获取用户名」→ [plugin/js-example/index.js](../plugin/js-example/index.js)
  - 「个人信息」→ [plugin/js-profile/index.js](../plugin/js-profile/index.js)
- 官方索引源需要同步替换旧 EVC 包，否则用户会看到“版本存在但装不上”。

---

## 10. 风险与未决问题

| 风险 | 影响 | 应对 |
| --- | --- | --- |
| nodejs-mobile 维护/Node 版本落后 | 安卓端能力受限 | 锁版本；SDK 以 Node 18 为基线；ABI 与引擎解耦，必要时换 QuickJS |
| 包体积 +66 MB（Win）/+30 MB（Android） | 安装包变大 | 压缩、按需下载运行时、arm64 only |
| 安全边界变宽 | 恶意插件可读文件/发网络 | 权限清单、Node permission model、安装确认、签名 |
| 供应链（npm 依赖） | 依赖投毒 | lockfile + integrity、禁 install scripts、白名单 registry |
| 大树序列化开销 | 列表页卡顿 | key + 后续 patch；复合组件减少节点数 |
| iOS | 无法用 Node | 保留 EVC 或禁用插件；后续可评估 QuickJS |
| 调试体验 | 目前只有日志 | P3 接 `--inspect` / DevTools 协议 |
| 开发者习惯 | Dart 插件作者要转 JS | 提供模板 + 迁移示例；JS/TS 门槛更低 |

已拍板：

1. **Windows + Android 都上**（iOS 暂不提供，保留后续评估 QuickJS 的空间）；
2. **默认 esbuild 单文件**，安装期不跑 npm；只有声明 `dependencies` 且确实需要
   原生资源/动态 require 的插件才在桌面端 `npm i`，安卓端必须预装；
3. **EVC 直接不兼容**，旧插件按新 ABI 重写；个人信息插件已完成迁移。

仍然开放的问题：

- 安卓 `libnode` 的 Node 版本要与桌面基线对齐到多少（建议 Node 18，需实测）；
- iOS 是否永远不做插件，还是以后用 QuickJS 走同一份 ABI；
- 插件商店的签名与审核流程怎么落到 zpi。

---

## 11. 怎么跑 / 怎么打包

```powershell
# 1) manifest / 包校验（纯 Dart）
flutter test test/plugin_manifest_node_test.dart

# 2) 桥的单元/组件测试（不需要网络）
flutter test test/js_widget_builder_test.dart

# 3) 真实 Node 进程 + 本地 HTTP 的集成测试
flutter test test/js_plugin_session_test.dart

# 4) 把插件打成 .zytbplugin
dart run tool/plugin_pack.dart plugin/js-example
# 产物：plugin/js-example/dist/com.example.node.demo.zytbplugin

# 5) Windows 发行包内置 Node（打包前跑一次）
.\tool\prepare_windows_node_runtime.ps1

# 6) Android 放入 nodejs-mobile 的 libnode.so
.\tool\install_android_node_runtime.ps1 -Source <nodejs-mobile>/android -Abis arm64-v8a
```

集成测试覆盖：

- `NodePluginSession.start()` 起进程、握手、拿首帧；
- 点击「加一」→ `setState` → 新树 → 宿主收到 `点击次数：1`；
- 点「调用宿主 HTTP」→ 宿主 `HttpClient` 请求本地测试服务器，
  校验路径拼接与 `Authorization: Bearer …` 注入 → 回渲染 `HTTP 200 → 张三`；
- `useEffect` 写 `storage.json`，测试断言文件内容。

直接跑示例插件（不经过 App）：

```powershell
'{"t":"init","payload":{"page":{"id":"home","context":{"posId":"Homepage:Menu"}},"host":{"displayName":"测试"},"env":{}}}' |
  node assets/jsplugin_runtime/host.js --root plugin/js-example --entry index.js --export Home --plugin demo
```

> 注意：在 `testWidgets` 存在的测试文件里，flutter_test 会把 `HttpClient` 换成“永远 400”的假实现，
> 所以真实网络用例必须放在没有 `testWidgets` 的文件里（这就是测试拆成两个文件的原因）。

---

## 12. 代码清单

| 层 | 文件 |
| --- | --- |
| 数据模型 | [plugin_models.dart](../lib/core/plugins/plugin_models.dart) |
| 安装/卸载 | [plugin_manager.dart](../lib/core/plugins/plugin_manager.dart) |
| 路由入口 | [node_plugin_runtime_page.dart](../lib/core/plugins/node/node_plugin_runtime_page.dart) |
| 会话/协议 | [node_plugin_session.dart](../lib/core/plugins/node/node_plugin_session.dart)、[js_host_channel.dart](../lib/core/plugins/node/js_host_channel.dart) |
| 运行时引导 | [js_plugin_runtime.dart](../lib/core/plugins/node/js_plugin_runtime.dart) |
| UI 物化 | [js_widget_builder.dart](../lib/core/plugins/node/js_widget_builder.dart)、[js_node_spec.dart](../lib/core/plugins/node/js_node_spec.dart) |
| 页面容器 | [js_plugin_page.dart](../lib/core/plugins/node/js_plugin_page.dart) |
| 个人信息宿主能力 | [plugin_profile_service.dart](../lib/core/plugins/node/plugin_profile_service.dart) |
| Node 运行时/SDK | [host.js](../assets/jsplugin_runtime/host.js)、[sdk/index.js](../assets/jsplugin_runtime/sdk/index.js) |
| 示例插件 | [js-example](../plugin/js-example/)、[js-profile](../plugin/js-profile/)、[template-node](../plugin/template-node/) |
| 构建脚本 | [plugin_pack.dart](../tool/plugin_pack.dart)、[prepare_windows_node_runtime.ps1](../tool/prepare_windows_node_runtime.ps1)、[install_android_node_runtime.ps1](../tool/install_android_node_runtime.ps1) |
| 测试 | [plugin_manifest_node_test.dart](../test/plugin_manifest_node_test.dart)、[js_plugin_session_test.dart](../test/js_plugin_session_test.dart)、[js_widget_builder_test.dart](../test/js_widget_builder_test.dart) |
| 报告图 | [js_plugin_runtime_report.png](report/js_plugin_runtime_report.png) |

---

## 附录 A：协议速查

宿主 → 插件：

| `t` | payload | 说明 |
| --- | --- | --- |
| `init` | `{apiVersion, page:{id,context}, host:{...}, env}` | 桌面：页面启动 |
| `open` | `{root, entry, export, pluginId, page, host, env}` | Android：在常驻实例里打开插件页 |
| `close` | — | Android：关闭当前页，保留 Node 实例 |
| `event` | `{handler, args}` | UI 事件 |
| `rpcResult` | `{ok, value|error}`（`id` 在顶层） | 宿主调用结果 |
| `dispose` | — | 桌面：页面关闭，进程退出 |

插件 → 宿主：

| `t` | 字段 | 说明 |
| --- | --- | --- |
| `ready` | `payload:{apiVersion, sdkVersion, node, platform, plugin}` | 运行时就绪 |
| `render` | `payload:{tree, seq}` | 新的一帧（整棵树） |
| `rpc` | `id` + `payload:{method,args}` | 调用宿主能力 |
| `log` | `payload:{level, message}` | 插件日志 |
| `error` | `payload:{message, stack}` | 未捕获异常 |

宿主 RPC 方法：

| method | 说明 |
| --- | --- |
| `http` | 代理请求，同源注入 Bearer |
| `storage.get/set/remove` | 插件私有 JSON 存储 |
| `toast` | 宿主 SnackBar |
| `openPage` | 打开本插件另一个 page |
| `account.current` | 账号资料（无 token） |
| `profile.get` | 个人信息（宿主签名 + 缓存） |
| `profile.update` | 改姓名/头像 |
| `profile.uploadAvatar` | 选图 + OSS 上传，返回 URL |

## 附录 B：同一功能的两种写法

EVC（[plugin/example/lib/main.dart](../plugin/example/lib/main.dart)，86 行，仍然没有状态）：

```dart
Widget buildUsernamePage(
  Map<String, dynamic> pageContext,
  Map<String, dynamic> host,
  Map<String, dynamic> Function() getLatestHost,
  void Function(String, Map<String, dynamic>) openPage,
) {
  final latest = getLatestHost();
  final state = (latest['getHttpResult'] as Map<String, dynamic> Function(String))('get-username');
  // …根据 pending/error/response 拼 Widget
  return Scaffold(
    appBar: AppBar(title: const Text('获取用户名')),
    body: Center(child: Column(children: [
      Text(username ?? '接口未返回 userName'),
      ElevatedButton(onPressed: () => _loadUsername(getLatestHost), child: const Text('获取用户名')),
    ])),
  );
}
```

Node（[plugin/js-example/index.js](../plugin/js-example/index.js)，节选）：

```js
const { mount, ui, useState, host } = require('zytb-plugin');

function Home(ctx) {
  const [name, setName] = useState('');
  const [status, setStatus] = useState('未请求');

  async function load() {
    setStatus('请求中…');
    const res = await host.http({ method: 'GET', path: '/api/services/app/User/GetInfoAsync' });
    setStatus(`HTTP ${res.status} → ${res.json.result.userName}`);
  }

  return ui.Scaffold({ title: '获取用户名' },
    ui.Column({ padding: 16, gap: 12 },
      ui.Text({ text: `你好，${ctx.host.displayName}` }),
      ui.Text({ text: status }),
      ui.FilledButton({ label: '获取用户名', onPress: load }),
    ),
  );
}
mount(Home);
```

差别不只是行数：**后者有真正的状态、真正的 `await`、真正的错误栈，而且发布物是一个普通 npm 包。**
