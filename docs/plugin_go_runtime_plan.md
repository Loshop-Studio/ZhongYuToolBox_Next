# Go 可执行插件方案（修订版）

> **修订说明**：上一版把"用 Go"理解成"Go 写运行时 + goja 跑 JS"，方向错了。
> 本文按你的口径重写：**插件就是一个普通的 Go 编译产物（可执行文件），
> 宿主 spawn 它，通过 stdio 收发 NDJSON。**
>
> 之前的 Go+goja 实验作废，但 Flutter 侧的 JSON 节点树、协议、UI 物化层可以原样复用。

---

## 0. 一句话结论

- **Windows 上这个模型完全成立**：插件 = `plugin.exe`，`Process.start` + stdio，
  不需要 Node、不需要 goja、不需要任何运行时二进制，插件 exe 约 1.6–4 MB，启动 ~30 ms。
- **Android 上不能直接这么做**：Android 10+ 禁止 exec 应用数据目录里的文件，
  运行时装进来的可执行文件起不来。这是系统限制，不是实现问题。
- Android 有三条出路（见 §3），推荐 **c-shared `.so` + 固定 C runner**，
  插件源码仍是同一份 Go，只是换一种编译产物；若审核/技术不可行，退回 WASM。

---

## 1. 目标模型

```
插件包（.zytbplugin，zip）
  manifest.json
  bin/windows-amd64/plugin.exe
  bin/android-arm64/libplugin.so     ← 方案 B 才有
  bin/android-armv7/libplugin.so
  bin/android-x86_64/libplugin.so

宿主启动：
  Windows: Process.start(plugin.exe, ["--page","home","--root",...,"--data",...])
  Android: Process.start(runner, ["--plugin", libplugin.so, ...])   ← 方案 B
两者：stdin/stdout 都是 NDJSON，协议完全一致
```

插件作者视角：

```go
func main() {
    zytb.Run("home", func(ctx *zytb.Context) zytb.Node {
        count := ctx.Int("count", 0)
        return ui.Scaffold(ui.Props{"appBar": ui.AppBar(ui.Props{"title": "示例"})},
            ui.Column(ui.Props{"padding": 16, "gap": 12},
                ui.Text(ui.Props{"text": fmt.Sprintf("点击 %d 次", count)}),
                ui.Button(ui.Props{
                    "label":  "加一",
                    "onPress": ctx.Handler(func() { ctx.Set("count", count+1) }),
                }),
            ),
        )
    })
}
```

- 没有 JS、没有 npm、没有 esbuild；
- Go 的 goroutine/标准库/任意纯 Go 库都能用；
- UI 仍然是一棵 JSON 节点树，宿主物化成 Flutter Widget；
- 事件、状态、重渲染由 Go SDK 负责。

---

## 2. 协议（与现在一致，只换生产者）

宿主 → 插件：

| `t` | payload | 说明 |
| --- | --- | --- |
| `init` | `{apiVersion, page:{id,context}, host:{...}, env}` | 页面启动 |
| `event` | `{handler, args}` | UI 事件 |
| `rpcResult` | `{ok, value|error}`，`id` 在顶层 | 宿主调用结果 |
| `dispose` | — | 页面关闭 |

插件 → 宿主：

| `t` | payload | 说明 |
| --- | --- | --- |
| `ready` | `{apiVersion, sdkVersion, go, plugin}` | 进程就绪 |
| `render` | `{tree, seq}` | 整棵 UI 树 |
| `rpc` | `id` + `{method,args}` | 调宿主能力（HTTP/存储/个人信息） |
| `log` | `{level,message}` | 日志 |
| `error` | `{message,stack}` | 未捕获异常 |

启动参数：

```
--page <pageId> --plugin <pluginId> --root <pluginDir> --data <pluginDataDir>
```

- 一页一进程，页面关闭即退出；
- 崩溃隔离天然成立；
- Flutter 侧的 `buildJsNode()`、节点协议、39 个原语**全部不用改**。

---

## 3. Android 的硬约束与三条出路

### 3.1 为什么不能直接 exec

- Android 10（API 29）起启用 W^X：应用数据目录（`/data/user/0/<pkg>/files/...`）
  里的文件**不允许 `execve`**，SELinux 会拒绝（`execute_no_trans`）。
- 只有 APK 内的 `nativeLibraryDir`（`/data/app/.../lib/<abi>/`）可执行。
- 运行时装进来的插件在 app data 里，所以"插件 = exe"在 Android 上不成立。

