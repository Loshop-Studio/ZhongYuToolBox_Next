import 'package:flutter/material.dart';

import 'js_node_spec.dart';
import 'tb_composites.dart';
import 'tb_generated_factory.dart';

/// 一次插件页面渲染所需的宿主侧状态。
///
/// 宿主拥有输入框的 [TextEditingController] 等“瞬态 UI 状态”，
/// JS 只拥有语义状态；这样重渲染时输入内容、滚动位置都不会丢。
class JsRenderContext {
  JsRenderContext({
    required this.onEvent,
    Map<String, TextEditingController>? controllers,
  }) : controllers = controllers ?? <String, TextEditingController>{};

  final void Function(String node, String event, List<Object?> args) onEvent;
  final Map<String, TextEditingController> controllers;

  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    controllers.clear();
  }
}

/// 把一棵 JS 节点树物化成 Flutter Widget 树。
///
/// `theme` 用来解析语义色（`primary` / `surfaceVariant` 等）和
/// MD3 文字角色（`headlineSmall` / `titleMedium` 等），这样插件
/// 写的是“语义”，而不是把某套配色写死。
Widget buildJsNode(
  JsNodeSpec node,
  JsRenderContext context, {
  String path = '',
  ThemeData? theme,
}) {
  return _buildNode(node, context, theme ?? ThemeData.light(), path);
}

