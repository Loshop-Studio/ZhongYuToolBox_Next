# MCP 服务

中育Toolbox 内置一个本地 MCP（Model Context Protocol）服务：AI 客户端可以通过它直接使用工具箱的账号、云笔记、图库、测评、错题本、专栏、优客畅学、随身答、消息、应用下载、插件等能力，并且可以读取 App 内 WebView 当前页面的**可见文本**与**原始 HTML**。

入口：主页 →「MCP 服务」卡片（或功能区的「MCP 服务」）。

## 开启与连接

1. 打开 App，进入「主页 → MCP 服务」。
2. 打开右上角开关。状态变为「运行中」后记下：
   - 端点：`http://127.0.0.1:17345/mcp`（端口可改）
   - 访问令牌：点眼睛显示，点复制按钮复制
3. 在支持 Streamable HTTP 的 MCP 客户端里填写端点，并加请求头：

```
Authorization: Bearer <访问令牌>
```

服务只监听 `127.0.0.1`，不会暴露到局域网或公网；关闭开关立即停止监听。

## 安卓后台常驻与悬浮窗

Android 会回收后台普通进程，所以开启 MCP 时 App 会自动启动一个**前台服务 + 常驻通知**，让 MCP 服务在切到后台后继续被 AI 客户端访问：

- 前台服务随「MCP 服务」开关启动/停止，关闭 MCP 后通知与悬浮窗一并消失。
- Android 13+ 首次启动会请求通知权限；拒绝通知权限不影响 MCP 本身，但系统可能不显示常驻通知。
- 管理页的「安卓后台常驻」卡片会显示前台服务状态，可手动刷新或重试。

悬浮窗：

- 打开「MCP 服务 → 安卓后台常驻 → 悬浮窗」开关，按提示授予「显示在其他应用上层」权限。
- 授权后会出现一个可拖动的 `MCP 运行中 · 端口` 小窗；点一下回到 App。
- 未授权时只运行前台服务；授权后无需重启 MCP，返回 App 会自动显示。
- 关闭悬浮窗不会停止 MCP 或前台服务，只隐藏小窗。

部分国产系统（小米/华为/OPPO/vivo 等）还需要在系统设置中允许「自启动」「后台运行」或关闭针对本应用的省电限制，否则前台服务也可能被厂商策略清理。

### Cursor / VS Code 等（mcp.json）

```json
{
  "mcpServers": {
    "zhongyu-toolbox": {
      "url": "http://127.0.0.1:17345/mcp",
      "headers": { "Authorization": "Bearer <访问令牌>" }
    }
  }
}
```

### Claude Desktop（通过 mcp-remote 桥接）

```json
{
  "mcpServers": {
    "zhongyu-toolbox": {
      "command": "npx",
      "args": [
        "-y", "mcp-remote", "http://127.0.0.1:17345/mcp",
        "--header", "Authorization: Bearer <访问令牌>"
      ]
    }
  }
}
```

### 自检

浏览器打开 `http://127.0.0.1:17345/` 会看到运行状态页；打开 `/health` 返回 JSON。直接打开 `/mcp` 返回 405 是正常行为（该端点只接受 POST，不使用 SSE GET）。

## 传输与协议

- 传输：MCP Streamable HTTP（JSON-RPC 2.0 over POST `/mcp`）
- 协议版本：协商 `2025-06-18` / `2025-03-26` / `2024-11-05`
- 支持：`initialize`、`tools/list`、`tools/call`、`resources/list`、`resources/read`、`ping`、通知（202）
- 支持批量 JSON-RPC；`GET /mcp` 按规范返回 405；`DELETE /mcp` 结束会话
- 请求体上限 8 MB；工具执行超时 180 秒

## 工具目录

工具名统一以 `tb_` 开头，覆盖以下功能域：