> **用户目录（/sdcard、/storage/emulated/0、Android/data）也不行，而且更严格：**
> 共享存储对 App 来说通常挂载为 `noexec`，且 SELinux 标签是
> `media_rw_data_file`/`fuse`，App 域没有 `execute` 权限；Android 10+ 的 W^X
> 只把 **APK 的 nativeLibraryDir** 当作可执行来源，target 28 的豁免也只覆盖
> 自己的私有目录，不覆盖共享存储。Termux 同样不能在 `/sdcard` 上跑二进制，
> 必须放进 `$PREFIX`。所以"换个用户可写目录"救不了 exe 方案。

> 这一点必须提前说清楚：**Windows 的 exe 方案不能平移到 Android**，
> 除非走下面三条之一。

### 3.2 Termux 是怎么做到的（关键先例）

Termux 能在 `$PREFIX`（应用私有目录）里跑 `bash`、`gcc`、`python`，靠的不是技术绕过，而是三点：

1. **`targetSdkVersion = 28`**。Android 10 的 W^X 只对 **targetSdk ≥ 29** 的应用生效；
   target 28 的应用保留旧兼容行为，仍可 `execve` 自己的数据目录。
2. **不走 Google Play**。Play 要求新 target，所以 Termux 的 Play 版本早已停更，
   官方渠道是 F-Droid / GitHub。这不是"技术可行但商店不让"，而是"商店不让，所以换个渠道"。
3. **`termux-exec`（LD_PRELOAD）** 只是把 `/bin/sh`、shebang 之类的路径重写到
   `$PREFIX`，顺便包一层 `execve`；它**不负责绕过 W^X**，没有 target 28 它也没用。

所以结论是：**Termux 的"插件即可执行文件"模式成立的前提是 target 28 + 侧载分发。**
这不能直接搬到主 App：主 App 要现代 target（Flutter/通知/存储/商店要求），
把 target 降到 28 会连带牺牲一堆系统行为。

可借鉴的变体是 **独立 helper APK**：

```
主 App（target 35）──AIDL/本地 socket──► Helper APK（target 28）
                                            └─ files/plugins/x/plugin  ← 可 exec
```

- Helper 只做一件事：收插件包、解压到自己的 data 目录、spawn、转发 stdio；
- 插件仍然是"普通 Go 可执行文件"，作者不需要 NDK；
- 代价：双 APK、helper 也要侧载、跨 App 传文件（Binder 1MB 限制，建议本地 socket）、
  以及未来 Android 收紧 target 28 豁免的风险；
- 这正是 Auto.js 扩展（独立 APK + Service + JSON）的形态。

### 3.3 四条出路

#### 方案 B：c-shared `.so` + 固定 runner

```
jniLibs/<abi>/libzytbrunner.so   ← 固定 C runner（~30 KB，随 APK）
app data/plugins/x/bin/android-arm64/libplugin.so
        ↓
宿主 spawn libzytbrunner.so --plugin <libplugin.so>
        ↓
runner: dlopen(libplugin.so) → dlsym("zytb_start") → 调用
        ↓
插件 Go runtime 跑起来，stdin/stdout 直接就是 runner 的 stdio
```

- 插件源码不变，构建改为 `-buildmode=c-shared` + `//export zytb_start`；
- 每个 ABI 一份 `.so`（约 2–4 MB），包内放齐；
- runner 用 C（NDK clang 编译），不引入第二个 Go runtime；
  不能用 Go 写 runner（同进程两个 Go runtime 会冲突）；
- 需要 NDK 交叉编译，插件作者的构建环境比 Windows 重；
- **风险**：`dlopen` 任意 app-data `.so` 在部分系统/商店政策下可能受限，
  需要在目标机型上验证；这也是 Google Play 对"下载可执行代码"的敏感点。

#### 方案 C：WASM（最安全，但不是"可执行文件"）

- `GOOS=wasip1 GOARCH=wasm` → 一份 `.wasm` 跨 ABI；
- 宿主用 wazero（纯 Go）加载，WASM 内存隔离；
- 没有 exec 限制，审核风险最低；
- 代价：插件 2–3 MB（TinyGo 可到 300 KB）、不能用 `net/http` 等系统依赖、
  调试最差；
- 与你"普通可执行文件"的口径不一致，但它是 Android 上最稳的原生执行替代。

#### 方案 D：独立 helper APK（target 28，Termux 同款）