Widget _buildNode(
  JsNodeSpec node,
  JsRenderContext context,
  ThemeData theme,
  String path,
) {
  final key = node.id != null
      ? ValueKey<String>('tb:${node.id}')
      : node.key != null
      ? ValueKey<String>(node.key!)
      : null;

  Widget childAt(int index) => _buildNode(
    node.children[index],
    context,
    theme,
    '$path/${node.children[index].key ?? index}',
  );

  Widget? firstChild() => node.children.isEmpty ? null : childAt(0);

  Widget padded(Widget child) {
    final insets = _asInsets(node.props['padding']);
    if (insets == null) return child;
    return Padding(padding: insets, child: child);
  }

  switch (node.type) {
    case 'Scaffold':
      final title = _asString(node.props['title']);
      final appBarSpec = JsNodeSpec.tryParse(node.props['appBar']);
      final bottom = node.children.length > 1 ? childAt(1) : null;
      final fab = node.children.length > 2 ? childAt(2) : null;
      Widget? appBar;
      if (appBarSpec != null) {
        appBar = _buildNode(appBarSpec, context, theme, '$path/appbar');
      } else if (title != null) {
        appBar = AppBar(
          title: Text(title),
          automaticallyImplyLeading: _asBool(
            node.props['backButton'],
            fallback: true,
          ),
        );
      }
      return Scaffold(
        key: key,
        backgroundColor: _asColor(node.props['background'], theme),
        appBar: appBar as PreferredSizeWidget?,
        body: firstChild() ?? const SizedBox.shrink(),
        bottomNavigationBar: bottom,
        floatingActionButton: fab,
      );

    case 'AppBar':
      return AppBar(
        key: key,
        title: Text(_asString(node.props['title']) ?? ''),
        automaticallyImplyLeading: _asBool(
          node.props['backButton'],
          fallback: true,
        ),
        actions: _buildChildren(node, context, theme, '$path/actions'),
      );

    case 'Text':
      final role = _asString(node.props['role']);
      final base = role == null ? null : _textStyleFor(role, theme);
      final overrides = <Object?>[
        node.props['fontSize'],
        node.props['fontWeight'],
        node.props['color'],
        node.props['lineHeight'],
        node.props['letterSpacing'],
      ].any((value) => value != null);
      TextStyle? style;
      if (base != null || overrides) {
        style = (base ?? const TextStyle()).copyWith(
          fontSize: _asDouble(node.props['fontSize']),
          fontWeight: _asFontWeight(node.props['fontWeight']),
          color: _asColor(node.props['color'], theme),
          height: _asDouble(node.props['lineHeight']),
          letterSpacing: _asDouble(node.props['letterSpacing']),
        );
      }
      return Text(
        key: key,
        _asString(node.props['text']) ?? '',
        style: style,
        textAlign: _asTextAlign(node.props['textAlign']),
        maxLines: _asInt(node.props['maxLines']),
        overflow: _asOverflow(node.props['overflow']),
      );

    case 'Column':
      return padded(
        Column(
          key: key,
          mainAxisAlignment: _asMainAxisAlignment(
            node.props['mainAxisAlignment'] ?? node.props['justify'],
          ),
          crossAxisAlignment: _asCrossAxisAlignment(
            node.props['crossAxisAlignment'] ?? node.props['align'],
          ),
          mainAxisSize: _asMainAxisSize(node.props['mainAxisSize']),
          children: _withGap(
            _buildChildren(node, context, theme, path),
            _asDouble(node.props['gap']),
            vertical: true,
          ),
        ),
      );

    case 'Row':
      return padded(
        Row(
          key: key,
          mainAxisAlignment: _asMainAxisAlignment(
            node.props['mainAxisAlignment'] ?? node.props['justify'],
          ),
          crossAxisAlignment: _asCrossAxisAlignment(
            node.props['crossAxisAlignment'] ?? node.props['align'],
          ),
          mainAxisSize: _asMainAxisSize(node.props['mainAxisSize']),
          children: _withGap(
            _buildChildren(node, context, theme, path),
            _asDouble(node.props['gap']),
            vertical: false,
          ),
        ),
      );

    case 'Center':
      return Center(key: key, child: firstChild());

    case 'Padding':
      return Padding(
        key: key,
        padding: _asInsets(node.props['padding']) ?? EdgeInsets.zero,
        child: firstChild() ?? const SizedBox.shrink(),
      );

    case 'SizedBox':
      return SizedBox(
        key: key,
        width: _asDouble(node.props['width']),
        height: _asDouble(node.props['height']),
        child: firstChild(),
      );

    case 'Divider':
      return Divider(
        key: key,
        height: _asDouble(node.props['height']) ?? 16,
        thickness: _asDouble(node.props['thickness']),
        color: _asColor(node.props['color'], theme),
      );

    case 'Card':
      final child = firstChild() ?? const SizedBox.shrink();
      final padding =
          _asInsets(node.props['padding']) ?? const EdgeInsets.all(12);
      return switch (_asString(node.props['variant'])) {
        'filled' => Card.filled(
          key: key,
          margin: _asInsets(node.props['margin']) ?? const EdgeInsets.all(8),
          child: Padding(padding: padding, child: child),
        ),
        'outlined' => Card.outlined(
          key: key,
          margin: _asInsets(node.props['margin']) ?? const EdgeInsets.all(8),
          child: Padding(padding: padding, child: child),
        ),
        _ => Card(
          key: key,
          margin: _asInsets(node.props['margin']) ?? const EdgeInsets.all(8),
          color: _asColor(node.props['color'], theme),
          child: Padding(padding: padding, child: child),
        ),
      };

    case 'GestureDetector':
      return GestureDetector(
        key: key,
        onTap: _voidEvent(node, context, 'onTap'),
        onLongPress: _voidEvent(node, context, 'onLongPress'),
        child: firstChild() ?? const SizedBox.shrink(),
      );

    case 'ClipRRect':
      return ClipRRect(
        key: key,
        borderRadius:
            _asRadius(node.props['borderRadius']) ?? BorderRadius.zero,
        child: firstChild() ?? const SizedBox.shrink(),
      );

    case 'Container':
      return Container(
        key: key,
        width: _asDouble(node.props['width']),
        height: _asDouble(node.props['height']),
        constraints: _asDouble(node.props['maxWidth']) == null
            ? null
            : BoxConstraints(maxWidth: _asDouble(node.props['maxWidth'])!),
        padding: _asInsets(node.props['padding']),
        margin: _asInsets(node.props['margin']),
        alignment: _asAlignment(node.props['alignment']),
        decoration: _decoration(node.props, theme),
        child: firstChild(),
      );

    case 'AnimatedContainer':
      return AnimatedContainer(
        key: key,
        duration: Duration(milliseconds: _asInt(node.props['duration']) ?? 220),
        curve: _asCurve(node.props['curve']),
        width: _asDouble(node.props['width']),
        height: _asDouble(node.props['height']),
        padding: _asInsets(node.props['padding']),
        decoration: _decoration(node.props, theme),
        child: firstChild(),
      );

    case 'Opacity':
      return Opacity(
        key: key,
        opacity: _asDouble(node.props['opacity']) ?? 1,
        child: firstChild() ?? const SizedBox.shrink(),
      );

    case 'ListView':
      return ListView(
        key: key,
        padding: _asInsets(node.props['padding']),
        scrollDirection: _asAxis(node.props['axis']),
        shrinkWrap: _asBool(node.props['shrinkWrap']),
        children: _buildChildren(node, context, theme, path),
      );

    case 'Wrap':
      return padded(
        Wrap(
          key: key,
          spacing: _asDouble(node.props['spacing']) ?? 8,
          runSpacing: _asDouble(node.props['runSpacing']) ?? 8,
          alignment: _asWrapAlignment(node.props['alignment']),
          children: _buildChildren(node, context, theme, path),
        ),
      );

    case 'Stack':
      return padded(
        Stack(
          key: key,
          alignment: _asAlignment(node.props['alignment']) ?? Alignment.topLeft,
          children: _buildChildren(node, context, theme, path),
        ),
      );

    case 'Expanded':
      return Expanded(
        key: key,
        flex: _asInt(node.props['flex']) ?? 1,
        child: firstChild() ?? const SizedBox.shrink(),
      );

    case 'Flexible':
      return Flexible(
        key: key,
        flex: _asInt(node.props['flex']) ?? 1,
        child: firstChild() ?? const SizedBox.shrink(),
      );

    case 'Spacer':
      return const Spacer();

    case 'SafeArea':
      return SafeArea(key: key, child: firstChild() ?? const SizedBox.shrink());

    case 'Icon':
      return Icon(
        key: key,
        _iconByName(_asString(node.props['name']) ?? ''),
        size: _asDouble(node.props['size']),
        color: _asColor(node.props['color'], theme),
      );

    case 'IconButton':
      final onPressed = _asBool(node.props['disabled'])
          ? null
          : _voidEvent(node, context, 'onPress');
      final icon = Icon(_iconByName(_asString(node.props['icon']) ?? ''));
      if (_asBool(node.props['filled'])) {
        return IconButton.filled(
          key: key,
          onPressed: onPressed,
          icon: icon,
          tooltip: _asString(node.props['tooltip']),
        );
      }
      return IconButton(
        key: key,
        onPressed: onPressed,
        icon: icon,
        tooltip: _asString(node.props['tooltip']),
      );

    case 'Badge':
      return Badge(
        key: key,
        label: Text(_asString(node.props['label']) ?? ''),
        isLabelVisible: _asBool(node.props['visible'], fallback: true),
        child: firstChild(),
      );

    case 'Tooltip':
      return Tooltip(
        key: key,
        message: _asString(node.props['message']) ?? '',
        child: firstChild() ?? const SizedBox.shrink(),
      );

    case 'Chip':
      final label = Text(_asString(node.props['label']) ?? '');
      final onPressed = _voidEvent(node, context, 'onPress');
      final avatarName = _asString(node.props['icon']);
      final avatar = avatarName == null
          ? null
          : Icon(_iconByName(avatarName), size: 18);
      if (onPressed != null) {
        return ActionChip(
          key: key,
          label: label,
          avatar: avatar,
          onPressed: onPressed,
        );
      }
      return Chip(key: key, label: label, avatar: avatar);

    case 'Image':
      final url = _asString(node.props['url']) ?? '';
      return Image.network(
        url,
        key: key,
        width: _asDouble(node.props['width']),
        height: _asDouble(node.props['height']),
        fit: _asBoxFit(node.props['fit']),
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
      );

    case 'FilledButton':
    case 'ElevatedButton':
    case 'TextButton':
    case 'OutlinedButton':
      final disabled = _asBool(node.props['disabled']);
      final onPressed = disabled ? null : _voidEvent(node, context, 'onPress');
      final label = _asString(node.props['label']);
      final child = node.children.isEmpty ? Text(label ?? '') : childAt(0);
      final tonal = _asString(node.props['variant']) == 'tonal';
      return switch (node.type) {
        'FilledButton' when tonal => FilledButton.tonal(
          key: key,
          onPressed: onPressed,
          child: child,
        ),
        'FilledButton' => FilledButton(
          key: key,
          onPressed: onPressed,
          child: child,
        ),
        'ElevatedButton' => ElevatedButton(
          key: key,
          onPressed: onPressed,
          child: child,
        ),
        'OutlinedButton' => OutlinedButton(
          key: key,
          onPressed: onPressed,
          child: child,
        ),
        _ => TextButton(key: key, onPressed: onPressed, child: child),
      };

    case 'FloatingActionButton':
      final onPressed = _voidEvent(node, context, 'onPress');
      final icon = Icon(_iconByName(_asString(node.props['icon']) ?? 'add'));
      final label = _asString(node.props['label']);
      if (label != null && label.isNotEmpty) {
        return FloatingActionButton.extended(
          key: key,
          onPressed: onPressed,
          icon: icon,
          label: Text(label),
        );
      }
      return FloatingActionButton(key: key, onPressed: onPressed, child: icon);

    case 'ListTile':
      final leading = _asString(node.props['leading']);
      final trailing = _asString(node.props['trailing']);
      final trailingIcon = _asString(node.props['trailingIcon']);
      return ListTile(
        key: key,
        dense: _asBool(node.props['dense']),
        leading: leading == null ? null : Icon(_iconByName(leading)),
        title: Text(_asString(node.props['title']) ?? ''),
        subtitle: _asString(node.props['subtitle']) == null
            ? null
            : Text(_asString(node.props['subtitle'])!),
        trailing: node.children.isNotEmpty
            ? childAt(0)
            : trailing != null
            ? Text(trailing)
            : trailingIcon == null
            ? null
            : Icon(_iconByName(trailingIcon)),
        onTap: _voidEvent(node, context, 'onPress'),
        contentPadding: _asInsets(node.props['padding']),
      );

    case 'SegmentedButton':
      final options = node.props['options'];
      final labels = options is List
          ? options.map((item) => item.toString()).toList(growable: false)
          : const <String>[];
      final selected = _asInt(node.props['selected']) ?? 0;
      final onSelect = node.id != null && node.props['onSelect'] == true;
      return SegmentedButton<int>(
        key: key,
        segments: <ButtonSegment<int>>[
          for (var i = 0; i < labels.length; i += 1)
            ButtonSegment<int>(value: i, label: Text(labels[i])),
        ],
        selected: <int>{selected.clamp(0, labels.length - 1)},
        showSelectedIcon: false,
        onSelectionChanged: onSelect == false
            ? null
            : (values) =>
                  context.onEvent(node.id!, 'select', <Object?>[values.first]),
      );

    case 'NavigationBar':
      final raw = node.props['destinations'];
      final items = raw is List ? raw : const <Object?>[];
      final selected = _asInt(node.props['selected']) ?? 0;
      final onSelect = node.id != null && node.props['onSelect'] == true;
      return NavigationBar(
        key: key,
        selectedIndex: selected.clamp(0, items.isEmpty ? 0 : items.length - 1),
        onDestinationSelected: onSelect == false
            ? null
            : (index) => context.onEvent(node.id!, 'select', <Object?>[index]),
        destinations: <Widget>[
          for (final item in items)
            NavigationDestination(
              icon: Icon(
                _iconByName(
                  item is Map ? (item['icon']?.toString() ?? '') : '',
                ),
              ),
              label: item is Map ? (item['label']?.toString() ?? '') : '',
            ),
        ],
      );

    case 'LinearProgressIndicator':
      return LinearProgressIndicator(
        key: key,
        value: _asDouble(node.props['value']),
        color: _asColor(node.props['color'], theme),
        backgroundColor: _asColor(node.props['trackColor'], theme),
        minHeight: _asDouble(node.props['height']),
      );

    case 'CircularProgressIndicator':
      final size = _asDouble(node.props['size']) ?? 24;
      return SizedBox(
        key: key,
        width: size,
        height: size,
        child: CircularProgressIndicator(
          strokeWidth: _asDouble(node.props['strokeWidth']) ?? 2.5,
          color: _asColor(node.props['color'], theme),
        ),
      );

    case 'Slider':
      final onChanged = node.id != null && node.props['onChange'] == true;
      return Slider(
        key: key,
        value: _asDouble(node.props['value']) ?? 0,
        min: _asDouble(node.props['min']) ?? 0,
        max: _asDouble(node.props['max']) ?? 1,
        onChanged: onChanged == false
            ? null
            : (value) => context.onEvent(node.id!, 'change', <Object?>[value]),
      );

    case 'Switch':
      return Switch(
        key: key,
        value: _asBool(node.props['value']),
        onChanged: _boolEvent(node, context, 'onChange'),
      );

    case 'TextField':
      final fieldKey = '$path#${node.key ?? 'field'}';
      final controller = context.controllers.putIfAbsent(
        fieldKey,
        () => TextEditingController(text: _asString(node.props['value']) ?? ''),
      );
      return TextField(
        key: key,
        controller: controller,
        enabled: _asBool(node.props['enabled'], fallback: true),
        obscureText: _asBool(node.props['obscure']),
        maxLines: _asInt(node.props['maxLines']) ?? 1,
        keyboardType: switch (_asString(node.props['keyboard'])) {
          'number' => TextInputType.number,
          'phone' => TextInputType.phone,
          'email' => TextInputType.emailAddress,
          _ => TextInputType.text,
        },
        decoration: InputDecoration(
          labelText: _asString(node.props['label']),
          hintText: _asString(node.props['hint']),
          prefixIcon: _asString(node.props['prefixIcon']) == null
              ? null
              : Icon(_iconByName(_asString(node.props['prefixIcon'])!)),
          border: const OutlineInputBorder(),
        ),
        onChanged: _stringEvent(node, context, 'onChange'),
        onSubmitted: _stringEvent(node, context, 'onSubmit'),
      );

    case 'BoardView':
      return TbBoardView(url: _asString(node.props['url']) ?? '');

    case 'VideoPlayer':
      return TbVideoPlayer(
        url: _asString(node.props['url']) ?? '',
        autoPlay: _asBool(node.props['autoPlay']),
        loop: _asBool(node.props['loop']),
      );

    case 'HtmlView':
      return TbHtmlView(
        html: _asString(node.props['html']) ?? '',
        baseUrl: _asString(node.props['baseUrl']),
      );

    case 'BoardEditor':
      return const TbCompositePlaceholder(label: '画板编辑器');

    case 'PdfView':
      return TbPdfView(url: _asString(node.props['url']) ?? '');

    case 'PptxView':
      return TbPptxView(url: _asString(node.props['url']) ?? '');

    case 'WebView':
      return TbWebView(url: _asString(node.props['url']) ?? '');

    case 'NoteView':
      return TbNoteView(
        fileId: _asString(node.props['fileId']) ?? '',
        fileName: _asString(node.props['fileName']) ?? '',
      );

    default:
      final generated = buildGeneratedTbWidget(node.type, node.props, <Widget>[
        for (var i = 0; i < node.children.length; i += 1) childAt(i),
      ], theme);
      if (generated != null) return KeyedSubtree(key: key, child: generated);
      debugPrint('[TbPlugin] 未知组件 type=${node.type}');
      return _UnknownNode(type: node.type, key: key);
  }

  // 让 analyzer 知道上面所有分支都会返回。
  // ignore: dead_code
  return SizedBox(key: key);
}

