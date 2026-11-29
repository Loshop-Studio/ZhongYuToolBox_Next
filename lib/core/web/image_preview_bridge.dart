import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../shared/widgets/image_preview.dart';

/// 拦截 WebView 里的大图点击，统一交给 [showImagePreview]。
///
/// 只拦「明显是内容图」的 `<img>`：小于 64px 的图标、头像、logo、
/// 课程封面等都会放行，避免影响页面原有交互。Capture 阶段处理并阻止
/// 冒泡，所以图片包在 `<a>` 或页面自己有点击逻辑时也不会先跳走。
const String imagePreviewScript = r'''
(function () {
  if (window.__zyImagePreviewInstalled) return;
  window.__zyImagePreviewInstalled = true;

  var SKIP_CLASS = /(avatar|head|portrait|touxiang|user-pic|userimg|logo|cover|icon|emoji)/;

  function classText(node) {
    var cls = node.className;
    if (typeof cls === 'string') return cls.toLowerCase();
    if (cls && cls.baseVal) return String(cls.baseVal).toLowerCase();
    return '';
  }

  function skipByAncestors(img) {
    var node = img;
    var depth = 0;
    while (node && node !== document.body && depth < 4) {
      var text = classText(node) + ' ' + String(node.id || '').toLowerCase();
      if (SKIP_CLASS.test(text)) return true;
      node = node.parentElement;
      depth++;
    }
    return false;
  }

  function tooSmall(img) {
    var rect = img.getBoundingClientRect();
    var naturalWidth = img.naturalWidth || 0;
    var naturalHeight = img.naturalHeight || 0;
    // 宽而扁的公式图、窄而高的流程图也是内容图，因此只在两个方向都小时跳过。
    return (rect.width < 64 && rect.height < 64) ||
      (naturalWidth < 80 && naturalHeight < 80);
  }

  function imageOf(target) {
    var node = target;
    if (node && node.nodeType === 3) node = node.parentElement;
    while (node && node !== document.body) {
      if (node.tagName && node.tagName.toLowerCase() === 'img') return node;
      node = node.parentElement;
    }
    return null;
  }

  function sourceOf(img) {
    var src = img.getAttribute('data-src') ||
      img.getAttribute('data-original') ||
      img.getAttribute('data-lazy-src') ||
      img.currentSrc || img.src || '';
    src = String(src).trim();
    if (!src) return '';
    var lower = src.toLowerCase();
    if (lower.indexOf('data:image/') === 0) return src;
    if (lower.indexOf('blob:') === 0) return '';
    try {
      src = new URL(src, document.baseURI || location.href).href;
    } catch (e) {
      return '';
    }
    return src.indexOf('http') === 0 ? src : '';
  }

  function onClick(event) {
    var img = imageOf(event.target);
    if (!img) return;
    if (tooSmall(img) || skipByAncestors(img)) return;
    var src = sourceOf(img);
    if (!src) return;
    event.preventDefault();
    event.stopPropagation();
    if (event.stopImmediatePropagation) event.stopImmediatePropagation();
    var name = img.getAttribute('alt') || img.getAttribute('title') || '';
    try {
      if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        window.flutter_inappwebview.callHandler('open_image', src, name);
      }
    } catch (e) {}
  }

  document.addEventListener('click', onClick, true);
})();
''';

/// 注册 `open_image` 接收端；每个带图片的 WebView 在 onWebViewCreated 时调用一次。
void registerImagePreviewHandler(
  InAppWebViewController controller,
  BuildContext context, {
  String tag = 'Web',
}) {
  controller.addJavaScriptHandler(
    handlerName: 'open_image',
    callback: (args) {
      if (args.isEmpty || !context.mounted) return null;
      final url = args.first?.toString() ?? '';
      if (url.isEmpty) return null;
      final name = args.length > 1 ? args[1]?.toString() ?? '' : '';
      final preview = url.length > 160 ? '${url.substring(0, 160)}…' : url;
      debugPrint('[$tag] open_image url=$preview name=$name');
      unawaited(showImagePreview(context, url: url, name: name));
      return null;
    },
  );
}