```
主 App（target 35）
  └─ AIDL / 本地 socket ──► Helper APK（target 28）
                               └─ files/plugins/x/plugin  ← 可 exec
```

- Helper 只做三件事：接收插件包、解压到自己的 data 目录、spawn 并转发 stdio；
- **插件仍是普通 Go exe**，作者不需要 NDK，和 Windows 完全一致；
- 代价：双 APK、要侧载（Play 不接受 target 28）、跨 App 传包要走 socket/FileProvider、
  以及未来 Android 收紧 target 28 豁免的风险；
- 如果你们本来就是官网 / GitHub / Gitea 侧载分发，这条路的工程复杂度其实最低，
  形态上和 Auto.js 的"扩展 APK"一致。

#### 方案 A：Android 暂不支持原生插件

- Windows 全量支持 Go exe；
- Android 的内置功能用 Dart 实现，或插件只保留 JS/WASM 兼容层；
- 最简单，但两端插件能力不一致。

### 3.4 建议

| 你的优先级 | 选 |
| --- | --- |
| 最贴近"插件=普通 exe"，可接受双 APK/侧载 | **D（helper APK）** |
| 单 APK、现代 target、可接受 NDK 构建 | B |
| 安全/审核优先，能接受不是 exe | C（WASM） |
| 先把 Windows 跑通 | A，Android 后置 |

**默认建议**：Windows 先按 exe 落地；Android 如果坚持"插件就是普通可执行文件"，
优先评估 **D**（它和 Termux 的前提完全一致）；如果必须单 APK，再走 **B**。

---

### 3.5 Helper APK 详细设计（方案 D）

**结论：可以，而且是 Android 上唯一能让"插件就是普通 exe"成立的形态。**

```
┌──────────────── 主 App（target 35，签名 A）────────────────┐
│  Dart: PluginSession                                       │
│    └─ MethodChannel ── Kotlin PluginHostClient             │
│          ├─ bindService(helper, signature permission)      │
│          ├─ 传插件 zip 的 ParcelFileDescriptor              │
│          └─ 收发 NDJSON 行（Binder / 本地 socket）          │
└───────────────────────────┬────────────────────────────────┘
                            │ AIDL（signature 级权限）
┌───────────────────────────▼────────────────────────────────┐
│ Helper APK（targetSdk 28，签名 A）                          │
│  Service: 校验调用方签名 → 解压 zip 到 files/plugins/<id>/  │
│           → chmod +x bin/android-<abi>/plugin              │
│           → ProcessBuilder 启动，读写 stdin/stdout          │
│           → 把 NDJSON 行转发给主 App                        │
└────────────────────────────────────────────────────────────┘
```

关键实现点：

| 点 | 做法 |
| --- | --- |
| 可执行 | Helper `targetSdkVersion 28`；插件解压到**它自己的** `files/`，`File.setExecutable(true)` 后 `ProcessBuilder` 启动（zip 不保留权限位，必须显式 chmod） |
| 传包 | 主 App 用 `ParcelFileDescriptor` 把 zip 的只读 fd 传给 Helper（避开 Binder 1 MB 限制），Helper 自己复制/解压 |
| 鉴权 | Helper 定义 `protectionLevel="signature"` 的权限，Service 声明该权限；两个 APK 用同一签名，别的 App 绑不上 |
| 通信 | 首选 Binder 回调逐行转发（一次 render 通常 10–100 KB，远低于 1 MB）；数据量大时可换 loopback socket |
| ABI | Helper 读 `Build.SUPPORTED_ABIS[0]`，在插件包 `bin/android-<abi>/` 里挑；包内可带多 ABI |
| 安装 | 主 App 资产里带 `pluginhost.apk`，用 `PackageInstaller` 弹窗安装/升级（需要 `REQUEST_INSTALL_PACKAGES`；Android 14 还要"安装未知应用"授权） |
| 生命周期 | 页面打开期间 bound service；插件可能长时间运行就 `startForegroundService` 挂通知，避免被回收 |
| 版本 | 主 App 用 `PackageManager` 校验 Helper 的 versionCode，不匹配就提示升级 |

安全边界：

- Helper 只信任**同签名**的主 App；插件二进制本身不做签名（信任由主 App 的安装确认承担）；
- 所有插件跑在 Helper 的 UID 下，**插件之间没有隔离**；Helper 应只申请网络等最小权限；
- 插件能读 Helper 的所有数据（包括其他插件的 `.zytb-data`），如果不可接受，
  需要给每个插件单独 UID（做不到）或改用 WASM。

风险：

