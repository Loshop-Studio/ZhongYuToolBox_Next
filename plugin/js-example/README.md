# JS 插件示例（普通 npm 包）

这是一个最小但完整的 Node 插件：普通 `package.json` + 一个导出函数组件，
没有字节码、没有 Flutter/EVC bindings。

## 直接跑（不经过 App）

```powershell
'{"t":"init","payload":{"page":{"id":"home","context":{"posId":"Homepage:Menu"}},"host":{"displayName":"测试"},"env":{}}}' |
  node assets/jsplugin_runtime/host.js --root plugin/js-example --entry index.js --export Home --plugin demo
```

输出是 NDJSON：`ready` → `render`（整棵 UI 树）→ `rpc`（存储/HTTP）。

## 测试

```powershell
flutter test test/js_plugin_session_test.dart
```

## 打包

```powershell
dart run ../../tool/plugin_pack.dart .
```

产物在 `dist/com.example.node.demo.zytbplugin`，可直接在 App「设置 → 插件 → 导入」。

## 说明

- `require('zytb-plugin')` 由宿主运行时注入，插件不需要把它装进 `node_modules`；
- `manifest.json` 由 `zytb` 字段在打包时生成，仓库里的这份仅用于阅读；
- 语法按 ES2020 写，方便以后兼容安卓端较低版本的 Node。
