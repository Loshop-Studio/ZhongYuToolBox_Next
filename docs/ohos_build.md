# 编译到鸿蒙（OpenHarmony / HarmonyOS NEXT）

> 结论先说：**官方的 `flutter` 不支持 `ohos` 平台**，`flutter build hap` 只有换用社区维护的
> Flutter OH 分支才有。本工程目前没有 `ohos/` 目录，且有 2～3 个依赖在 ohos 上没有原生实现，
> 所以「直接敲一条命令就出 hap」是走不通的，需要按下面的顺序做一次平台适配。

## 0. 现状盘点

| 项 | 现状 |
| --- | --- |
| 平台目录 | `android/` `ios/` `macos/` `windows/`，**没有 `ohos/`** |
| 当前 SDK | Flutter 3.38.7 / Dart 3.10.7（`pubspec.yaml` 要求 `sdk: ^3.10.7`）|
| 代码里的平台判定 | 41 处 `dart:io`，约 20 处 `Platform.isXxx`；鸿蒙上 `Platform.operatingSystem == 'ohos'`，**所有 `isWindows/isAndroid/isIOS` 都为 false**，会掉进桌面端 `else` 分支 |
| 新 API | 50 处 `Color.withValues`（Flutter 3.27+），所以不能退到 3.22 及更早的 OH 分支 |

## 1. 选 OH SDK 版本

鸿蒙的 Flutter 适配仓库已从 `openharmony-sig` 迁移到 **CPF-Flutter** 组织：

- 新地址：<https://gitcode.com/CPF-Flutter/flutter_flutter>（AtomGit：<https://atomgit.com/CPF-Flutter/flutter_flutter>）
- 旧地址 `gitee.com/openharmony-sig/flutter_flutter` 已停止维护（最新只到 3.22.1）

现有稳定 tag（`git ls-remote --tags` 实测）：

| tag | 上游 | 配套 Dart | 建议 |
| --- | --- | --- | --- |
| `3.41.10-ohos-1.0.1` | 3.41.9 | 3.11 | 版本最贴本工程（≥3.10 约束可直接满足），但三方库 3.41 适配还在补 |
| `3.35.8-ohos-1.0.4` | 3.35.7 | 3.9 | **推荐**：三方库适配覆盖最广（3.35 列几乎全 ✓） |
| `3.27.5-ohos-*` | 3.27.4 | 3.6 | 太旧，`withValues` 之后的一批 API 可用，但工程要降级太多 |
| `3.44.9+ohos-1.0.0` / `3.47.7+ohos-*` | 3.44/3.47 | 3.12+ | 新，观望 |

选 **`3.35.8-ohos-1.0.4`** 时记得把 `pubspec.yaml` 的 `environment.sdk` 放宽成 `^3.9.0`，
再 `flutter pub get` 让 lock 掉到 3.9 能用的版本。

## 2. 装工具链（Windows）

1. **DevEco Studio**（自带 SDK / ohpm / hvigor / node / hdc）：<https://developer.huawei.com/consumer/cn/download/>
   - 模拟器仅支持 macOS(arm64) 与 Windows(x64)；真机更省事
2. **JDK 17+**（本机 `JAVA_HOME=C:\Program Files\Zulu\zulu-21` 已满足）
3. 拉 SDK 并检出 tag：

   ```powershell
   git clone https://gitcode.com/CPF-Flutter/flutter_flutter.git D:\ohos\flutter_flutter
   git -C D:\ohos\flutter_flutter checkout 3.35.8-ohos-1.0.4
   ```

4. 会话级环境变量（**不要**覆盖全局 PATH，否则 `flutter build windows` 会被抢走）：
   直接点 source `tool/ohos/ohos-env.ps1`，见该脚本头部注释。
5. `~\.npmrc`（hvigor 必需）：

   ```
   registry=https://repo.huaweicloud.com/repository/npm/
   @ohos:registry=https://repo.harmonyos.com/npm/
   ```