- `targetSdk 28` 是历史兼容豁免，未来 Android 可能收紧；Termux 目前仍靠它活着，
  但要接受"某天可能失效"；
- Play 不接受 target 28，主 App 若上 Play 也不能引导安装外部 APK——**仅适合侧载分发**；
- 双 APK 的安装/升级/卸载顺序要处理（主 App 卸载时提示是否保留 Helper）；
- Android 15 的 16 KB page size 对 Go 静态 exe 也要验证（`readelf -l` 对齐）；
- 每次插件更新都要经 Helper 重写文件，页面打开时替换二进制需先关会话。

> **实现状态**：Kotlin 版已落在 [pluginhost/](../pluginhost/)。
> `targetSdk 28`、signature 级 Binder 权限 + `checkSignatures` 二次校验、
> AIDL `openSession`、zip 安全解压、按 ABI 启动、loopback TCP + 一次性 token、
> 字节原样转发、1×1 透明悬浮窗 + 前台服务、设置页。
> 签名由 GitHub Actions 读取 `ANDROID_KEYSTORE_BASE64` 等四个 Repository secrets，
> workflow 见 [.github/workflows/pluginhost-release.yml](../.github/workflows/pluginhost-release.yml)。

> **为什么不用 `sharedUserId` 把主 App 和 Helper 合成一个 UID？**
> 语法上可行（同签名 + 同字符串），但它解决不了 exec：
> W^X 的判据是**进程的 SELinux 域（由 targetSdk 决定）**，不是"目录属于谁"。
> 共享 UID 的域取共享用户里**最低的 targetSdk**（AOSP 行为，需按目标版本验证）：
> 要么主 App 一起降到 28 域（安全降级），要么 Helper 仍不能 exec。
> 而且共享 UID 会合并私有数据目录与权限、`sharedUserId` 自 API 29 起废弃、
> 后期无法更改（改一次要卸载重装）。传插件包用 `ParcelFileDescriptor`/FileProvider
> 就够了，不需要共享存储。

### 3.6 Helper 常驻：1×1 透明悬浮窗

目的是把 Helper 从 `cached` 提到 `perceptible`，降低被系统/OEM 杀掉的概率，
让"主 App 随时连上来"这件事更可靠。做法本身是成熟的：

```kotlin
// AndroidManifest.xml
// <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/>

fun showKeepAliveOverlay(context: Context) {
    if (!Settings.canDrawOverlays(context)) return
    val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    val params = WindowManager.LayoutParams(
        1, 1,
        if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
        PixelFormat.TRANSLUCENT,
    ).apply {
        gravity = Gravity.TOP or Gravity.START
        x = 0; y = 0
    }
    val view = View(context).apply { setBackgroundColor(Color.TRANSPARENT) }
    wm.addView(view, params)   // 必须主线程；权限被撤销/进程重启要重新加
}
```

权限授予走 `Settings.canDrawOverlays` + `ACTION_MANAGE_OVERLAY_PERMISSION`；
部分 OEM 还有独立的"后台弹出界面/悬浮窗"开关，需要引导用户打开。

**它保证什么、不保证什么**：

- 悬浮窗会让进程带 `hasOverlayUi`，oomAdj 提升到 perceptible 级别，配前台服务更稳；
- **不等于杀不死**：Doze、厂商省电、用户清理仍可能杀掉；要再加
  `startForegroundService` + 通知 + 电池优化白名单引导；
- Android 12+ 对后台启动前台服务有限制；正常流程是主 App 在前台时
  `bindService`/`startService`，Helper 起来后再挂悬浮窗；
- Helper 若某天 target 升到 34+，前台服务必须声明 `foregroundServiceType`
  （通常 `specialUse` + 子类型说明）；target 28 目前豁免，但这是债；
- `SYSTEM_ALERT_WINDOW` 是敏感权限，Google Play 对悬浮窗用途有政策限制；
  侧载分发问题不大，但要向用户说明用途。

**"JSON 原样转发"不要用 Binder 逐行传**：一次 render 可能超过 1 MB
（Binder 事务上限），而且逐行编解码会破坏"原样"语义。更稳的是字节管道：

```
AIDL: openSession(zipFd, args) -> (stdinFd, stdoutFd, stderrFd)

主 App ──写──► stdinFd  ──Helper 读──► 插件 stdin
主 App ◄─读── stdoutFd ◄──Helper 写── 插件 stdout
```

