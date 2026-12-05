import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'js_node_spec.dart';
import 'plugin_error.dart';
import 'plugin_host_bridge.dart';

/// 传给插件的宿主信息。注意：token 不在其中，由宿主代理请求时注入。
@immutable
class JsPluginHostInfo {
  const JsPluginHostInfo({
    required this.pluginId,
    this.username = '',
    this.displayName = '',
    this.userId = '',
    this.schoolCode = '',
    this.schoolName = '',
    this.apiBaseUrl = '',
    this.workerApiBaseUrl = '',
    this.token = '',
  });

  final String pluginId;
  final String username;
  final String displayName;
  final String userId;
  final String schoolCode;
  final String schoolName;
  final String apiBaseUrl;
  final String workerApiBaseUrl;
  final String token;

  Map<String, Object?> toJson() => <String, Object?>{
    'pluginId': pluginId,
    'username': username,
    'displayName': displayName,
    'userId': userId,
    'schoolCode': schoolCode,
    'schoolName': schoolName,
    'apiBaseUrl': apiBaseUrl,
    'workerApiBaseUrl': workerApiBaseUrl,
  };
}

/// 插件打开的浮层（对话框/抽屉/底部弹层）。
class TbOverlay {
  const TbOverlay({required this.kind, required this.tree});

  final String kind;
  final JsNodeSpec tree;
}

/// 一次 Go 插件页面会话。
///
/// 插件进程通过 stdio 发 `tree`/`patch`，宿主维护节点树并重建 Widget；
/// 事件、RPC、文件选择都走这条通道。
class PluginSession {
  PluginSession._(
    this._process,
    this._socket,
    this._hostSessionId,
    this._host,
    this._dataDir,
    this._onLog,
    this._onToast,
    this._onNavigate,
    this._onOpenPage,
    this._onPop,
  );

  final Process? _process;
  final Socket? _socket;
  final String? _hostSessionId;
  JsPluginHostInfo _host;
  final Directory _dataDir;
  void Function(String message, {bool error})? _onLog;
  void Function(String message)? _onToast;
  Future<void> Function(String route, Map<String, Object?> extra)? _onNavigate;
  Future<void> Function(String pageId, Map<String, Object?> context)?
  _onOpenPage;
  Future<void> Function()? _onPop;
  Future<void> Function()? _onHideInjection;

  final StreamController<JsNodeSpec> _trees =
      StreamController<JsNodeSpec>.broadcast();
  final StreamController<PluginRuntimeException> _errors =
      StreamController<PluginRuntimeException>.broadcast();
  final StreamController<TbOverlay?> _overlays =
      StreamController<TbOverlay?>.broadcast();
  Map<String, dynamic>? _overlayRoot;
  String _overlayKind = 'dialog';
  final Completer<void> _ready = Completer<void>();
  final Completer<JsNodeSpec> _firstTree = Completer<JsNodeSpec>();
  final Map<String, Completer<Map<String, Object?>>> _pending =
      <String, Completer<Map<String, Object?>>>{};
  int _requestSeq = 0;

  StreamSubscription<String>? _stdout;
  StreamSubscription<String>? _stderr;
  final Map<String, Uint8List> _files = <String, Uint8List>{};
  final Map<String, Map<String, Object?>> _fileMeta =
      <String, Map<String, Object?>>{};
  int _fileSeq = 0;

  Map<String, dynamic>? _root;
  JsNodeSpec? _latest;
  bool _disposed = false;

  Stream<JsNodeSpec> get trees async* {
    final latest = _latest;
    if (latest != null) yield latest;
    yield* _trees.stream;
  }

  Stream<PluginRuntimeException> get errors => _errors.stream;

  Stream<TbOverlay?> get overlays => _overlays.stream;

  void dismissOverlay() {
    if (_overlayRoot == null) return;
    _overlayRoot = null;
    _emitOverlay();
  }

  JsNodeSpec? get latestTree => _latest;

