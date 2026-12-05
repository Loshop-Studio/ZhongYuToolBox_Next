import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/web/app_webview_environment.dart';
import '../../core/web/image_preview_bridge.dart';

/// 图片统一尺寸（内容区 1/5）
const String _imgInlineStyle = 'max-width:20% !important;height:auto !important';

/// 把 `<img>` 上的 width/height/style 全部剥掉，再写入统一尺寸。
///
/// 只靠 CSS 压不住：题目 HTML 里常见 `<img style="width:800px !important">`，
/// 内联 `!important` 的优先级高于样式表里的 `!important`，只能在 Dart 侧改写标签。
String _cleanImgTags(String html) {
  return html.replaceAllMapped(
    RegExp(r'<img\b[^>]*>', caseSensitive: false),
    (match) {
      var tag = match[0]!;
      // 页面自己声明的整幅图片（如错题笔记截图）不做 1/5 收缩
      if (RegExp(
        r'''class\s*=\s*["'][^"']*note-shot''',
        caseSensitive: false,
      ).hasMatch(tag)) {
        return tag;
      }
      tag = tag.replaceAll(
        RegExp(
          r'''\s(?:width|height)\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)''',
          caseSensitive: false,
        ),
        '',
      );
      tag = tag.replaceAll(
        RegExp(r'''\sstyle\s*=\s*(?:"[^"]*"|'[^']*')''', caseSensitive: false),
        '',
      );
      return tag.replaceFirst(
        RegExp(r'<img', caseSensitive: false),
        '<img style="$_imgInlineStyle"',
      );
    },
  );
}

/// 注入到所有 HTML 的公共样式。
///
/// 题干图片常带 `width`/`height` 属性或内联 `style="width:800px"`，
/// 必须用 `!important` 才能压住；桌面宽屏下会被撑满，这里统一按内容区 1/5 显示
/// （`max-width` 只限制上限，16/24px 的小图标不受影响）。
const String _contentHtmlStyle = '''
html, body { margin: 0; padding: 0; }
body { padding: 16px; word-break: break-word; }
img,
.stem img, .qststem img, .answers img, .options img {
  max-width: 20% !important;
  height: auto !important;
}
/* 视频 / 附件 iframe 是整幅内容，不能跟着图片压到 1/5 */
video, iframe { max-width: 100% !important; }
svg { max-width: 100% !important; height: auto !important; }
/* 笔记截图 / 整幅图片：按内容区全宽显示 */
.note-shot { max-width: 100% !important; height: auto !important; }
table { border-collapse: collapse; max-width: 100% !important; }
td, th { max-width: 100% !important; }
pre { overflow-x: auto; }
.toolBar { display: none; }
''';

/// 深色模式下的基线样式。
///
/// 题干 / 文章多半是 Word 导出的富文本：大量内联 `color:#000`、黑色表格线，
/// 公式和图表则是「黑线 + 透明底」的图片。直接把这份 HTML 放进深色页面会
/// 变成暗底黑字（看不见）和黑线隐形，所以这里统一做一次「强制暗色」：
/// - 正文默认色提到浅灰，并覆盖常见的纯黑内联色；
/// - 表格线 / 分隔线换成深色主题的描边色；
/// - 给图片垫一层纸白背景，黑线公式与图表才不会丢。
const String _darkHtmlStyle = '''
html, body { background-color: transparent !important; color: #E6E1E5; }
body { color: #E6E1E5; }
a { color: #A8C7FA; }
h1, h2, h3, h4, h5, h6, p, span, div, td, th, li, strong, b, em, i, u {
  color: inherit;
}
[style*="color:#000"], [style*="color: #000"],
[style*="color:rgb(0,0,0)"], [style*="color: rgb(0, 0, 0)"],
font[color="#000000"], font[color="#000"] {
  color: #E6E1E5 !important;
}
/* 上面的选择器按子串匹配，深蓝 #0000xx 也会被扫到，这里补给常用的蓝字配色。 */
[style*="color:#0000ff"], [style*="color:#000080"],
[style*="color:#0000cc"], [style*="color:#0000CC"] {
  color: #A8C7FA !important;
}
table, td, th { border-color: #49454F; }
hr { border-color: #49454F; }
img { background-color: #FFFFFF; }
''';

/// 把公共样式注入任意 HTML。
///
/// 两个坑：
/// 1. 题目 HTML 是完整文档但没有 `<head>`，早先直接 return 原串，样式完全没注入；
/// 2. 题目自带的 `<style>` 里可能有 `img { max-width: 100% }`，同属性后出现的会赢，
///    所以样式必须插到 `</body>` 之前（文档最后）。
///
/// [dark] 为 true 时追加 [_darkHtmlStyle]，让富文本在深色主题下仍然可读。
String wrapContentHtml(String raw, {bool dark = false}) {
  const meta =
      '<meta name="viewport" content="width=device-width, initial-scale=1">';
  final styleTag =
      '<style>$_contentHtmlStyle${dark ? _darkHtmlStyle : ''}</style>';
  raw = _cleanImgTags(raw);
  final lower = raw.toLowerCase();

  if (!lower.contains('<html')) {
    return '<!DOCTYPE html><html><head><meta charset="utf-8">$meta$styleTag'
        '</head><body>$raw</body></html>';
  }

  var result = raw;
  if (lower.contains('</body>')) {
    result = result.replaceFirstMapped(
      RegExp(r'</body>', caseSensitive: false),
      (match) => '$styleTag</body>',
    );
  } else if (lower.contains('<body')) {
    result = result.replaceFirstMapped(
      RegExp(r'<body[^>]*>', caseSensitive: false),
      (match) => '${match[0]}$styleTag',
    );
  } else {
    result = '$styleTag$result';
  }

  if (lower.contains('<head')) {
    result = result.replaceFirstMapped(
      RegExp(r'<head[^>]*>', caseSensitive: false),
      (match) => '${match[0]}$meta',
    );
  }
  return result;
}