List<Widget> _buildChildren(
  JsNodeSpec node,
  JsRenderContext context,
  ThemeData theme,
  String path,
) {
  final widgets = <Widget>[];
  for (var i = 0; i < node.children.length; i += 1) {
    final child = node.children[i];
    widgets.add(_buildNode(child, context, theme, '$path/${child.key ?? i}'));
  }
  return widgets;
}

/// Column/Row 的 `gap`：在子节点之间插入固定间距。
List<Widget> _withGap(
  List<Widget> children,
  double? gap, {
  required bool vertical,
}) {
  if (gap == null || gap <= 0 || children.length < 2) return children;
  final result = <Widget>[];
  for (var i = 0; i < children.length; i += 1) {
    if (i > 0) {
      result.add(vertical ? SizedBox(height: gap) : SizedBox(width: gap));
    }
    result.add(children[i]);
  }
  return result;
}

VoidCallback? _voidEvent(
  JsNodeSpec node,
  JsRenderContext context,
  String prop,
) {
  if (node.id == null || node.props[prop] != true) return null;
  return () => context.onEvent(node.id!, _eventName(prop), const <Object?>[]);
}

ValueChanged<String>? _stringEvent(
  JsNodeSpec node,
  JsRenderContext context,
  String prop,
) {
  if (node.id == null || node.props[prop] != true) return null;
  return (value) =>
      context.onEvent(node.id!, _eventName(prop), <Object?>[value]);
}