  static Future<PluginSession> connect({
    required String pluginId,
    required String binaryPath,
    String? packagePath,
    required JsPluginHostInfo host,
    String? dataDirectory,
    Duration timeout = const Duration(seconds: 20),
    void Function(String message, {bool error})? onLog,
    void Function(String message)? onToast,
    Future<void> Function(String route, Map<String, Object?> extra)? onNavigate,
    Future<void> Function(String pageId, Map<String, Object?> context)?
    onOpenPage,
    Future<void> Function()? onPop,
  }) async {
    final binary = File(binaryPath);
    Directory dataDir = Directory(
      dataDirectory ??
          '${binary.parent.path}${Platform.pathSeparator}.zytb-data',
    );
    if (!Platform.isAndroid) await dataDir.create(recursive: true);

    PluginSession session;
    if (Platform.isAndroid) {
      final zipPath = packagePath;
      if (zipPath == null || !File(zipPath).existsSync()) {
        throw PluginRuntimeException('Android 上缺少插件安装包：$packagePath');
      }
      final info = await PluginHostBridge.open(
        zipPath: zipPath,
        args: const [],
      );
      if (info.dataDir.isNotEmpty) {
        dataDir = Directory(info.dataDir);
      }
      await dataDir.create(recursive: true);
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        info.port,
        timeout: const Duration(seconds: 10),
      );
      socket.write('${info.token}\n');
      await socket.flush();
      session = PluginSession._(
        null,
        socket,
        info.sessionId,
        host,
        dataDir,
        onLog,
        onToast,
        onNavigate,
        onOpenPage,
        onPop,
      ).._listen();
    } else {
      if (!binary.existsSync()) {
        throw PluginRuntimeException('插件二进制不存在：$binaryPath');
      }
      final Process process;
      try {
        process = await Process.start(
          binary.absolute.path,
          const <String>[],
          workingDirectory: Directory.systemTemp.path,
          runInShell: false,
        );
      } on ProcessException catch (error) {
        throw PluginRuntimeException('无法启动插件进程：${error.message}');
      }
      session = PluginSession._(
        process,
        null,
        null,
        host,
        dataDir,
        onLog,
        onToast,
        onNavigate,
        onOpenPage,
        onPop,
      ).._listen();
    }

