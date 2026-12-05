# 插件主机（PluginHost）

一个独立的 Android APK，专门负责执行 **Go 编译出来的插件可执行文件**。
Flutter 主 App 通过 AIDL 绑定它，传入插件 zip，拿到一个 loopback 端口，
之后的 NDJSON 由主 App 直连插件进程，插件主机只做字节转发。

## 为什么 targetSdk 是 28

Android 10+ 的 W^X 只允许 `targetSdk >= 29` 的应用执行自己 data 目录里的文件。
插件主机把 target 固定在 **28**，才能 `exec` 解压到 `files/plugins/...` 的插件二进制。
代价：只能侧载分发（Google Play 不接受 target 28）。

## 目录与构建

```powershell
# 本地 debug（不签名）
cd pluginhost
$env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
.\gradlew.bat :app:assembleDebug

# release 签名（和主 App 同一 keystore）
$env:ANDROID_KEYSTORE_PATH = "D:\keys\release.jks"
$env:ANDROID_KEYSTORE_PASSWORD = "..."
$env:ANDROID_KEY_ALIAS = "..."
$env:ANDROID_KEY_PASSWORD = "..."
.\gradlew.bat :app:assembleRelease
```

产物：`pluginhost/app/build/outputs/apk/release/app-release.apk`。

CI 在 `.github/workflows/pluginhost-release.yml`，读取四个 Repository secrets：

| Secret | 用途 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | keystore 的 Base64（整份 jks） |
| `ANDROID_KEYSTORE_PASSWORD` | storePassword |
| `ANDROID_KEY_ALIAS` | keyAlias |
| `ANDROID_KEY_PASSWORD` | keyPassword |

**必须和主 App 用同一个 keystore**：插件主机的 Binder 权限是 `signature` 级，
主 App 靠同一签名才能绑定。

## 插件包约定

```
manifest.json
bin/arm64-v8a/plugin
bin/armeabi-v7a/plugin
bin/x86_64/plugin
```

- `bin/<abi>/plugin` 是 `go build` 出来的普通 ELF 可执行文件（Android 下用
  `GOOS=android GOARCH=arm64 CGO_ENABLED=0` 或 `GOOS=linux` 静态编译）；
- 主机按 `Build.SUPPORTED_ABIS` 选第一个存在的目录；
- 解压后 `File.setExecutable(true)`；zip 不保留权限位，必须显式设置。

## AIDL 协议

```aidl
String openSession(in ParcelFileDescriptor packageZip, in String[] args);
void closeSession(String sessionId);
boolean ping();
```

`openSession` 返回 JSON：

```json
{"sessionId":"...","port":34567,"token":"..."}
```

客户端随后：

1. `Socket("127.0.0.1", port)`；
2. 先写 `token\n`；
3. 之后就是**原始 NDJSON**：客户端写 = 插件 stdin，客户端读 = 插件 stdout；
4. 关闭 socket 或调用 `closeSession` 会结束插件进程。

主机自动追加 `--root <解压目录> --data <files/plugin_data/<pluginId>>` 两个参数；
主 App 只需传 `--page`、`--plugin` 等业务参数。

## 主 App 侧接入（Flutter）

主 App 的 AndroidManifest 需要：

```xml
<uses-permission android:name="cn.com.loshop.zhongyu_toolbox.pluginhost.permission.BIND_HOST" />

<queries>
    <package android:name="cn.com.loshop.zhongyu_toolbox.pluginhost" />
</queries>
```

绑定与开会话（Kotlin）：

```kotlin
val intent = Intent("cn.com.loshop.zhongyu_toolbox.pluginhost.PluginHostService")
    .setPackage("cn.com.loshop.zhongyu_toolbox.pluginhost")
bindService(intent, conn, Context.BIND_AUTO_CREATE)

// conn.onServiceConnected:
val info = JSONObject(host.openSession(zipFd, arrayOf(
    "--page", "home", "--plugin", "com.example.go"
)))
val socket = Socket("127.0.0.1", info.getInt("port"))
socket.getOutputStream().write((info.getString("token") + "\n").toByteArray())
// 之后 socket 上就是原始 NDJSON：写=插件 stdin，读=插件 stdout
```

主 App 把 `zipFd` 通过 `ParcelFileDescriptor.open(file, MODE_READ_ONLY)`
或 `contentResolver.openFileDescriptor(uri, "r")` 拿到即可。

## 真机验证

debug 包自带一个 ARM64 的 Go probe，用来验证 targetSdk 28 的 exec 豁免：

```
pluginhost/app/build/outputs/apk/debug/app-debug.apk
```

```powershell
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb install -r pluginhost\app\build\outputs\apk\debug\app-debug.apk
& $adb shell am start -n cn.com.loshop.zhongyu_toolbox.pluginhost/.MainActivity

# 悬浮窗（也可以手动去设置里开）
& $adb shell appops set cn.com.loshop.zhongyu_toolbox.pluginhost SYSTEM_ALERT_WINDOW allow

# 看服务与进程
& $adb shell ps -A | Select-String pluginhost
& $adb shell dumpsys activity services cn.com.loshop.zhongyu_toolbox.pluginhost

# 看 1×1 悬浮窗
& $adb shell dumpsys window windows | Select-String pluginhost
```

然后在 App 里点「运行 exec 自检」：它会把 asset 里的 Go probe 复制到
`files/probe-arm64-v8a`、`chmod 755`、直接 `ProcessBuilder` 执行，
成功会弹 `probe-ok`。

> 注意：debug 包与 Flutter debug 包默认都用本机 `~/.android/debug.keystore`，
> 所以两者签名一致，AIDL 的 signature 权限可以直接联调；
> release 包必须用 CI 里的正式 keystore。

## 保活

- 前台服务 + 常驻通知；
- 1×1 透明悬浮窗（`SYSTEM_ALERT_WINDOW`），把进程抬到 perceptible；
- 设置页可引导用户授予悬浮窗、忽略电池优化；
- 悬浮窗不是"杀不死"，Doze/厂商省电仍可能杀掉，需要用户白名单。

## 安全

- Service 声明 `signature` 权限，并在 `openSession` 里再次
  `checkSignatures(callerUid, myUid)` 校验；
- 解压做路径穿越校验、条目数/解压体积上限；
- 插件以插件主机的 UID 运行，能读写主机数据、访问网络；只安装可信插件。