ValueChanged<bool>? _boolEvent(
  JsNodeSpec node,
  JsRenderContext context,
  String prop,
) {
  if (node.id == null || node.props[prop] != true) return null;
  return (value) =>
      context.onEvent(node.id!, _eventName(prop), <Object?>[value]);
}

String? _asString(Object? value) => value?.toString();

double? _asDouble(Object? value) => value is num ? value.toDouble() : null;

int? _asInt(Object? value) => value is num ? value.toInt() : null;

bool _asBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value == 'true' || value == '1';
  return fallback;
}

/// 支持语义色名和直接颜色值。
///
/// 语义色让插件跟随宿主的 MD3 主题（包括深色模式和动态取色），
/// 而不是把 `#6750A4` 写死在插件里。
Color? _asColor(Object? value, ThemeData theme) {
  final scheme = theme.colorScheme;
  if (value is String) {
    final semantic = switch (value) {
      'primary' => scheme.primary,
      'onPrimary' => scheme.onPrimary,
      'primaryContainer' => scheme.primaryContainer,
      'onPrimaryContainer' => scheme.onPrimaryContainer,
      'secondary' => scheme.secondary,
      'secondaryContainer' => scheme.secondaryContainer,
      'onSecondaryContainer' => scheme.onSecondaryContainer,
      'tertiary' => scheme.tertiary,
      'tertiaryContainer' => scheme.tertiaryContainer,
      'onTertiaryContainer' => scheme.onTertiaryContainer,
      'surface' => scheme.surface,
      'onSurface' => scheme.onSurface,
      'surfaceContainerHighest' => scheme.surfaceContainerHighest,
      'onSurfaceVariant' => scheme.onSurfaceVariant,
      'outline' => scheme.outline,
      'outlineVariant' => scheme.outlineVariant,
      'error' => scheme.error,
      'onError' => scheme.onError,
      'inverseSurface' => scheme.inverseSurface,
      'onInverseSurface' => scheme.onInverseSurface,
      'shadow' => scheme.shadow,
      _ => null,
    };
    if (semantic != null) return semantic;
  }
  if (value is num) return Color(value.toInt());
  if (value is! String) return null;
  var text = value.trim();
  if (text.startsWith('#')) text = text.substring(1);
  if (text.length == 6) text = 'FF$text';
  if (text.length != 8) return null;
  final parsed = int.tryParse(text, radix: 16);
  return parsed == null ? null : Color(parsed);
}

