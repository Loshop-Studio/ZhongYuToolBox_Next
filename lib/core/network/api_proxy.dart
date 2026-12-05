import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';

import 'proxy_settings.dart';

/// 把业务 API 请求接到 HTTP 代理上。
///
/// 只有通过 [bind] / [createDio] 绑定过的 [Dio] 会走代理；图片、附件、
/// 安装包等资源请求使用各自的直连客户端，不受影响（对应设置页里
/// 「资源不要」的约定）。
///
/// 代理开关或地址变化时，已绑定的 [Dio] 会换用新的 [HttpClient]：
/// 新请求立即生效，进行中的请求不会被强制中断。
abstract final class ApiProxy {
  static final Map<Dio, _Binding> _bindings = <Dio, _Binding>{};

  /// 新建一个走代理的 [Dio]，并跟随 [settings] 的变化即时生效。
  static Dio createDio(BaseOptions options, {ProxySettings? settings}) {
    final dio = Dio(options);
    bind(dio, settings: settings);
    return dio;
  }

  /// 让 [dio] 之后的请求走代理；重复绑定同一个 [Dio] 只保留一份监听。
  static void bind(Dio dio, {ProxySettings? settings}) {
    _bindings.remove(dio)?.dispose();
    _bindings[dio] = _Binding(dio, settings ?? ProxySettings.instance);
  }

  /// 解除绑定（替换客户端或测试时使用）。
  static void unbind(Dio dio) {
    _bindings.remove(dio)?.dispose();
  }

  @visibleForTesting
  static int get boundCount => _bindings.length;

  /// 按 [settings] 创建底层 [HttpClient]；未启用代理时等价于直连。
  static HttpClient createHttpClient(ProxySettings settings) {
    final client = HttpClient();
    final rule = settings.findProxyRule;
    if (rule == null) return client;
    client.findProxy = (_) => rule;

    final username = settings.username;
    if (username.isNotEmpty) {
      final credentials = HttpClientBasicCredentials(
        username,
        settings.password,
      );
      // 407 后由 dart:io 协商并自动带上 Proxy-Authorization。
      // HTTPS 目标走 CONNECT 隧道，凭据只发给代理、不会泄漏给站点。
      client.addProxyCredentials(settings.host, settings.port, '', credentials);
      client.authenticateProxy = (host, port, scheme, realm) async {
        client.addProxyCredentials(host, port, realm ?? '', credentials);
        return true;
      };
    }
    return client;
  }
}

class _Binding {
  _Binding(this.dio, this.settings) {
    _apply();
    settings.addListener(_apply);
  }

  final Dio dio;
  final ProxySettings settings;

  void _apply() {
    final previous = dio.httpClientAdapter;
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => ApiProxy.createHttpClient(settings),
    );
    if (previous is IOHttpClientAdapter) {
      // 换配置后旧连接池不再复用；不强制关闭，避免打断进行中的请求。
      try {
        previous.close(force: false);
      } catch (_) {
        // 旧适配器可能已关闭，忽略即可。
      }
    }
  }

  void dispose() {
    settings.removeListener(_apply);
  }
}