| 分类 | 代表工具 |
| --- | --- |
| 系统 | `tb_app_status`、`tb_app_navigate`、`tb_api_request`、`tb_api_get_text`、`tb_app_update_check` |
| 账号 | `tb_accounts_list`、`tb_account_login`、`tb_account_switch`、`tb_profile_get`、`tb_profile_update` |
| 云笔记 | `tb_notes_list`、`tb_notes_tree`、`tb_notes_search`、`tb_notes_get`、`tb_notes_create_note`、`tb_notes_move`、`tb_notes_export_zip`、`tb_notes_export_pdf`、`tb_teacher_share_*` |
| 图库 | `tb_gallery_list`、`tb_gallery_upload`、`tb_gallery_trash`、`tb_gallery_delete` |
| 测评 | `tb_exam_tasks`、`tb_exam_pending_count`、`tb_exam_detail`、`tb_exam_overview`、`tb_exam_analysis`、`tb_exam_question_html`、`tb_exam_export_answers` |
| 错题本 | `tb_mistake_books`、`tb_mistake_items`、`tb_mistake_detail`、`tb_mistake_v2_search`、`tb_mistake_v2_detail`、`tb_mistake_v2_collections` 等 |
| 专栏 | `tb_column_tree`、`tb_column_pages`、`tb_column_page_detail`、`tb_column_like`、`tb_column_collect`、`tb_column_comments`、`tb_column_messages`、`tb_notice_get` |
| 优客畅学 | `tb_lesson_courses`、`tb_lesson_detail`、`tb_lesson_content`、`tb_lesson_quiz_start`、`tb_lesson_quiz_answer`、`tb_lesson_quiz_complete` |
| 随身答 | `tb_quora_catalogs`、`tb_quora_sessions`、`tb_quora_messages`、`tb_quora_send_text`、`tb_quora_remove_message`、`tb_quora_remove_sessions`、`tb_quora_create_session`、`tb_quora_image_search` |
| 应用 | `tb_app_downloads_catalog`、`tb_app_download_check`、`tb_app_download`、`tb_net_read_url`、`tb_questionnaire_url`、`tb_linspirer_apps`、`tb_linspirer_password` |
| 插件 | `tb_plugins_list`、`tb_plugin_install`、`tb_plugin_set_enabled`、`tb_plugin_remove`、`tb_plugin_catalog` |
| 消息 | `tb_messages_unread`、`tb_messages_open` |
| 开发者 | `tb_dev_aes_key`、`tb_dev_decrypt`、`tb_dev_encrypt`、`tb_dev_oss_upload` |
| 网页 | `tb_webview_list`、`tb_webview_read`、`tb_webview_eval`、`tb_webview_open`、`tb_webview_navigate`、`tb_webview_reload`、`tb_webview_back`、`tb_webview_forward` |

精确参数 Schema 可在管理页展开工具查看，或调用 `tools/list`。

`tb_account_login` / `tb_account_switch` 遇到新设备短信验证时不会直接失败：工具会把验证码发到账号绑定手机，返回 `needSmsVerification`、`userId`、`mobile` 和提示，让用户提供验证码后带 `smsCode` 再调用一次即可。

## 读取 App 内 WebView 的文本与原始 HTML

App 里由 `flutter_inappwebview` 打开的页面都会注册到 WebView 注册表，包括：

- 专栏文章（含桌面端右侧预览）
- 优客畅学课程/章节（含桌面端预览）
- 测评题目页、错题题目页
- 公告、问卷调查、网阅联考
- 选课页、附件网页、PPT 预览、通用 HTML 内容

使用流程：

1. `tb_webview_list` 拿到页面 `id`、标题、URL。
2. 读取：
   - `tb_webview_read` + `{"id": 3, "format": "text"}` → `innerText` 可见文本
   - `tb_webview_read` + `{"id": 3, "format": "html"}` → `document.documentElement.outerHTML` 原始 HTML
   - `format: "both"` → 两者
   - `maxChars` 控制截断（默认 500000，0 表示不截断）
3. 需要精确操作 DOM 时用 `tb_webview_eval` 执行 JS。
4. 需要让 App 打开新页面时用 `tb_webview_open`（会真的打开用户可见的 WebView），加载完成后直接返回内容。

读取成功的内容会缓存最后一次快照；页面关闭后再次读取会返回 `cached: true` 的快照，而不是直接失败。

相同的两个内容也作为 MCP resources 暴露：

- `webview://<id>/text` → 文本
- `webview://<id>/html` → 原始 HTML

支持 `resources/list` 的客户端会直接看到这些资源；否则用上面的 `tb_webview_read` 即可。

示例（PowerShell）：

```powershell
$headers = @{ Authorization = 'Bearer <访问令牌>' }
$body = @{
  jsonrpc = '2.0'
  id = 1
  method = 'tools/call'
  params = @{
    name = 'tb_webview_read'
    arguments = @{ id = 1; format = 'html'; maxChars = 200000 }
  }
} | ConvertTo-Json -Depth 6

Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:17345/mcp' `
  -Headers $headers -ContentType 'application/json' -Body $body
```

## 安全与限制

- 服务只监听回环地址；令牌等同于当前账号的数据权限，**不要发给他人**。
- 回环地址意味着 MCP 客户端必须和 App 在同一台设备上。Windows 桌面端可直接使用；手机端上的 MCP 客户端通常需要 App 与客户端同机，跨设备访问请自行做端口转发（不建议）。
- 开启 MCP 后，任何能读到令牌的本机程序都能读写当前账号数据；不使用时请关闭。
- 写操作（新建/移动/删除笔记、删除图库、发消息、取消订阅、安装/删除插件等）会真实生效。AI 客户端执行前应先向用户确认。
- 页面文本/HTML 来自当前 WebView 的实时 DOM；页面尚未加载完成时可能为空，稍后重试即可。
- WebView 是用户可见的真实页面，`tb_webview_open` / `tb_app_navigate` 会切换 App 界面。
- 端口被占用时会自动顺延最多 9 个端口，以管理页显示的端点为准。
- 当前不提供 SSE GET（`GET /mcp` 返回 405）；请使用支持 Streamable HTTP 的客户端。