TextStyle? _textStyleFor(String role, ThemeData theme) {
  final textTheme = theme.textTheme;
  return switch (role) {
    'displayLarge' => textTheme.displayLarge,
    'displayMedium' => textTheme.displayMedium,
    'displaySmall' => textTheme.displaySmall,
    'headlineLarge' => textTheme.headlineLarge,
    'headlineMedium' => textTheme.headlineMedium,
    'headlineSmall' => textTheme.headlineSmall,
    'titleLarge' => textTheme.titleLarge,
    'titleMedium' => textTheme.titleMedium,
    'titleSmall' => textTheme.titleSmall,
    'bodyLarge' => textTheme.bodyLarge,
    'bodyMedium' => textTheme.bodyMedium,
    'bodySmall' => textTheme.bodySmall,
    'labelLarge' => textTheme.labelLarge,
    'labelMedium' => textTheme.labelMedium,
    'labelSmall' => textTheme.labelSmall,
    _ => null,
  };
}

EdgeInsets? _asInsets(Object? value) {
  if (value is num) return EdgeInsets.all(value.toDouble());
  if (value is List) {
    final values = value
        .whereType<num>()
        .map((number) => number.toDouble())
        .toList(growable: false);
    return switch (values.length) {
      1 => EdgeInsets.all(values[0]),
      2 => EdgeInsets.symmetric(horizontal: values[0], vertical: values[1]),
      4 => EdgeInsets.fromLTRB(values[0], values[1], values[2], values[3]),
      _ => null,
    };
  }
  return null;
}