- 两对 `ParcelFileDescriptor.createPipe()`，Helper 只做 `copy`，不解析 JSON；
- 没有 1 MB 限制、没有编码损耗、协议升级不用改 Helper；
- Helper 只负责"收包、解压、chmod、起进程、泵字节、回收进程"。

> 如果不需要"主 App 关掉后 Helper 还活着"，其实不用悬浮窗：
> 页面打开期间 bound service 就够，helper 随页面退出。悬浮窗是为常驻场景准备的。

---

## 4. 插件包格式

```json
{
  "id": "com.example.go",
  "name": "示例插件",
  "version": "1.0.0",
  "runtime": "go",
  "pages": [
    { "id": "home", "title": "示例", "handler": "home" }
  ],
  "actions": [
    { "id": "open", "posId": "Homepage:Menu", "label": "示例", "pageId": "home" }
  ]
}
```

目录：

```
manifest.json
bin/windows-amd64/plugin.exe
bin/windows-arm64/plugin.exe        (可选)
bin/android-arm64/libplugin.so      (方案 B)
bin/android-armv7/libplugin.so
bin/android-x86_64/libplugin.so
```

宿主按 `Platform.operatingSystem` + `Abi.current()` 选文件；
缺当前平台产物时给出明确错误，而不是"插件损坏"。

### 4.1 每个插件都是独立二进制（这是模型的必然）

Go 是静态编译：SDK、标准库、第三方库全部链进插件自己的可执行文件，
不存在"所有插件共享一个 Go 运行时"的做法（除了 §3.3 的 WASM/解释器路线）。
所以：

| 事实 | 含义 |
| --- | --- |
| 一个插件 = 一个可执行文件（多平台各一份） | 插件包必须自己带二进制 |
| SDK 是编译期依赖（go.mod），不是运行期依赖 | SDK 升级要重新编译每个插件 |
| 各插件可以锁不同 Go/SDK 版本 | manifest 要记录 SDK/协议版本，宿主做兼容校验 |
| 每个二进制自带 Go runtime + stdlib | 体积下限约 1.3 MB，带 UI/HTTP/JSON 约 2.5–4 MB |
| 多 ABI 就是多份二进制 | 只发当前平台可以显著减小下载量 |

体积参考（实测 hello 1.61 MB；UI 插件预估 2.5–4 MB，压缩后约 1.5–2.5 MB/平台）：

| 分发方式 | 单插件下载 | 10 个插件 |
| --- | --- | --- |
| 只发 windows-amd64 | ~1.5–2.5 MB | ~15–25 MB |
| Android helper（只发 arm64） | ~1.5–2.5 MB | ~15–25 MB |
| 全平台（win + 3 个 Android ABI） | ~6–9 MB | ~60–90 MB |
| 全平台 + 不压缩 | ~12–20 MB | 100 MB+ |

如果这个重复成本不可接受，只有换模型：**共享运行时 + 插件作为数据**
（WASM、JS、或 Go 解释器 yaegi），插件不再各自携带 Go runtime；
代价是插件不再是"普通可执行文件"。

---

## 5. Go SDK

### 5.1 形态

```
sdk/go/zytb/
  run.go        Run(page, component)
  context.go    Context：状态、事件 handler、RPC 客户端
  node.go       Node / Props 序列化
  host.go       HTTP / Storage / Profile / Toast / OpenPage
  ui/           常用组件构造函数（与宿主 39 个原语一一对应）
```

### 5.2 状态与重渲染

- `ctx.Set(key, v)` / `ctx.Int(key, default)`；
- render 函数每次从 ctx 读状态、返回新树；
- 事件 handler 执行后 SDK 自动重渲染并写 `render`；
- 状态在进程内，页面关闭即销毁。

### 5.3 宿主 RPC

- 插件调用 `ctx.HTTP(...)` 时，SDK 写 `{t:"rpc", id}`，阻塞等待 `rpcResult`；
- 一个 reader goroutine 专门读 stdin：分发 event 和 rpcResult；
- HTTP 超时、错误都以 Go error 返回；
- token/签名留在宿主，插件不接触凭据。

### 5.4 异常

- `recover()` 捕获 panic → 发 `error` 消息，保持进程存活；
- 未捕获的致命错误 → 进程退出，宿主显示错误页；
- 日志走 `log` 消息，宿主 `debugPrint`。

---

## 6. 宿主（Dart）改动

