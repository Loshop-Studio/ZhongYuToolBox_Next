# 个人信息（Node/JS 版）

从旧的 EVC 版「个人信息」插件（[plugin/profile](../profile/)）移植。

## 能力

| 功能 | 宿主方法 |
| --- | --- |
| 读取 | `host.profile.get()` |
| 改姓名 | `host.profile.update({surname, name})` |
| 换头像 | `host.profile.uploadAvatar()` → 返回 URL，再 `update({picture})` |

签名、token、OSS 上传都在宿主 Dart 侧（[plugin_profile_service.dart](../../lib/core/plugins/node/plugin_profile_service.dart)），
插件不接触 `@_LoshopStudio_2026` 这类密钥。

## 依赖的宿主字段

`init` 消息的 `host` 提供：

```
userId, schoolCode, schoolName, apiBaseUrl, workerApiBaseUrl
```

个人信息走 worker 网关；`apiBaseUrl` 只用于把相对头像路径拼成绝对地址。

## 与旧版的差异

- 旧版依赖宿主注入 `buildProfileAvatar` 这类 Widget 回调，新版改为插件自己组合
  `Container` + `Image` + `FilledButton`，宿主只提供数据；
- 保存成功后宿主会同步更新本地账号的昵称/头像，行为与旧版一致。