BorderRadius? _asRadius(Object? value) {
  if (value is num) return BorderRadius.circular(value.toDouble());
  if (value is List) {
    final values = value
        .whereType<num>()
        .map((number) => number.toDouble())
        .toList(growable: false);
    if (values.length == 4) {
      return BorderRadius.only(
        topLeft: Radius.circular(values[0]),
        topRight: Radius.circular(values[1]),
        bottomRight: Radius.circular(values[2]),
        bottomLeft: Radius.circular(values[3]),
      );
    }
  }
  return null;
}

BoxDecoration? _decoration(Map<String, Object?> props, ThemeData theme) {
  final color = _asColor(props['color'], theme);
  final gradient = _asGradient(props['gradient'], theme);
  final radius = _asRadius(props['borderRadius']);
  final borderColor = _asColor(props['borderColor'], theme);
  final shadows = _asShadows(props['shadow'], theme);
  if (color == null &&
      gradient == null &&
      radius == null &&
      borderColor == null &&
      shadows == null) {
    return null;
  }
  return BoxDecoration(
    color: gradient == null ? color : null,
    gradient: gradient,
    borderRadius: radius,
    border: borderColor == null
        ? null
        : Border.all(
            color: borderColor,
            width: _asDouble(props['borderWidth']) ?? 1,
          ),
    boxShadow: shadows,
  );
}

