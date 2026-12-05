import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';

/// 插件可挂载的宿主位置。
abstract final class PluginPositions {
  static const String homepageMenu = 'Homepage:Menu';
  static const String homepageUserCard = 'Homepage:UserCard';
  static const String notePlusBtn = 'Note:PlusBtn';
  static const String noteDetail = 'Note:Detail';
  static const String galleryAdd = 'Gallery:Add';
  static const String galleryDetail = 'Gallery:Detail';
  static const String exerciseHome = 'Exercise:Home';
  static const String exerciseDetail = 'Exercise:Detail';
  static const String studyHome = 'Study:Home';
  static const String columnDetail = 'Column:Detail';
  static const String columnAttachmentDetail = 'Column:AttachmentDetail';
  static const String askPlusBtn = 'Ask:PlusBtn';
  static const String askDetail = 'Ask:Detail';

  static const Set<String> all = {
    homepageMenu,
    homepageUserCard,
    notePlusBtn,
    noteDetail,
    galleryAdd,
    galleryDetail,
    exerciseHome,
    exerciseDetail,
    studyHome,
    columnDetail,
    columnAttachmentDetail,
    askPlusBtn,
    askDetail,
  };
}

/// 当前平台的二进制 key（与 manifest 的 `bin` 对应）。
String get currentPluginPlatform {
  if (Platform.isAndroid) {
    return switch (Abi.current()) {
      Abi.androidArm64 => 'arm64-v8a',
      Abi.androidArm => 'armeabi-v7a',
      Abi.androidX64 => 'x86_64',
      _ => 'arm64-v8a',
    };
  }
  if (Platform.isWindows) {
    return Abi.current() == Abi.windowsArm64
        ? 'windows-arm64'
        : 'windows-amd64';
  }
  if (Platform.isMacOS) {
    return Abi.current() == Abi.macosArm64 ? 'macos-arm64' : 'macos-x64';
  }
  if (Platform.isLinux) return 'linux-x64';
  return 'unknown';
}

