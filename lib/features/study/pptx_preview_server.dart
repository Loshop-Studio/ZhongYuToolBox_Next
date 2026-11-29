import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 给 PPT 预览用的本地 HTTP 服务。
///
/// 优客畅学网页只把附件 URL 交给客户端，OSS 响应没有 CORS 头，
/// WebView 里直接 `fetch` 会被浏览器拦截；而把几十 MB 的 pptx 用 base64
/// 注入 JS 又太占内存。所以先由 Dio 把文件下载到本地，再由这个只监听
/// 回环地址的临时服务把「渲染页 + JS 引擎 + pptx 文件」一起提供出去，
/// WebView 看到的始终是同源页面。
///
/// URL 里带随机 token，避免本机其它进程或网页扫到临时端口就能读到文件。
class PptxPreviewServer {
  PptxPreviewServer._(this._server, this._file, this._token, this._assets) {
    _server.listen(
      (request) => unawaited(_handle(request)),
      onError: (Object error, StackTrace stack) {
        debugPrint('[PptxPreviewServer] $error');
      },
    );
  }

  final HttpServer _server;
  final File _file;
  final String _token;
  final Map<String, Uint8List> _assets;

  /// `http://127.0.0.1:<port>/<token>`，调用方自行补尾部的 `/`。
  String get origin =>
      'http://${_server.address.address}:${_server.port}/$_token';

  static const String _vueAsset = 'assets/pptx/vue.global.prod.js';
  static const String _officeAsset = 'assets/pptx/vue-office-pptx.umd.js';

  static Future<PptxPreviewServer> start(File file) async {
    final assets = <String, Uint8List>{
      '/vue.global.prod.js': _bytes(await rootBundle.load(_vueAsset)),
      '/vue-office-pptx.umd.js': _bytes(await rootBundle.load(_officeAsset)),
      '/viewer.js': Uint8List.fromList(utf8.encode(_viewerJs)),
    };
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return PptxPreviewServer._(server, file, _randomToken(), assets);
  }

  Future<void> close() async {
    try {
      await _server.close(force: true);
    } catch (error) {
      debugPrint('[PptxPreviewServer] close failed: $error');
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      response.headers
        ..set(HttpHeaders.cacheControlHeader, 'no-store')
        ..set('X-Content-Type-Options', 'nosniff');

      final path = request.uri.path;
      if (path == '/favicon.ico') {
        response.statusCode = HttpStatus.noContent;
        return;
      }
      final prefix = '/$_token';
      if (!path.startsWith('$prefix/')) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final key = path.substring(prefix.length);

      if (key == '/') {
        response.headers.contentType = ContentType.html;
        response.write(_indexHtml);
        return;
      }
      if (key == '/file.pptx') {
        final length = await _file.length();
        response.headers.contentType = ContentType(
          'application',
          'vnd.openxmlformats-officedocument.presentationml.presentation',
        );
        response.contentLength = length;
        if (request.method == 'GET') {
          await response.addStream(_file.openRead());
        }
        return;
      }
      final asset = _assets[key];
      if (asset != null) {
        response.headers.contentType = key.endsWith('.js')
            ? ContentType('application', 'javascript', charset: 'utf-8')
            : ContentType.binary;
        response.contentLength = asset.length;
        if (request.method == 'GET') response.add(asset);
        return;
      }
      response.statusCode = HttpStatus.notFound;
    } catch (error) {
      debugPrint('[PptxPreviewServer] ${request.uri}: $error');
      try {
        response.statusCode = HttpStatus.internalServerError;
      } catch (_) {
        // 响应头已经发出，无法再改状态码。
      }
    } finally {
      try {
        await response.close();
      } catch (_) {
        // 客户端可能已经断开。
      }
    }
  }

  static Uint8List _bytes(ByteData data) =>
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

