import 'package:flutter/foundation.dart';

/// 插件侧 `render()` 产出的一棵声明式节点树。
///
/// 协议刻意保持“纯数据”：Flutter Widget 是不可变的，也不能跨 isolate
/// 传递，所以 JS 侧永远只发描述，宿主负责把它物化成真正的 Widget。
@immutable
class JsNodeSpec {
  const JsNodeSpec({
    this.id,
    required this.type,
    this.key,
    this.props = const <String, Object?>{},
    this.children = const <JsNodeSpec>[],
  });

  /// 宿主侧稳定节点 id（来自 Go SDK）。
  final String? id;

  /// 组件名，例如 `Column` / `Text` / `FilledButton`。
  final String type;

  /// 同一父节点下用于保持 Element/State 身份的稳定键。
  final String? key;

  /// 扁平属性表；值为 `{"$fn": "h3"}` 时表示一个事件处理器。
  final Map<String, Object?> props;

  final List<JsNodeSpec> children;

  static JsNodeSpec? tryParse(Object? value) {
    if (value is! Map) return null;
    final type = (value['type'] ?? '').toString().trim();
    if (type.isEmpty) return null;

    final props = <String, Object?>{};
    final rawProps = value['props'];
    if (rawProps is Map) {
      rawProps.forEach((Object? key, Object? item) {
        if (key != null) props[key.toString()] = item;
      });
    }

    final children = <JsNodeSpec>[];
    final rawChildren = value['children'];
    if (rawChildren is List) {
      for (final item in rawChildren) {
        final child = tryParse(item);
        if (child != null) children.add(child);
      }
    }

    final rawKey = value['key'];
    final key = rawKey?.toString();
    final rawId = value['id'];

    return JsNodeSpec(
      id: rawId?.toString(),
      type: type,
      key: key == null || key.isEmpty ? null : key,
      props: props,
      children: children,
    );
  }

  /// 递归收集所有文本，测试和可访问性检查用。
  Iterable<String> collectText() sync* {
    final text = props['text'];
    if (text is String && text.isNotEmpty) yield text;
    final label = props['label'];
    if (label is String && label.isNotEmpty) yield label;
    for (final child in children) {
      yield* child.collectText();
    }
  }

  /// 找出某个 prop 上的事件 handler id。
  String? handlerFor(String prop) {
    final value = props[prop];
    if (value is Map) {
      final id = value[r'$fn'];
      if (id is String && id.isNotEmpty) return id;
    }
    return null;
  }

  /// 深度优先找到第一个满足条件的节点。
  JsNodeSpec? firstWhere(bool Function(JsNodeSpec node) test) {
    if (test(this)) return this;
    for (final child in children) {
      final found = child.firstWhere(test);
      if (found != null) return found;
    }
    return null;
  }
}