6. **PUB_CACHE 与工程同盘**（OH SDK 的硬限制：工程和插件工程必须在同一盘）。
   本工程在 `D:`，所以 `PUB_CACHE` 设成 `D:\Pub\Cache`，不能留在默认的 `C:\Users\...\AppData`。
7. 自检：

   ```powershell
   flutter doctor -v    # Flutter 与 HarmonyOS toolchain 两项都要 [√]
   flutter config --ohos-sdk "D:\Huawei\DevEco Studio\sdk"   # doctor 报 No Hmos SDK 时
   ```

## 3. 给现有工程补 `ohos/` 平台

```powershell
flutter create --platforms ohos --org org.zykj .
```

- 只补 `ohos/`（`AppScope/`、`entry/`、`build-profile.json5`、`hvigorfile.ts` 等），不动 `lib/`
- 包名在 `ohos/AppScope/app.json5` 的 `bundleName`，形如 `org.zykj.zhongyu_toolbox`
- 图标：`flutter_launcher_icons` 不认 ohos，要手工替换 `ohos/AppScope/resources/base/media/app_icon.png`

`.gitignore` 建议追加（`ohos/` 里大量构建产物）：

```gitignore
**/ohos/build/
**/ohos/oh_modules/
**/ohos/.hvigor/
**/ohos/.cxx/
**/ohos/local.properties
**/ohos/oh-package-lock.json5
**/ohos/entry/build/
```

## 4. 改依赖（真正的工作量在这里）

按“适配列表”核对（<https://gitcode.com/CPF-Flutter/docs/blob/main/ThirdpartyLibrarites.md>，
列含义：3.35 / 3.27 / 3.22 / 3.7）：

### 4.1 能直接用（换成 CPF-Flutter 的 git 依赖即可）

| 依赖 | ohos 仓库 | 3.35 | 备注 |
| --- | --- | --- | --- |
| `flutter_inappwebview` | `CPF-Flutter/flutter_inappwebview` | ✓ | 本工程 16 个文件在用，HTML 渲染全靠它 |
| `pdfx` | `CPF-Flutter/flutter_pdfx` | ✓ | 基线 2.3.0，本工程 2.11.0 要降 |
| `file_picker` | `CPF-Flutter/fluttertpc_file_picker` | ✓ | |
| `record` | `CPF-Flutter/fluttertpc_record` | ✓ | 基线 5.0.5，本工程 6.2.1 要降 |
| `sqlite3_flutter_libs` | `CPF-Flutter/fluttertpc_sqlite3_flutter_libs` | ✓ | |
| `dynamic_color` | `CPF-Flutter/fluttertpc_dynamic_color` | ✓ | 目前只在 Android 生效，ohos 上退化为静态色 |
| `path_provider` / `url_launcher` / `image_picker` | `CPF-Flutter/flutter_packages` | ✓ | 官方插件，走 flutter_packages |
| `media_kit`（仅音频 API） | `CPF-Flutter/fluttertpc_flutter_media_kit` | ✓ | 注意是 **media_kit 本体**，不含 `media_kit_libs_*` |

### 4.2 必须换实现

| 依赖 | 问题 | 处理 |
| --- | --- | --- |
| `objectbox` + `objectbox_flutter_libs` | 适配列表里**完全没有**，ObjectBox 无 OHOS 原生库 | 只被 `features/note_editor/mdb/`（`note_mdb_model.dart` / `note_mdb.g.dart`）用到，是解析旧笔记 `data.mdb` 的独立功能。① 最快：包一层 `try/catch` 做**运行时降级**（ohos 上打开失败就提示“不支持导出”）；② 彻底：改用 `sqlite3` 重写导出。**注意不能用条件导入**——鸿蒙上 `dart.library.io` 同样为 `true`，条件导入区分不了 ohos 与 io 平台 |
| `media_kit_video` / `media_kit_libs_*` | 只有 3.27 列 ✓，3.35 没有原生库 | 视频：换 `video_player`（CPF 适配）；音频：换 `just_audio` / `audioplayers`（均已适配） |
| `win32_registry` | 纯 Windows 用 | 已被 `Platform.isWindows` 包住，ohos 上不执行即可，确保导入路径不触发 `DynamicLibrary.open` |