/// 富文本 HTML 渲染（专栏文章 / 章节内容 / 题目）。
///
/// 只做必要的排版约束，颜色、字体全部沿用平台默认样式。
///
/// 父级 rebuild 不应该重建 WebView：只有 html 真正变化时才换 key 重新加载，
/// 否则每次 setState 都会重载整页 HTML。
class ContentHtmlView extends StatefulWidget {
  const ContentHtmlView({
    super.key,
    required this.html,
    this.baseUrl = 'https://hagateway.zykj.org/',
    this.loadingText = '正在加载内容…',
    this.onLinkTap,
    this.autoHeight = false,
    this.minHeight = 240,
  });

  final String html;
  final String baseUrl;
  final String loadingText;

  /// 拦截页面内链接（附件 / zyattachment:// 自定义 scheme）
  final void Function(String url)? onLinkTap;

  /// 内容在无界高度容器（ListView / Column）里时必须开启：
  /// WebView 拿到无限高度约束会导致布局卡死。
  final bool autoHeight;

  final double minHeight;

  @override
  State<ContentHtmlView> createState() => _ContentHtmlViewState();
}

class _ContentHtmlViewState extends State<ContentHtmlView> {
  /// 每次调整注入规则时 +1：热重载会复用 State，靠它强制重新生成 HTML
  static const int _styleVersion = 4;

  late String _html;
  late String _wrapped;
  int _version = 0;
  int _wrappedVersion = 0;

  /// 当前注入的是否为深色样式；主题切换后需要重新生成 HTML。
  bool _wrappedDark = false;

  /// autoHeight 模式下量出的内容高度
  double? _contentHeight;

  @override
  void initState() {
    super.initState();
    _html = widget.html;
    _wrapped = wrapContentHtml(widget.html);
    _wrappedVersion = _styleVersion;
  }

  @override
  void didUpdateWidget(covariant ContentHtmlView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.html, widget.html)) return;
    if (oldWidget.html == widget.html) return;
    _html = widget.html;
    _wrapped = wrapContentHtml(widget.html, dark: _wrappedDark);
    _version++;
    _contentHeight = null;
  }

  @override
  Widget build(BuildContext context) {
    // 热重载复用 State 时也重新生成，避免一直用旧样式；
    // 亮暗主题切换同样要换一份 HTML。
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_wrappedVersion != _styleVersion || _wrappedDark != dark) {
      _html = widget.html;
      _wrapped = wrapContentHtml(_html, dark: dark);
      _wrappedVersion = _styleVersion;
      _wrappedDark = dark;
      _version++;
      _contentHeight = null;
    }
    if (_html.trim().isEmpty) {
      return Center(
        child: Text('暂无内容', style: Theme.of(context).textTheme.bodyMedium),
      );
    }
    final webViewError = AppWebViewEnvironment.initializationError;
    if (webViewError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(webViewError, textAlign: TextAlign.center),
        ),
      );
    }

    final webView = InAppWebView(
      key: ValueKey<int>(_version),
      webViewEnvironment: AppWebViewEnvironment.instance,
      initialData: InAppWebViewInitialData(
        data: _wrapped,
        baseUrl: WebUri(widget.baseUrl),
        mimeType: 'text/html',
        encoding: 'utf-8',
      ),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        transparentBackground: true,
        disableContextMenu: true,
        supportZoom: true,
        allowsInlineMediaPlayback: true,
        mediaPlaybackRequiresUserGesture: true,
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: imagePreviewScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
      ]),
      onWebViewCreated: (controller) {
        registerImagePreviewHandler(controller, context, tag: 'ContentHtml');
        McpWebViewRegistry.instance.attach(
          controller,
          kind: 'content',
          title: widget.loadingText.replaceAll('正在', '').replaceAll('…', ''),
          url: widget.baseUrl,
        );
      },
      onLoadStop: (controller, url) {
        McpWebViewRegistry.instance.markLoaded(controller, url: url);
        if (widget.autoHeight) _measureHeight(controller, url);
      },
      shouldOverrideUrlLoading: (controller, navigationAction) async {
        final url = navigationAction.request.url?.toString() ?? '';
        if (url.isEmpty) return NavigationActionPolicy.ALLOW;
        final link = widget.onLinkTap;
        if (link != null && url.startsWith('zyattachment://')) {
          link(url);
          return NavigationActionPolicy.CANCEL;
        }
        return NavigationActionPolicy.ALLOW;
      },
    );

    if (!widget.autoHeight) return webView;
    return SizedBox(
      height: _contentHeight ?? widget.minHeight,
      child: webView,
    );
  }

  Future<void> _measureHeight(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    try {
      final result = await controller.evaluateJavascript(
        source:
            'Math.max(document.body.scrollHeight, document.documentElement.scrollHeight)',
      );
      final height = double.tryParse('$result');
      if (!mounted || height == null || height <= 0) return;
      // 单块内容限高，避免超长页面（大量图片）把 WebView 内存撑爆
      final next = height.clamp(widget.minHeight, 8000.0).toDouble();
      if (_contentHeight == null || (_contentHeight! - next).abs() > 1) {
        setState(() => _contentHeight = next);
      }
    } catch (_) {
      // 量高度失败就保持最小高度，不影响内容展示
    }
  }
}