/// `manifest.json`：只描述二进制，不再声明页面/按钮。
class PluginManifest {
  const PluginManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.bin,
    this.pages = const <PluginPageDefinition>[],
    this.actions = const <PluginActionDefinition>[],
    this.providers = const <PluginProviderDefinition>[],
    this.injections = const <PluginInjectionDefinition>[],
    this.permissions = const <String>[],
    this.description = '',
    this.author = '',
  });

  static const String runtimeGo = 'go';

  final String id;
  final String name;
  final String version;
  final String runtime = runtimeGo;
  final Map<String, String> bin;
  final List<PluginPageDefinition> pages;
  final List<PluginActionDefinition> actions;
  final List<PluginProviderDefinition> providers;
  final List<PluginInjectionDefinition> injections;
  final List<String> permissions;
  final String description;
  final String author;

  String? get localBinaryRelative => bin[currentPluginPlatform];

  factory PluginManifest.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final name = (json['name'] ?? '').toString().trim();
    final version = (json['version'] ?? '').toString().trim();
    final runtime = (json['runtime'] ?? '').toString().trim().toLowerCase();

    if (runtime.isEmpty) {
      if (json['bytecode'] != null) {
        throw const FormatException('旧版 EVC 插件不再兼容，请使用 Go 重写');
      }
      throw const FormatException('manifest 缺少 runtime，必须为 go');
    }
    if (runtime != runtimeGo) {
      throw FormatException('不支持的插件 runtime：$runtime（只支持 go）');
    }
    if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{1,79}$').hasMatch(id)) {
      throw const FormatException('插件 id 只能包含字母、数字、点、下划线和短横线（2-80 字符）');
    }
    if (name.isEmpty) throw const FormatException('插件 name 不能为空');
    if (version.isEmpty) throw const FormatException('插件 version 不能为空');

    final rawBin = json['bin'];
    if (rawBin is! Map || rawBin.isEmpty) {
      throw const FormatException('manifest 缺少 bin（平台 → 可执行文件）');
    }
    final bin = <String, String>{};
    rawBin.forEach((key, value) {
      final platform = key.toString().trim();
      final path = value.toString().trim();
      if (platform.isEmpty || path.isEmpty || !_isSafeRelativePath(path)) {
        throw FormatException('非法 bin 项：$platform → $path');
      }
      bin[platform] = path;
    });

    final pages = (json['pages'] is List)
        ? (json['pages'] as List)
              .whereType<Map>()
              .map(
                (item) => PluginPageDefinition.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <PluginPageDefinition>[];
    final actions = (json['actions'] is List)
        ? (json['actions'] as List)
              .whereType<Map>()
              .map(
                (item) => PluginActionDefinition.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <PluginActionDefinition>[];

    return PluginManifest(
      id: id,
      name: name,
      version: version,
      bin: bin,
      pages: pages,
      actions: actions,
      permissions: (json['permissions'] is List)
          ? (json['permissions'] as List).map((e) => e.toString()).toList()
          : const <String>[],
      description: (json['description'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
    );
  }

  PluginManifest withStatic(Map<String, dynamic> declared) {
    final pages = (declared['pages'] is List)
        ? (declared['pages'] as List)
              .whereType<Map>()
              .map(
                (item) => PluginPageDefinition.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <PluginPageDefinition>[];
    final actions = (declared['actions'] is List)
        ? (declared['actions'] as List)
              .whereType<Map>()
              .map(
                (item) => PluginActionDefinition.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <PluginActionDefinition>[];
    final providers = (declared['providers'] is List)
        ? (declared['providers'] as List)
              .whereType<Map>()
              .map(
                (item) => PluginProviderDefinition.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <PluginProviderDefinition>[];
    final injections = (declared['injections'] is List)
        ? (declared['injections'] as List)
              .whereType<Map>()
              .map(
                (item) => PluginInjectionDefinition.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <PluginInjectionDefinition>[];
    final permissions = (declared['permissions'] is List)
        ? (declared['permissions'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    for (final action in actions) {
      if (!PluginPositions.all.contains(action.posId)) {
        throw FormatException('未知 posId：${action.posId}');
      }
      if (!pages.any((page) => page.id == action.pageId)) {
        throw FormatException('action ${action.id} 指向不存在的 page');
      }
    }
    return PluginManifest(
      id: id,
      name: name,
      version: version,
      bin: bin,
      pages: pages,
      actions: actions,
      providers: providers,
      injections: injections,
      permissions: permissions,
      description: description,
      author: author,
    );
  }

  static bool _isSafeRelativePath(String value) {
    if (value.isEmpty || value.startsWith('/') || value.startsWith('\\')) {
      return false;
    }
    if (RegExp(r'^[a-zA-Z]:').hasMatch(value)) return false;
    final segments = value.replaceAll('\\', '/').split('/');
    return !segments.any((part) => part.isEmpty || part == '..');
  }
}

class PluginPageDefinition {
  const PluginPageDefinition({required this.id, required this.title});

  final String id;
  final String title;

  factory PluginPageDefinition.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,79}$').hasMatch(id)) {
      throw FormatException('无效 page id：$id');
    }
    return PluginPageDefinition(id: id, title: title.isEmpty ? id : title);
  }

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'title': title};
}

class PluginActionDefinition {
  const PluginActionDefinition({
    required this.id,
    required this.posId,
    required this.label,
    required this.pageId,
    this.icon = 'extension',
    this.order = 0,
    this.replacesNative = false,
  });

  final String id;
  final String posId;
  final String label;
  final String icon;
  final String pageId;
  final int order;
  final bool replacesNative;

  factory PluginActionDefinition.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final posId = (json['posId'] ?? '').toString().trim();
    final label = (json['label'] ?? '').toString().trim();
    final pageId = (json['pageId'] ?? '').toString().trim();
    if (id.isEmpty || posId.isEmpty || label.isEmpty || pageId.isEmpty) {
      throw const FormatException('action 缺少 id/posId/label/pageId');
    }
    return PluginActionDefinition(
      id: id,
      posId: posId,
      label: label,
      pageId: pageId,
      icon: (json['icon'] ?? 'extension').toString(),
      order: (json['order'] as num?)?.toInt() ?? 0,
      replacesNative: json['replacesNative'] == true,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'posId': posId,
    'label': label,
    'icon': icon,
    'pageId': pageId,
    'order': order,
    if (replacesNative) 'replacesNative': true,
  };
}

class PluginProviderDefinition {
  const PluginProviderDefinition({required this.id, required this.name});

  final String id;
  final String name;

  factory PluginProviderDefinition.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    if (id.isEmpty) throw const FormatException('provider 缺少 id');
    return PluginProviderDefinition(
      id: id,
      name: (json['name'] ?? id).toString(),
    );
  }
}

class PluginInjectionDefinition {
  const PluginInjectionDefinition({
    required this.id,
    required this.anchor,
    required this.pageId,
    this.route = '',
  });

  final String id;
  final String anchor;
  final String pageId;
  final String route;

  factory PluginInjectionDefinition.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final pageId = (json['pageId'] ?? '').toString().trim();
    if (id.isEmpty || pageId.isEmpty) {
      throw const FormatException('injection 缺少 id/pageId');
    }
    return PluginInjectionDefinition(
      id: id,
      anchor: (json['anchor'] ?? 'top').toString(),
      pageId: pageId,
      route: (json['route'] ?? '').toString(),
    );
  }
}

class RegisteredPluginProvider {
  const RegisteredPluginProvider({
    required this.plugin,
    required this.provider,
  });

  final InstalledPlugin plugin;
  final PluginProviderDefinition provider;

  String get value => '${plugin.manifest.id}:${provider.id}';
}

class InstalledPlugin {
  const InstalledPlugin({
    required this.manifest,
    required this.directoryPath,
    required this.enabled,
  });

  final PluginManifest manifest;
  final String directoryPath;
  final bool enabled;

  String? get binaryPath {
    final relative = manifest.localBinaryRelative;
    if (relative == null) return null;
    final separator = directoryPath.contains('\\') ? '\\' : '/';
    return '$directoryPath$separator'
        '${relative.replaceAll(RegExp(r'[\\/]+'), separator)}';
  }

  /// 原始 .zytbplugin 包，Android 上交给 PluginHost 解压执行。
  String get packagePath {
    final separator = directoryPath.contains('\\') ? '\\' : '/';
    return '$directoryPath${separator}package.zytbplugin';
  }

  InstalledPlugin copyWith({bool? enabled}) => InstalledPlugin(
    manifest: manifest,
    directoryPath: directoryPath,
    enabled: enabled ?? this.enabled,
  );
}

class RegisteredPluginAction {
  const RegisteredPluginAction({required this.plugin, required this.action});

  final InstalledPlugin plugin;
  final PluginActionDefinition action;

  String get value => '${plugin.manifest.id}:${action.id}';
}

IconData pluginIcon(String name) {
  return switch (name.trim().toLowerCase()) {
    'add' => Icons.add,
    'article' => Icons.article_outlined,
    'book' || 'menu_book' => Icons.menu_book_outlined,
    'build' => Icons.build_outlined,
    'camera' => Icons.camera_alt_outlined,
    'cloud' => Icons.cloud_outlined,
    'code' => Icons.code,
    'download' => Icons.download_outlined,
    'edit' => Icons.edit_outlined,
    'fact_check' => Icons.fact_check_outlined,
    'file' => Icons.insert_drive_file_outlined,
    'folder' => Icons.folder_outlined,
    'forum' => Icons.forum_outlined,
    'image' || 'photo' => Icons.image_outlined,
    'info' => Icons.info_outline,
    'link' => Icons.link,
    'note' => Icons.note_outlined,
    'open_in_new' => Icons.open_in_new,
    'person' => Icons.person_outline,
    'school' => Icons.school_outlined,
    'search' => Icons.search,
    'send' => Icons.send_outlined,
    'settings' => Icons.settings_outlined,
    'share' => Icons.share_outlined,
    'star' => Icons.star_outline,
    'upload' => Icons.upload_file_outlined,
    'web' => Icons.public,
    _ => Icons.extension_outlined,
  };
}
