# 中育 Toolbox 插件

新插件一律用 **Node/JS**：普通 npm 包 + 声明式 UI 树，宿主用内置 Node 运行，
把节点树物化成 Flutter Widget。

- [方案与协议](../docs/plugin_node_bridge.md)
- [模板工程](template-node/)（esbuild 单文件）
- [获取用户名示例](js-example/)
- [个人信息示例](js-profile/)（含换头像 / 改姓名）

## 最快开始

```powershell
cp -r plugin/template-node plugin/my-plugin
cd plugin/my-plugin
npm install
npm run build
npm run pack
```

生成的 `dist/<id>.zytbplugin` 在 App「设置 → 插件 → 导入」安装。

## 规则

- `package.json` 的 `zytb` 字段是唯一事实来源（打包时生成 `manifest.json`）；
- `runtime` 只支持 `node`；
- 默认 `bundle: esbuild`，安装期不跑 npm；
- 颜色/字号用语义 token（`primary`、`titleMedium`），跟随宿主主题；
- 插件拥有 Node 的全部能力，只安装可信来源。

## 历史

`plugin/template`、`plugin/example`、`plugin/profile` 是旧的 EVC（dart_eval）
版本，仅作迁移参考；新版本宿主**不再加载**这些包。