LinearGradient? _asGradient(Object? value, ThemeData theme) {
  if (value is! Map) return null;
  final rawColors = value['colors'];
  if (rawColors is! List) return null;
  final colors = <Color>[];
  for (final item in rawColors) {
    final color = _asColor(item, theme);
    if (color != null) colors.add(color);
  }
  if (colors.length < 2) return null;
  return LinearGradient(
    colors: colors,
    begin: _asAlignment(value['begin']) ?? Alignment.topLeft,
    end: _asAlignment(value['end']) ?? Alignment.bottomRight,
  );
}

List<BoxShadow>? _asShadows(Object? value, ThemeData theme) {
  if (value is! List) return null;
  final shadows = <BoxShadow>[];
  for (final item in value) {
    if (item is! Map) continue;
    shadows.add(
      BoxShadow(
        color: _asColor(item['color'], theme) ?? Colors.black26,
        blurRadius: _asDouble(item['blur']) ?? 12,
        offset: Offset(_asDouble(item['dx']) ?? 0, _asDouble(item['dy']) ?? 6),
      ),
    );
  }
  return shadows.isEmpty ? null : shadows;
}

Curve _asCurve(Object? value) => switch (_asString(value)) {
  'easeIn' => Curves.easeIn,
  'easeOut' => Curves.easeOut,
  'easeInOut' => Curves.easeInOut,
  'bounceOut' => Curves.bounceOut,
  _ => Curves.easeInOut,
};

MainAxisAlignment _asMainAxisAlignment(Object? value) =>
    switch (_asString(value)) {
      'center' => MainAxisAlignment.center,
      'end' => MainAxisAlignment.end,
      'spaceBetween' => MainAxisAlignment.spaceBetween,
      'spaceAround' => MainAxisAlignment.spaceAround,
      'spaceEvenly' => MainAxisAlignment.spaceEvenly,
      _ => MainAxisAlignment.start,
    };

CrossAxisAlignment _asCrossAxisAlignment(Object? value) =>
    switch (_asString(value)) {
      'center' => CrossAxisAlignment.center,
      'end' => CrossAxisAlignment.end,
      'stretch' => CrossAxisAlignment.stretch,
      'baseline' => CrossAxisAlignment.baseline,
      _ => CrossAxisAlignment.start,
    };

MainAxisSize _asMainAxisSize(Object? value) =>
    _asString(value) == 'min' ? MainAxisSize.min : MainAxisSize.max;

Axis _asAxis(Object? value) =>
    _asString(value) == 'horizontal' ? Axis.horizontal : Axis.vertical;

WrapAlignment _asWrapAlignment(Object? value) => switch (_asString(value)) {
  'center' => WrapAlignment.center,
  'end' => WrapAlignment.end,
  'spaceBetween' => WrapAlignment.spaceBetween,
  'spaceAround' => WrapAlignment.spaceAround,
  'spaceEvenly' => WrapAlignment.spaceEvenly,
  _ => WrapAlignment.start,
};

Alignment? _asAlignment(Object? value) => switch (_asString(value)) {
  'topLeft' => Alignment.topLeft,
  'topCenter' => Alignment.topCenter,
  'topRight' => Alignment.topRight,
  'centerLeft' => Alignment.centerLeft,
  'center' => Alignment.center,
  'centerRight' => Alignment.centerRight,
  'bottomLeft' => Alignment.bottomLeft,
  'bottomCenter' => Alignment.bottomCenter,
  'bottomRight' => Alignment.bottomRight,
  _ => null,
};

