# 首次启动引导（OOBE）

仿 Android 的首次开机引导，六步走完才进主界面。全部代码在 `lib/features/oobe/`。

## 六步流程

| 步 | 内容 | 主按钮 | 可跳过 |
| --- | --- | --- | --- |
| 1 | 你好：logo、版本号、「欢迎使用中育Toolbox」 | 开始 | — |
| 2 | 同意用户协议：正文预览 + 完整协议页 + 勾选 | 同意并继续 | **不可跳过** |
| 3 | 加入交流群：群号大字 + 一键复制 | 下一步 | 可（下一步即跳过） |
| 4 | 添加账号：复用 `/add-account` 两步流程 | 添加账号 / 下一步 | 可（「暂不」） |
| 5 | 个性化主题：明暗 + 主题色，即时生效 | 下一步 | 可 |
| 6 | 介绍功能：7 张功能卡 | 完成 | 可（右上「跳过」） |

- 顶部是逐步点亮的形状指示器，底部是「上一步 + 主按钮」；桌面端支持 ←/→/Enter，
  返回键 = 回上一步。
- 第 4 步点「添加账号」会 `push('/add-account')`；登录成功后 登录页会 `go('/home')`，
  门禁再把人送回 `/oobe`，`OobeStore.step` 记着停留在第 4 步，且已登录时自动前进到第 5 步。
- 完成后：已登录进 `/home`，未登录进 `/login`。
- 从设置页「重新查看新手引导」进来（`/oobe?replay=1`）从第 1 步开始，走完返回原处。

## 视觉：M3E 的变形形状

引导和「关于」页共用同一套 Material 3 Expressive 形状语言（`lib/shared/widgets/md3e_shapes.dart`
的扇贝花形 + `lib/features/oobe/oobe_shapes.dart`）：

| 零件 | 作用 |
| --- | --- |
| `OobeShapeProgress` | 步骤指示器：走过的步骤是小圆点，当前步骤是一枚缓慢旋转的扇贝花形 |
| `OobeShapeBadge` | 每一步标题左侧的 56dp 花形徽标，图标居中，形状低频旋转 |
| `OobeAmbientShape` | 页面右上角从画面外探进来的大扇贝形（tonal 色） |
| `Md3eExpressiveBackdrop` + `Md3eLogoBadge` | 第一屏整块形状家族底纹 + logo 贴纸（与关于页一致） |

规则：只用 `ColorScheme` 的容器色阶、不加投影；按钮统一 `StadiumBorder`；
系统开「移除动画」（`MediaQuery.disableAnimations`）时形状停在静止帧。
widget 测试里必须关掉动画，否则常驻旋转会让 `pumpAndSettle` 永远收敛不了。

## 门禁

`lib/router.dart` 里的 `resolveOobeRedirect()`：

- `OobeStore.instance.needsOobe == true` 时，除 `/oobe*` 与 `/add-account*`
  （第 4 步要跳出去添加账号）之外，任何地址都重定向到 `/oobe`；
- 之后才判断登录态，所以「没登录 + 没走引导」会先看到引导；
- 强制更新页与封禁页在 `lib/app.dart` 层，优先于路由，不受影响。

`needsOobe = !completed || agreedVersion != OobeStore.agreementVersion`：
协议改版（`agreementVersion` 变化）会让老用户重新走一遍第 2 步。

## 存储

`LocalStore`（`settings.json`）里一个键 `zy_oobe`：

```json
{
  "flowVersion": 1,
  "completed": true,
  "agreementVersion": "2.0",
  "agreedAt": "2026-12-08T22:00:00.000",
  "completedAt": "2026-12-08T22:03:00.000",
  "appVersion": "9.9.9"
}
```

当前步骤号只在内存里（`OobeStore.rememberStep`），不落盘。

## 协议文本：installer/c.rtf → asset

运行时**不解析 RTF**。安装包里的 `installer/c.rtf`（GBK 编码）是协议的唯一来源，
由脚本预生成 App 用的纯文本：

```powershell
python tool/legal/build_agreement.py
```

生成 `assets/legal/client_agreement.txt`（随代码提交）：

```
中育Toolbox 客户端安装协议
版本: 2.0
生效日期: 2026 年 12 月 6 日
...
## 第一条 定义
...
```

解析器在 `lib/features/oobe/oobe_agreement.dart`（`## ` = 小标题，`- ` = 条目，
`// ` 开头的行忽略），渲染不依赖 markdown 包。

**改协议时**：改 `installer/c.rtf` → 重跑脚本 → 如果版本号变了，同步修改
`OobeStore.agreementVersion`（`test/agreement_asset_test.dart` 会盯着两者一致）。

## 重置与调试

- `--dart-define=TB_SKIP_OOBE=true`：本次构建跳过门禁（调试主界面用）。
- 开发工具页（主页 → 功能 → 开发工具）「新手引导 → 重置」：清掉状态并立刻重走。
- 设置页「重新查看新手引导」：只回看，不清状态。

## 测试

| 文件 | 覆盖 |
| --- | --- |
| `test/oobe_store_test.dart` | 状态机：同意 / 完成 / 旧版协议重新同意 / 重置 |
| `test/oobe_redirect_test.dart` | 门禁纯函数：哪些路径放行、哪些重定向 |
| `test/oobe_flow_test.dart` | 六步点击走查：协议未勾选不能继续、暂不、跳过、完成落点 |
| `test/agreement_asset_test.dart` | 协议 asset 完整性与版本号一致性 |