### 4.3 平台判定要补一类

在 `lib/core/` 加一个判定并替换散落的 `Platform.isXxx`：

```dart
const kIsOhos = bool.fromEnvironment('dart.library.ohos'); // 或运行时 Platform.operatingSystem == 'ohos'
```

至少要改这些位置（否则鸿蒙上功能会被当成“桌面端”走错分支）：
`record` 录音（`isSupported => Platform.isAndroid`）、`updateCheck`（`if (Platform.isAndroid)`）、
沉浸式状态栏/edge-to-edge、文件选择器、导出目录、MCP 的本地 HTTP 服务开关。

### 4.4 pubspec 写法示例

```yaml
dependencies:
  flutter_inappwebview:
    git:
      url: https://gitcode.com/CPF-Flutter/flutter_inappwebview.git
  path_provider:
    git:
      url: https://gitcode.com/CPF-Flutter/flutter_packages.git
      path: packages/path_provider/path_provider
```

## 5. 签名与构建

1. 用 DevEco Studio 打开 `ohos/` 目录 → **File → Project Structure → Signing Configs** →
   勾选 *Automatically generate signature*（需要已实名认证的华为账号；真机首次要登记 UDID）
2. 命令行构建：

   ```powershell
   flutter clean
   flutter pub get
   flutter build hap --release
   ```

3. 产物：`build/ohos/hap/entry-default-signed.hap`
   （旧版本 SDK 在 `ohos/entry/build/default/outputs/default/entry-default-signed.hap`）
4. 安装 / 调试：

   ```powershell
   flutter devices
   hdc -t <deviceId> install build/ohos/hap/entry-default-signed.hap
   flutter run --debug -d <deviceId>
   ```

5. App 包（上架用）：`flutter build app --release`

## 6. 常见坑（都是官方 FAQ 里的）

- `hvigor ERROR: Schema validate failed`（`srcPath` / `scrPath` pattern 校验）：
  改 `DevEco Studio\tools\hvigor\hvigor-ohos-plugin\res\schemas\ohos-project-build-profile-schema.json`，
  删掉 `"pattern": "^(\\./|\\.\\./)[\\s\\S]+$"` 那一行
- `Cannot find belonging project path for module at D:\`：改 `core-module-model-impl.js` 的 `findBelongProjectPath`
- `flutter clean` 报 `.ohos/build-profile.json5` 不存在：删掉 `.ohos` 再 `flutter pub get`
- debug 包 `Wrong full snapshot version`：`FLUTTER_STORAGE_BASE_URL=https://flutter-ohos.obs.cn-south-1.myhuaweicloud.com`，清 `bin/cache` 和工程缓存
- 命令莫名其妙跑回 Google Flutter：`flutter_flutter\bin` 必须在 PATH **最前面**

## 7. 建议的落地顺序

1. 分支 `feat/ohos`，先 `flutter create --platforms ohos .` 出一个**能跑的空壳**（暂时注释 objectbox / media_kit / pdfx 相关页面）
2. 逐页恢复，优先 `flutter_inappwebview`（资源/测评/学习三页都是 HTML）
3. 再补 pdfx / audio / record
4. 最后处理 objectbox 的条件导入与平台判定

## 8. CI（GitHub Actions）

可以放进现有 `.github/workflows/publish-release.yml`，但**建议先单独一个 workflow 手动触发**，
等本工程真的能 `build hap` 再合进 release 流水线。

三种结果要分清：

| 目标 | CI 可行性 | 需要什么 |
| --- | --- | --- |
| 未签名 HAP（编译验证 / 产物归档） | ✅ 和在跑的 iOS unsigned IPA 同一套路 | `flutter build hap --release --no-codesign` |
| 可安装的 debug HAP | ❌ 基本不可行 | 自动签名要真机 UDID 或 DevEco GUI |
| 可分发的 release HAP | ⚠️ 可行但重 | AppGallery Connect 的 release 证书 `.cer` + profile `.p7b` + keystore `.p12`，走 `hap-sign-tool` 或 `build-profile.json5` 的 signingConfigs |