  static String _randomToken() {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static const String _indexHtml = r'''<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=5, user-scalable=yes">
<style>
  html, body {
    margin: 0;
    padding: 0;
    height: 100%;
    overflow: hidden;
    background: #e9eaec;
  }
  #root {
    position: absolute;
    left: 0;
    top: 0;
    right: 0;
    bottom: 0;
  }
  /* pptx-preview 默认用黑底，这里统一成和 PDF 预览一样的浅灰背景。 */
  .pptx-preview-wrapper {
    background: #ffffff !important;
  }
  .pptx-preview-slide-wrapper {
    box-shadow: 0 1px 5px rgba(0, 0, 0, 0.28);
  }
  .pptx-preview-wrapper::-webkit-scrollbar {
    width: 0;
    height: 0;
  }
</style>
</head>
<body>
<div id="root"></div>
<script src="vue.global.prod.js"></script>
<script>
window.process = { env: { NODE_ENV: 'production' } };
window.VueDemi = window.Vue;
</script>
<script src="vue-office-pptx.umd.js"></script>
<script src="viewer.js"></script>
</body>
</html>
''';

  static const String _viewerJs = r'''(function () {
  'use strict';

  var root = document.getElementById('root');
  var app = null;
  var buffer = null;
  var slideCount = 0;
  var currentPage = 0;
  var lastReported = 0;
  var restorePage = 1;
  var resizeTimer = null;
  var lastWidth = 0;
  var lastHeight = 0;

  function report(type, data) {
    var payload = data || {};
    payload.type = type;
    try {
      if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        var result = window.flutter_inappwebview.callHandler(
          'pptx_state',
          JSON.stringify(payload)
        );
        if (result && typeof result.catch === 'function') result.catch(function () {});
      }
    } catch (e) {}
    try {
      console.log('[pptx] ' + type + ' ' + JSON.stringify(payload));
    } catch (e) {}
  }

  function fail(error) {
    if (slideCount > 0) return;
    report('error', {
      message: String((error && (error.message || error)) || 'render failed')
    });
  }

  function wrapper() {
    return document.querySelector('.pptx-preview-wrapper');
  }

  function slideNodes() {
    return document.querySelectorAll('.pptx-preview-slide-wrapper');
  }

  function updatePage() {
    var box = wrapper();
    var nodes = slideNodes();
    if (!box || !nodes.length) return;
    var top = box.scrollTop;
    var index = 0;
    for (var i = 0; i < nodes.length; i++) {
      if (nodes[i].offsetTop - top <= 12) index = i;
    }
    var page = index + 1;
    if (page === lastReported) return;
    lastReported = page;
    currentPage = page;
    report('page', { page: page, total: slideCount || nodes.length });
  }

  function bindScroll() {
    var box = wrapper();
    if (!box) return;
    box.addEventListener('scroll', updatePage, { passive: true });
    updatePage();
  }

  function goTo(page, smooth) {
    var box = wrapper();
    var nodes = slideNodes();
    if (!box || !nodes.length) return;
    var index = Math.max(0, Math.min(nodes.length - 1, (page | 0) - 1));
    var node = nodes[index];
    if (!node) return;
    if (smooth && box.scrollTo) {
      box.scrollTo({ top: node.offsetTop, behavior: 'smooth' });
    } else {
      box.scrollTop = node.offsetTop;
    }
  }

  function onRendered(pptx) {
    slideCount =
      pptx && pptx.slides ? pptx.slides.length : slideNodes().length;
    currentPage = 1;
    lastReported = 0;
    bindScroll();
    report('rendered', { slides: slideCount });
    if (restorePage > 1) {
      setTimeout(function () {
        goTo(restorePage, false);
      }, 60);
    }
  }

  function onError(error) {
    fail(error);
  }

  function mount() {
    if (!window.Vue || !window['vue-office-pptx']) {
      fail('预览组件加载失败');
      return;
    }
    var width = Math.max(1, Math.round(root.clientWidth || window.innerWidth));
    var height = Math.max(1, Math.round(root.clientHeight || window.innerHeight));
    lastWidth = width;
    lastHeight = height;
    restorePage = currentPage > 0 ? currentPage : 1;

    if (app) {
      try {
        app.unmount();
      } catch (e) {}
      app = null;
    }
    root.innerHTML = '';

    var component = window['vue-office-pptx'];
    app = window.Vue.createApp({
      render: function () {
        return window.Vue.h('div', { class: 'viewer' }, [
          window.Vue.h(component, {
            src: buffer,
            options: { width: width, height: height },
            onRendered: onRendered,
            onError: onError
          })
        ]);
      }
    });
    app.mount(root);
    report('mounting', { width: width, height: height });
  }

  window.__zyPptxGoTo = function (page) {
    goTo(page, true);
  };

  window.__zyPptxReload = function () {
    if (!buffer) return;
    slideCount = 0;
    lastReported = 0;
    mount();
  };

  window.addEventListener('error', function (event) {
    fail(event && (event.error || event.message));
  });
  window.addEventListener('unhandledrejection', function (event) {
    fail(event && event.reason);
  });

  window.addEventListener('resize', function () {
    if (!buffer || !app) return;
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(function () {
      var width = Math.round(root.clientWidth || window.innerWidth);
      var height = Math.round(root.clientHeight || window.innerHeight);
      if (Math.abs(width - lastWidth) > 24 || Math.abs(height - lastHeight) > 24) {
        mount();
      }
    }, 400);
  });

  fetch('file.pptx', { cache: 'no-store' })
    .then(function (response) {
      if (!response.ok) throw new Error('HTTP ' + response.status);
      return response.arrayBuffer();
    })
    .then(function (data) {
      buffer = data;
      mount();
    })
    .catch(fail);
})();
''';
}
