# 中育Toolbox 官网页面

`site/` 是一份纯静态的下载页：首屏、功能、下载、更新日志四个部分，没有构建步骤，
把整个目录丢到任意静态服务器就能访问。

版式、滚动动效与信息结构参考了 [FlClash 官网](https://github.com/chen08209/FlClash)
（GPL-3.0，与本仓库同一协议），配色换成 App 的默认主题色，内容与发布数据全部是
中育Toolbox 的。

## 目录

```
site/
  index.html          页面骨架（文案直接写在 HTML 里）
  CHANGELOG.md        更新日志数据，由脚本生成
  release.json        最新版本与安装包（名称、大小、SHA-256），由脚本生成
  assets/
    style.css         M3 色调表面 + 状态层 + 弹簧曲线
    config.js         下载 / 发布页链接指向哪个仓库（部署时被覆盖）
    shared.js         文案、CHANGELOG.md 解析、时间线 HTML
    app.js            平台检测、下载页签、搜索、复制校验值
    scene.js          滚动场景：图标换形状 / 换主题色 / 停靠左栏
    shapes.js         Material 形状形变数据
    icon.png          App 图标（favicon、页头、og:image）
    fonts/            Archivo / Instrument Sans / Martian Mono（只含拉丁字符，OFL-1.1，见同目录 *-OFL.txt）
```

首屏那个大按钮画的是上传箭头（对应 App 的「上传到图库」），点一下会让图标换到下一个
Material 形状并做一次箭头「往上送」的动画；它不上传任何文件，纯演示。
箭头只在首屏出现，往下滑会淡出，图标回到纯色形状、停靠到左栏。
`scene.js` 里的 `bias` 记录点了几次，滚动时再叠加到形状序号上，所以点完不会立刻被滚动拉回去。

## 本地预览

```powershell
npx serve site          # 或 python -m http.server -d site
# http://localhost:3000
```

`index.html` 里 `fetch('CHANGELOG.md')`、`fetch('release.json')` 需要 http 环境，
直接双击打开 `file://` 会读不到数据（页面其余部分正常）。

## 更新发布数据

每次发版（GitHub Release 出来后）跑一次：

```powershell
node site/tools/build-data.mjs
```

脚本调用 GitHub 的 `GET /repos/{owner}/{repo}/releases` 接口，一次拿到版本、说明与附件
（有 `GITHUB_TOKEN` 环境变量时会自动带上，CI 里用，避开未登录限流），生成：

- `site/release.json`：最新 tag、发布日期、五个安装包的大小与 SHA-256；
- `site/CHANGELOG.md`：`## vX.Y.Z (日期)` + `**新功能** / **问题修复** / **性能** / **其它**`
  四组，条目按“增加 / 修复 / 优化”等前缀归类，中英文之间补空格。

文件名约定与 `.github/workflows/publish-release.yml` 一致：

```
zhongyu-toolbox-windows-v{ver}-setup.exe
zhongyu-toolbox-windows-v{ver}.zip
zhongyu-toolbox-android-v{ver}.apk
zhongyu-toolbox-ios-v{ver}-unsigned.ipa
zhongyu-toolbox-macos-v{ver}.zip
```

## 发布

站点本身放在**本仓库的 `homepage` 分支**（分支根目录就是站点根目录），GitHub Pages
可以从该分支直接提供。

发版时 `.github/workflows/publish-release.yml` 会分两步部署，避免被跨境上传拖住：

1. `homepage-initial`：GitHub Release 一建好就部署，下载链接指向 **GitHub Releases**，
   版本页立刻可用；
2. `gitea`：把五个安装包同步到自建 Gitea（这一步慢）；
3. `homepage`：**只有 Gitea 上传全部成功才跑**，再部署一次，链接切到 Gitea。

链接指向哪个仓库由 `assets/config.js` 决定，部署时由
`.github/actions/publish-site` 覆盖这个文件：

```js
globalThis.ZytbSiteConfig = { releases: 'https://github.com/Loshop-Studio/ZhongYuToolBox_Next' };
```

仓库里提交的那份默认指向 Gitea，本地预览时和线上最终形态一致。

需要在仓库 Secrets 里配置：

| Secret         | 用途                                                     |
| -------------- | -------------------------------------------------------- |
| `GITEA_TOKEN`  | Gitea 访问令牌（`write:repository`），用于创建 Release、上传附件 |

没有这个 Secret 时，`gitea` 和第二次 `homepage` 都会跳过，站点保持 GitHub 链接。

Gitea 侧的上传上限由 nginx 的 `client_max_body_size` 和 Gitea `app.ini` 的
`[server] UPLOAD_FILE_MAX_SIZE` 共同决定；APK 有 160 MB，两处都要放到 200 MB 以上，
否则 API 会返回 413。

## 改动提示

- 文案、功能卡片：直接改 `index.html`；首屏文案与下载提示在 `assets/shared.js` 的 `STRINGS`。
- 主题色：`assets/style.css` 顶部的 `:root` 与 `:root[data-accent="…"]`，对应 App 设置里的自定义主题色；
  `assets/scene.js` 的 `ACCENTS` 控制滚动时依次走过的配色。
- 滚动顺序：`scene.js` 按 `#features → #download → #changelog` 判定左栏标题，
  调整分区时同步改 `sections` 数组和 CSS 里的 `[data-part]` 规则。
- 未签名的安装包（Windows 安装器、macOS zip、iOS IPA）在下载区有对应的提示文案，
  换成签名版本时记得一起改。