关键点：

- **DevEco Studio 是 GUI，装不进 runner** → 用官方 command-line-tools。
  现成 action：`ErBWs/setup-ohos@v2`（下载 CLI tools，产出 `HOS_SDK_HOME` / `OHOS_NDK_HOME`，自带 cache）
- **Google Flutter 不支持 ohos** → `subosito/flutter-action` 用不了，只能自己 clone
  `CPF-Flutter/flutter_flutter` 的 tag 并缓存（3.35 起 engine 已并进仓库，仓库很大）
- **不要**把 `FLUTTER_STORAGE_BASE_URL` 设成 `storage.flutter-io.cn`，那里没有 ohos engine 产物
- Linux runner 要 `libgl1`，ohpm 要 `~/.npmrc`
- 触发路径记得加 `ohos/**`、`tool/ohos/**`

```yaml
  ohos-unsigned:
    runs-on: ubuntu-latest
    timeout-minutes: 45
    env:
      FLUTTER_OH_TAG: 3.35.8-ohos-1.0.4
      FLUTTER_OH_DIR: ${{ github.workspace }}/.toolchain/flutter_flutter
    steps:
      - uses: actions/checkout@v4

      - name: HarmonyOS CLI tools（SDK / ohpm / hvigor / node）
        uses: ErBWs/setup-ohos@v2
        with:
          version: 6.1.1.280     # 首次跑按 flutter doctor 的提示对齐
          cache: true

      - name: Linux 依赖
        run: sudo apt-get update && sudo apt-get install -y libgl1-mesa-dev

      - name: 缓存 Flutter OH
        uses: actions/cache@v4
        with:
          path: ${{ env.FLUTTER_OH_DIR }}
          key: flutter-ohos-${{ env.FLUTTER_OH_TAG }}

      - name: 拉 Flutter OH
        run: |
          set -euo pipefail
          if [ ! -d "$FLUTTER_OH_DIR/.git" ]; then
            git clone --depth 1 --branch "$FLUTTER_OH_TAG" \
              https://gitcode.com/CPF-Flutter/flutter_flutter.git "$FLUTTER_OH_DIR"
          fi

      - name: 构建未签名 HAP
        run: |
          set -euo pipefail
          TOOL_HOME="$(dirname "$HOS_SDK_HOME")"          # …/command-line-tools
          export DEVECO_SDK_HOME="$HOS_SDK_HOME"
          export PATH="$FLUTTER_OH_DIR/bin:$TOOL_HOME/tools/ohpm/bin:$TOOL_HOME/tools/hvigor/bin:$TOOL_HOME/tools/node:$PATH"
          export PUB_CACHE="$RUNNER_TEMP/pub-cache"
          export FLUTTER_GIT_URL=https://gitcode.com/CPF-Flutter/flutter_flutter.git
          printf 'registry=https://repo.huaweicloud.com/repository/npm/\n@ohos:registry=https://repo.harmonyos.com/npm/\n' > ~/.npmrc
          flutter --version
          flutter doctor -v
          flutter pub get
          flutter build hap --release --no-codesign --target-platform ohos-arm64

      - uses: actions/upload-artifact@v4
        with:
          name: ohos-unsigned
          path: build/ohos/hap/*.hap
          if-no-files-found: error
```

## 参考

- Flutter OH 主仓：<https://gitcode.com/CPF-Flutter/flutter_flutter>
- HarmonyOS CI 工具链 action：<https://github.com/ErBWs/setup-ohos>
- 环境搭建：<https://gitcode.com/CPF-Flutter/flutter_samples/blob/master/docs/ohos/getting-started/flutter-oh-env-setup.md>
- 应用构建：<https://gitcode.com/CPF-Flutter/flutter_samples/blob/master/docs/ohos/app-development/flutter-oh-app-build-guide.md>
- 三方库适配列表：<https://gitcode.com/CPF-Flutter/docs/blob/main/ThirdpartyLibrarites.md>