TextAlign? _asTextAlign(Object? value) => switch (_asString(value)) {
  'center' => TextAlign.center,
  'right' || 'end' => TextAlign.right,
  'left' || 'start' => TextAlign.left,
  'justify' => TextAlign.justify,
  _ => null,
};

TextOverflow? _asOverflow(Object? value) => switch (_asString(value)) {
  'ellipsis' => TextOverflow.ellipsis,
  'fade' => TextOverflow.fade,
  'clip' => TextOverflow.clip,
  'visible' => TextOverflow.visible,
  _ => null,
};

FontWeight? _asFontWeight(Object? value) => switch (_asString(value)) {
  'bold' || 'w700' => FontWeight.w700,
  'w600' || 'semibold' => FontWeight.w600,
  'w500' || 'medium' => FontWeight.w500,
  'w400' || 'normal' => FontWeight.w400,
  'w300' || 'light' => FontWeight.w300,
  'w800' => FontWeight.w800,
  'w900' => FontWeight.w900,
  _ => null,
};

BoxFit? _asBoxFit(Object? value) => switch (_asString(value)) {
  'cover' => BoxFit.cover,
  'contain' => BoxFit.contain,
  'fill' => BoxFit.fill,
  'fitWidth' => BoxFit.fitWidth,
  'fitHeight' => BoxFit.fitHeight,
  'none' => BoxFit.none,
  'scaleDown' => BoxFit.scaleDown,
  _ => null,
};

const Map<String, IconData> _icons = <String, IconData>{
  'add': Icons.add,
  'add_circle': Icons.add_circle_outline,
  'article': Icons.article_outlined,
  'book': Icons.book_outlined,
  'build': Icons.build_outlined,
  'camera': Icons.camera_alt_outlined,
  'check': Icons.check,
  'check_circle': Icons.check_circle_outline,
  'chevron_right': Icons.chevron_right,
  'close': Icons.close,
  'cloud': Icons.cloud_outlined,
  'code': Icons.code,
  'delete': Icons.delete_outline,
  'download': Icons.download_outlined,
  'edit': Icons.edit_outlined,
  'error': Icons.error_outline,
  'explore': Icons.explore_outlined,
  'extension': Icons.extension_outlined,
  'fact_check': Icons.fact_check_outlined,
  'file': Icons.insert_drive_file_outlined,
  'folder': Icons.folder_outlined,
  'forum': Icons.forum_outlined,
  'grid_view': Icons.grid_view,
  'home': Icons.home_outlined,
  'image': Icons.image_outlined,
  'info': Icons.info_outline,
  'install': Icons.system_update_alt,
  'link': Icons.link,
  'list': Icons.list,
  'more_vert': Icons.more_vert,
  'note': Icons.sticky_note_2_outlined,
  'notifications': Icons.notifications_outlined,
  'open_in_new': Icons.open_in_new,
  'palette': Icons.palette_outlined,
  'person': Icons.person_outline,
  'refresh': Icons.refresh,
  'school': Icons.school_outlined,
  'search': Icons.search,
  'send': Icons.send,
  'settings': Icons.settings_outlined,
  'share': Icons.share_outlined,
  'star': Icons.star_outline,
  'tune': Icons.tune,
  'update': Icons.update,
  'upload': Icons.upload_outlined,
  'verified': Icons.verified_outlined,
  'web': Icons.public,
};

IconData _iconByName(String name) => _icons[name] ?? Icons.extension_outlined;

class _UnknownNode extends StatelessWidget {
  const _UnknownNode({required this.type, super.key});

  final String type;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '未知组件：$type',
        style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
      ),
    );
  }
}

String _eventName(String prop) => switch (prop) {
  'onPress' || 'onTap' => 'press',
  'onLongPress' => 'longPress',
  'onSecondaryTap' => 'secondaryTap',
  'onChange' => 'change',
  'onSubmit' => 'submit',
  'onSelect' => 'select',
  _ =>
    prop.startsWith('on')
        ? prop.substring(2, 3).toLowerCase() + prop.substring(3)
        : prop,
};
