# JS 插件模板

普通 npm 包，esbuild 打成单文件，安装时不需要 `npm install`。

```powershell
npm install          # 只装 esbuild（开发期）
npm run build        # src/index.js -> dist/index.js
npm run pack         # 生成 dist/com.example.template.zytbplugin
```

然后在 App「设置 → 插件 → 导入」选择生成的 `.zytbplugin`。

## 改什么

- `src/index.js`：页面组件，`mount(Home)`；
- `package.json` 的 `zytb`：插件 id、页面、入口、注册位置；
- `zytb.bundle` 保持 `esbuild`，这样不需要在安装期跑 npm。

## 规则

- 入口必须导出组件（`module.exports = { Home }` 或 `export default`）；
- 组件返回 `ui.Scaffold(...)`，颜色/字号用语义 token（`primary`、`titleMedium`）；
- 异步请求用 `await host.http(...)`，不要自己拿 token；
- 页面关闭时 Node 进程会退出，定时器不会跨页泄漏。