    try {
      session._send(<String, Object?>{
        't': 'init',
        'payload': <String, Object?>{
          'api': 2,
          'pluginId': pluginId,
          'dataDir': dataDir.path,
          'host': host.toJson(),
        },
      });
      await session._ready.future.timeout(timeout);
      return session;
    } catch (_) {
      await session.dispose();
      rethrow;
    }
  }

  static Future<PluginSession> start({
    required String pluginId,
    required String binaryPath,
    required String pageId,
    String? packagePath,
    Map<String, Object?> pageContext = const <String, Object?>{},
    required JsPluginHostInfo host,
    String? dataDirectory,
    Duration timeout = const Duration(seconds: 20),
    void Function(String message, {bool error})? onLog,
    void Function(String message)? onToast,
    Future<void> Function(String route, Map<String, Object?> extra)? onNavigate,
    Future<void> Function(String pageId, Map<String, Object?> context)?
    onOpenPage,
    Future<void> Function()? onPop,
  }) async {
    final session = await connect(
      pluginId: pluginId,
      binaryPath: binaryPath,
      packagePath: packagePath,
      host: host,
      dataDirectory: dataDirectory,
      timeout: timeout,
      onLog: onLog,
      onToast: onToast,
      onNavigate: onNavigate,
      onOpenPage: onOpenPage,
      onPop: onPop,
    );
    await session.openPage(pageId, pageContext);
    return session;
  }

  void updateHost(JsPluginHostInfo host) {
    _host = host;
  }

  void configure({
    void Function(String message, {bool error})? onLog,
    void Function(String message)? onToast,
    Future<void> Function(String route, Map<String, Object?> extra)? onNavigate,
    Future<void> Function(String pageId, Map<String, Object?> context)?
    onOpenPage,
    Future<void> Function()? onPop,
    Future<void> Function()? onHideInjection,
  }) {
    if (onLog != null) _onLog = onLog;
    if (onToast != null) _onToast = onToast;
    if (onNavigate != null) _onNavigate = onNavigate;
    if (onOpenPage != null) _onOpenPage = onOpenPage;
    if (onPop != null) _onPop = onPop;
    if (onHideInjection != null) _onHideInjection = onHideInjection;
  }

  Future<void> openPage(String pageId, Map<String, Object?> context) async {
    await _request('open', <String, Object?>{
      'page': pageId,
      'context': context,
    });
  }

  Future<Map<String, Object?>> declare() => _request('declare', const {});

  Future<List<Map<String, Object?>>> query({
    required String position,
    Map<String, Object?> context = const <String, Object?>{},
  }) async {
    final payload = await _request('query', <String, Object?>{
      'position': position,
      'context': context,
    });
    final entries = payload['entries'];
    if (entries is! List) return const <Map<String, Object?>>[];
    return entries
        .whereType<Map>()
        .map((item) => Map<String, Object?>.from(item))
        .toList(growable: false);
  }

  Future<Map<String, Object?>> auth({
    required String provider,
    Map<String, Object?> account = const <String, Object?>{},
  }) async {
    final payload = await _request('auth', <String, Object?>{
      'provider': provider,
      'account': account,
    });
    if (payload['ok'] != true) {
      throw PluginRuntimeException(payload['error']?.toString() ?? '登录提供方失败');
    }
    final auth = payload['auth'];
    return auth is Map
        ? Map<String, Object?>.from(auth)
        : const <String, Object?>{};
  }

  Future<Map<String, Object?>> _request(
    String type,
    Map<String, Object?> payload,
  ) async {
    final id = 'r${++_requestSeq}';
    final completer = Completer<Map<String, Object?>>();
    _pending[id] = completer;
    _send(<String, Object?>{'t': type, 'id': id, 'payload': payload});
    try {
      return await completer.future.timeout(const Duration(seconds: 20));
    } finally {
      _pending.remove(id);
    }
  }

  void sendEvent(String node, String event, List<Object?> args) {
    _send(<String, Object?>{
      't': 'event',
      'payload': <String, Object?>{'node': node, 'event': event, 'args': args},
    });
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _send(<String, Object?>{'t': 'shutdown'});
    _disposed = true;
    final socket = _socket;
    if (socket != null) {
      await socket.close();
      final hostSessionId = _hostSessionId;
      if (hostSessionId != null) {
        await PluginHostBridge.close(hostSessionId);
      }
    } else {
      final process = _process;
      if (process != null) {
        try {
          await process.exitCode.timeout(const Duration(seconds: 2));
        } on TimeoutException {
          process.kill();
        } catch (_) {
          process.kill();
        }
      }
    }
    await _stdout?.cancel();
    await _stderr?.cancel();
    if (!_trees.isClosed) await _trees.close();
    if (!_errors.isClosed) await _errors.close();
    if (!_overlays.isClosed) await _overlays.close();
  }

  void _listen() {
    final socket = _socket;
    if (socket != null) {
      _stdout = socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_onLine);
      return;
    }
    final process = _process!;
    _stdout = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_onLine);
    _stderr = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          if (line.trim().isEmpty) return;
          _onLog?.call(line, error: true);
        });
    unawaited(
      _process?.exitCode.then((code) {
        if (_disposed) return;
        final error = PluginRuntimeException('插件进程已退出（$code）');
        if (!_firstTree.isCompleted) _firstTree.completeError(error);
        if (!_errors.isClosed) _errors.add(error);
      }),
    );
  }

  void _onLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;
    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      _onLog?.call('无法解析插件输出：$trimmed', error: true);
      return;
    }
    if (decoded is! Map) return;
    final message = Map<String, Object?>.from(decoded);
    final type = message['t']?.toString() ?? '';
    final rawPayload = message['payload'];
    final payload = rawPayload is Map
        ? Map<String, Object?>.from(rawPayload)
        : const <String, Object?>{};

    switch (type) {
      case 'ready':
        if (!_ready.isCompleted) _ready.complete();
        _onLog?.call('插件就绪 / SDK ${payload['sdkVersion'] ?? '?'}');
      case 'declared':
      case 'entries':
      case 'authResult':
        _resolve(message, payload);
      case 'tree':
        final tree = payload['tree'];
        if (tree is! Map) {
          _report(const PluginRuntimeException('插件返回了非法组件树'));
          return;
        }
        _resolve(message, payload);
        _root = Map<String, dynamic>.from(tree);
        _emitTree();
      case 'patch':
        final ops = payload['ops'];
        if (ops is List) {
          for (final op in ops) {
            if (op is Map) _applyOp(Map<String, dynamic>.from(op));
          }
          _emitTree();
        }
      case 'rpc':
        final id = message['id'];
        if (id is num) {
          unawaited(_handleRpc(id.toInt(), payload));
        }
      case 'log':
        _onLog?.call(
          payload['message']?.toString() ?? '',
          error: payload['level']?.toString() == 'error',
        );
      case 'error':
        final error = PluginRuntimeException(
          payload['message']?.toString() ?? '插件运行错误',
          payload['stack']?.toString(),
        );
        final id = message['id'];
        if (id != null) {
          final pending = _pending[id.toString()];
          if (pending != null && !pending.isCompleted) {
            pending.completeError(error);
          }
        }
        _report(error);
    }
  }

  void _resolve(Map<String, Object?> message, Map<String, Object?> payload) {
    final id = message['id'];
    if (id == null) return;
    final pending = _pending[id.toString()];
    if (pending != null && !pending.isCompleted) pending.complete(payload);
  }

  void _emitOverlay() {
    final root = _overlayRoot;
    if (root == null) {
      if (!_overlays.isClosed) _overlays.add(null);
      return;
    }
    final tree = JsNodeSpec.tryParse(root);
    if (tree == null) return;
    if (!_overlays.isClosed) {
      _overlays.add(TbOverlay(kind: _overlayKind, tree: tree));
    }
  }

  void _emitTree() {
    final root = _root;
    if (root == null) return;
    final tree = JsNodeSpec.tryParse(root);
    if (tree == null) return;
    _latest = tree;
    if (!_firstTree.isCompleted) {
      _firstTree.complete(tree);
    } else if (!_trees.isClosed) {
      _trees.add(tree);
    }
  }

  void _report(PluginRuntimeException error) {
    if (!_firstTree.isCompleted) _firstTree.completeError(error);
    if (!_errors.isClosed) _errors.add(error);
  }

  void _applyOp(Map<String, dynamic> op) {
    final root = _root;
    if (root == null) return;
    switch (op['op']) {
      case 'set':
        final id = op['id']?.toString() ?? '';
        final props = op['props'];
        final overlay = _overlayRoot;
        final overlayNode = overlay == null ? null : _findNode(overlay, id);
        final node = overlayNode ?? _findNode(root, id);
        if (node != null && props is Map) {
          final target = node['props'];
          final merged = target is Map
              ? Map<String, dynamic>.from(target)
              : <String, dynamic>{};
          props.forEach((key, value) => merged[key.toString()] = value);
          node['props'] = merged;
          if (overlayNode != null) {
            _emitOverlay();
          }
        }
      case 'insert':
        final parent = _findNode(root, op['parent']?.toString() ?? '');
        final child = op['node'];
        if (parent != null && child is Map) {
          final children = _childrenOf(parent);
          final index = (op['index'] as num?)?.toInt() ?? children.length;
          children.insert(
            index.clamp(0, children.length),
            Map<String, dynamic>.from(child),
          );
        }
      case 'remove':
        final id = op['id']?.toString() ?? '';
        final found = _findParent(root, id);
        if (found != null) found.$1.removeAt(found.$2);
      case 'move':
        final id = op['id']?.toString() ?? '';
        final found = _findParent(root, id);
        if (found == null) return;
        final node = found.$1.removeAt(found.$2);
        final parent = _findNode(root, op['parent']?.toString() ?? '');
        if (parent == null) return;
        final children = _childrenOf(parent);
        final index = (op['index'] as num?)?.toInt() ?? children.length;
        children.insert(index.clamp(0, children.length), node);
      case 'replace':
        final id = op['id']?.toString() ?? '';
        final replacement = op['node'];
        if (replacement is! Map) return;
        final found = _findParent(root, id);
        if (found != null) {
          found.$1[found.$2] = Map<String, dynamic>.from(replacement);
        }
    }
  }

  List<dynamic> _childrenOf(Map<String, dynamic> node) {
    final raw = node['children'];
    if (raw is List) return raw;
    final children = <dynamic>[];
    node['children'] = children;
    return children;
  }

  Map<String, dynamic>? _findNode(Map<String, dynamic> node, String id) {
    if (node['id']?.toString() == id) return node;
    final children = node['children'];
    if (children is List) {
      for (final child in children) {
        if (child is Map<String, dynamic>) {
          final found = _findNode(child, id);
          if (found != null) return found;
        }
      }
    }
    return null;
  }

  (List<dynamic>, int)? _findParent(Map<String, dynamic> node, String id) {
    final children = node['children'];
    if (children is List) {
      for (var i = 0; i < children.length; i += 1) {
        final child = children[i];
        if (child is Map && child['id']?.toString() == id) {
          return (children, i);
        }
        if (child is Map<String, dynamic>) {
          final found = _findParent(child, id);
          if (found != null) return found;
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------- RPC

  Future<void> _handleRpc(int id, Map<String, Object?> payload) async {
    final method = payload['method']?.toString() ?? '';
    final args = payload['args'];
    final arguments = args is Map
        ? Map<String, Object?>.from(args)
        : const <String, Object?>{};
    try {
      final value = await _invoke(method, arguments);
      _send(<String, Object?>{
        't': 'rpcResult',
        'id': id,
        'payload': <String, Object?>{'ok': true, 'value': value},
      });
    } catch (error) {
      _send(<String, Object?>{
        't': 'rpcResult',
        'id': id,
        'payload': <String, Object?>{'ok': false, 'error': error.toString()},
      });
    }
  }

  Future<Object?> _invoke(String method, Map<String, Object?> args) async {
    switch (method) {
      case 'http':
        return _http(args);
      case 'toast':
        _onToast?.call(args['message']?.toString() ?? '');
        return null;
      case 'nav.push':
        final route = args['route']?.toString() ?? '';
        final extra = args['extra'];
        final navigate = _onNavigate;
        if (navigate == null) {
          throw const PluginRuntimeException('当前页面不支持导航');
        }
        await navigate(
          route,
          extra is Map
              ? Map<String, Object?>.from(extra)
              : const <String, Object?>{},
        );
        return null;
      case 'nav.pop':
        final pop = _onPop;
        if (pop == null) {
          throw const PluginRuntimeException('当前页面不支持返回');
        }
        await pop();
        return null;
      case 'plugin.openPage':
        final pageId = args['pageId']?.toString() ?? '';
        final context = args['context'];
        final openPage = _onOpenPage;
        if (openPage == null) {
          throw const PluginRuntimeException('当前页面不支持打开插件页');
        }
        await openPage(
          pageId,
          context is Map
              ? Map<String, Object?>.from(context)
              : const <String, Object?>{},
        );
        return null;
      case 'files.pick':
        return _pickFile(args);
      case 'files.read':
        return _readFile(args);
      case 'files.path':
        return _materializeFile(args);
      case 'files.save':
        return _saveFile(args);
      case 'ui.overlay':
        final kind = args['kind']?.toString() ?? 'dialog';
        final tree = args['tree'];
        if (tree is! Map) return null;
        _overlayKind = kind;
        _overlayRoot = Map<String, dynamic>.from(tree);
        _emitOverlay();
        return null;
      case 'ui.closeOverlay':
        _overlayRoot = null;
        _emitOverlay();
        return null;
      case 'injection.hide':
        final hide = _onHideInjection;
        if (hide != null) await hide();
        return null;
      case 'ui.command':
        return null;
      case 'account.current':
        return _host.toJson();
      default:
        throw PluginRuntimeException('未知宿主方法：$method');
    }
  }

  Future<Map<String, Object?>> _http(Map<String, Object?> args) async {
    final method = (args['method'] ?? 'GET').toString().toUpperCase();
    final rawPath = (args['path'] ?? '').toString().trim();
    if (rawPath.isEmpty) throw const PluginRuntimeException('http 需要 path');
    final base = _host.apiBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final target = rawPath.startsWith('http')
        ? rawPath
        : '$base${rawPath.startsWith('/') ? '' : '/'}$rawPath';
    final uri = Uri.tryParse(target);
    if (uri == null || !uri.hasScheme) {
      throw PluginRuntimeException('非法地址：$target');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.openUrl(method, uri);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json, text/plain, */*',
      );
      if (_host.token.isNotEmpty && _sameOrigin(uri, base)) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${_host.token}',
        );
      }
      final body = args['body'];
      if (body != null) request.write(body is String ? body : jsonEncode(body));
      final response = await request.close();
      final bytes = await response.fold<List<int>>(
        <int>[],
        (previous, chunk) => previous..addAll(chunk),
      );
      final text = utf8.decode(bytes, allowMalformed: true);
      Object? json;
      try {
        json = jsonDecode(text);
      } catch (_) {}
      return <String, Object?>{
        'status': response.statusCode,
        'body': text,
        'json': json,
      };
    } finally {
      client.close(force: true);
    }
  }

  bool _sameOrigin(Uri uri, String base) {
    final host = Uri.tryParse(base);
    return host != null && host.host == uri.host && host.port == uri.port;
  }

  Future<Map<String, Object?>> _pickFile(Map<String, Object?> args) async {
    final types = (args['types'] is List)
        ? (args['types'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final result = await FilePicker.platform.pickFiles(
      type: types.isEmpty ? FileType.any : FileType.custom,
      allowedExtensions: types.isEmpty ? null : types,
      withData: true,
      allowMultiple: args['multiple'] == true,
    );
    if (result == null || result.files.isEmpty) {
      throw const PluginRuntimeException('用户取消选择');
    }
    final picked = result.files.first;
    var bytes = picked.bytes;
    if ((bytes == null || bytes.isEmpty) && picked.path != null) {
      bytes = await File(picked.path!).readAsBytes();
    }
    if (bytes == null) throw const PluginRuntimeException('无法读取所选文件');
    _fileSeq += 1;
    final id = 'f$_fileSeq';
    _files[id] = bytes;
    final meta = <String, Object?>{
      'id': id,
      'name': picked.name,
      'size': bytes.length,
      'mime': '',
    };
    _fileMeta[id] = meta;
    return meta;
  }

  Map<String, Object?> _readFile(Map<String, Object?> args) {
    final id = args['id']?.toString() ?? '';
    final bytes = _files[id];
    if (bytes == null) throw const PluginRuntimeException('文件已失效');
    final offset = (args['offset'] as num?)?.toInt() ?? 0;
    final length = (args['length'] as num?)?.toInt() ?? bytes.length;
    final end = (offset + length).clamp(0, bytes.length);
    final slice = bytes.sublist(offset.clamp(0, bytes.length), end);
    return <String, Object?>{'base64': base64Encode(slice)};
  }

  Future<Map<String, Object?>> _materializeFile(
    Map<String, Object?> args,
  ) async {
    final id = args['id']?.toString() ?? '';
    final bytes = _files[id];
    final meta = _fileMeta[id];
    if (bytes == null || meta == null) {
      throw const PluginRuntimeException('文件已失效');
    }
    final directory = Directory(
      '${_dataDir.path}${Platform.pathSeparator}imports',
    );
    await directory.create(recursive: true);
    final name = (meta['name'] ?? 'file').toString();
    final file = File('${directory.path}${Platform.pathSeparator}${id}_$name');
    await file.writeAsBytes(bytes, flush: true);
    return <String, Object?>{'path': file.path};
  }

  Future<Map<String, Object?>> _saveFile(Map<String, Object?> args) async {
    final bytes = base64Decode(args['base64']?.toString() ?? '');
    final name = args['name']?.toString() ?? 'export.bin';
    final path = await FilePicker.platform.saveFile(fileName: name);
    if (path == null) {
      throw const PluginRuntimeException('用户取消保存');
    }
    await File(path).writeAsBytes(bytes, flush: true);
    return <String, Object?>{'path': path};
  }

  void _send(Map<String, Object?> message) {
    if (_disposed) return;
    try {
      final line = jsonEncode(message);
      final socket = _socket;
      if (socket != null) {
        socket.writeln(line);
      } else {
        _process?.stdin.writeln(line);
      }
    } catch (error) {
      _onLog?.call('写入插件失败：$error', error: true);
    }
  }
}