| 模块 | 改动 |
| --- | --- |
| `PluginManifest` | `runtime: go`；`pages[].handler`；去掉 JS entry/export |
| 安装 | 校验当前平台二进制存在；不再需要 npm/esbuild |
| `PluginSession` | 启动插件 exe / runner；不再需要 SDK 解压、`--sdk` |
| UI 物化 | 不变（`js_widget_builder.dart` 39 个原语） |
| 事件/RPC | 不变 |
| 运行时目录 | 只剩插件自己的 `.zytb-data` |
| 删除 | Node/goja 运行时、JS SDK、`host.js`、npm 安装逻辑 |

> 这次改动反而让 Dart 侧变简单：没有运行时资产、没有多 ABI 运行时、
> 没有 nodejs-mobile，宿主只负责"找二进制、起进程、物化 UI、代理宿主能力"。

---

## 7. 构建与打包

### Windows

```powershell
go build -trimpath -ldflags "-s -w" -o bin/windows-amd64/plugin.exe .
```

- 实测 hello：**1.61 MB**，启动 **25–31 ms**（冷启动 233 ms）；
- 带 UI/JSON 的插件预计 2.5–4 MB。

### Android（方案 B）

```powershell
$env:CGO_ENABLED=1
$env:GOOS='android'; $env:GOARCH='arm64'
$env:CC="$NDK\toolchains\llvm\prebuilt\windows-x86_64\bin\aarch64-linux-android26-clang.cmd"
go build -buildmode=c-shared -trimpath -ldflags "-s -w" -o bin/android-arm64/libplugin.so .
```

- 每个 ABI 一份，约 2–4 MB；
- runner 每个 ABI 一份，用 NDK clang 编 C，约 30 KB；
- 包的总体积 = 插件数 × ABI 数 × 3 MB，需要接受。

### 打包

`tool/plugin_pack.dart` 改为：读 manifest + 收 `bin/`，不再生成 JS 入口校验；
`tool/build_go_plugin.ps1` 负责多目标编译。

---

## 8. 安全与风险

| 风险 | 说明 | 应对 |
| --- | --- | --- |
| 原生代码无沙箱 | 装插件=装程序，可读写文件、发网络 | 安装确认、签名、来源审核、权限清单 |
| Android W^X | exe 不能从 app data 启动 | 方案 B/C |
| dlopen 政策 | 下载 `.so` 可能被商店限制 | 真机验证；必要时转 WASM |
| 包体 | 每插件每 ABI 2–4 MB | ABI split、按需下载 |
| 无热更 | 二进制替换需重启页面 | 版本化安装、页面关闭后替换 |
| 崩溃 | 进程级隔离 | 宿主捕获退出码并展示错误 |
| 调试 | Delve 附加 / 日志 | 预留 `--debug` 端口 |
| 签名 | Windows 未签名 exe 被杀软误报 | 代码签名；或由宿主进程启动规避 SmartScreen |

---

## 9. 迁移路线

### P0：Windows 垂直切片
1. Go SDK（run/context/node/ui/host）+ 示例插件；
2. 宿主 `PluginSession` 改为 spawn 插件 exe；
3. 安装流程校验 `bin/windows-amd64/plugin.exe`；
4. 测试：挂载、事件、HTTP RPC、存储。

### P1：个人信息插件移植到 Go
- 复用 `PluginProfileService` 的 RPC；
- 布局与旧版一致（上一轮已校准）。

### P2：打包/索引
- `build_go_plugin.ps1`、`plugin_pack` 支持 `bin/`；
- 索引源字段加 `runtime: go` 与平台矩阵。

### P3：Android 方案 B
- C runner + NDK 编译；
- 真机验证 dlopen/exec 限制；
- ABI split、包体测试。

### P4：清理
- 删除 Node/goja/JS 插件代码与依赖；
- 文档与报告重制。

---

## 10. 需要拍板

1. **Android 路线**：B（c-shared + runner，推荐）/ C（WASM）/ A（先只做 Windows）？
2. 插件是否允许直接 `net/http`，还是必须走宿主 RPC（token 更安全）？
3. Windows 要不要同时出 arm64？
4. 插件二进制是否做签名（Windows Authenticode / 自定义校验）？
5. ABI split 还是 universal APK？

---

## 附：和上一版方案的关系

- 继续用：JSON 节点树协议、Flutter 物化层、`PluginProfileService`、安装/索引骨架；
- 作废：Go+goja 运行时、JS SDK、esbuild 打包、Node/安卓 nodejs-mobile；
- 新增：Go SDK、插件 exe/c-shared、多平台 `bin/` 包结构、C runner（Android）。
