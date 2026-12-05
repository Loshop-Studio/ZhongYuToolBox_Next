import 'package:flutter/material.dart';

import '../../core/plugins/runtime/plugin_runtime_page.dart';
import '../../core/plugins/plugin_feature.dart';
import '../../core/plugins/plugin_manager.dart';
import '../../core/plugins/plugin_models.dart';
import '../widgets/app_actions.dart';
import 'md3_expressive_icon_button.dart';

Future<void> openPluginAction(
  BuildContext context,
  RegisteredPluginAction action,
  Map<String, dynamic> pageContext,
) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PluginRuntimePage(
        pluginId: action.plugin.manifest.id,
        pageId: action.action.pageId,
        pageContext: Map<String, dynamic>.from(pageContext),
      ),
    ),
  );
}

class PluginActionButton extends StatelessWidget {
  const PluginActionButton({
    super.key,
    required this.posId,
    required this.pageContext,
    this.tooltip = '插件',
  });

  final String posId;
  final Map<String, dynamic> pageContext;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: PluginManager.instance,
      builder: (context, _) {
        if (!PluginFeature.enabled) return const SizedBox.shrink();
        final actions = PluginManager.instance.actionsFor(posId);
        if (actions.isEmpty) return const SizedBox.shrink();
        if (actions.length == 1) {
          final action = actions.single;
          return IconButton(
            tooltip: action.action.label,
            icon: Icon(pluginIcon(action.action.icon)),
            onPressed: () => openPluginAction(context, action, pageContext),
          );
        }
        return IconButton(
          tooltip: tooltip,
          icon: const Icon(Icons.extension_outlined),
          onPressed: () => _showPluginActions(context, actions, pageContext),
        );
      },
    );
  }
}

class MergedPluginActionButton extends StatelessWidget {
  const MergedPluginActionButton({
    super.key,
    required this.posId,
    required this.pageContext,
    required this.nativeLabel,
    required this.nativeIcon,
    required this.onNative,
    this.expressive = false,
    this.showLabel = false,
  });

  final String posId;
  final Map<String, dynamic> pageContext;
  final String nativeLabel;
  final IconData nativeIcon;
  final VoidCallback onNative;

  /// 用 M3E 的 tonal 图标按钮渲染（学习页顶部与「教师分享」保持同一风格）。
  final bool expressive;

  /// [expressive] 时是否显示文字；桌面端显示成胶囊按钮，窄屏只留图标。
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: PluginManager.instance,
      builder: (context, _) {
        final plugins = PluginManager.instance.actionsFor(posId);

        Future<void> onPressed() async {
          if (plugins.isEmpty) {
            onNative();
            return;
          }
          final selected = await showAppActions(
            context,
            title: '选择操作',
            actions: [
              AppAction(value: '_native', label: nativeLabel, icon: nativeIcon),
              for (final action in plugins)
                AppAction(
                  value: action.value,
                  label: action.action.label,
                  icon: pluginIcon(action.action.icon),
                  subtitle: action.plugin.manifest.name,
                ),
            ],
          );
          if (!context.mounted || selected == null) return;
          if (selected == '_native') {
            onNative();
            return;
          }
          final action = plugins.where((e) => e.value == selected).firstOrNull;
          if (action != null) {
            await openPluginAction(context, action, pageContext);
          }
        }

        if (!expressive) {
          return TextButton.icon(
            icon: Icon(nativeIcon, size: 18),
            label: Text(nativeLabel),
            onPressed: onPressed,
          );
        }
        return Md3ExpressiveIconButton(
          icon: plugins.isEmpty
              ? nativeIcon
              : plugins.length == 1
              ? pluginIcon(plugins.single.action.icon)
              : Icons.extension_outlined,
          tooltip: nativeLabel,
          label: nativeLabel,
          showLabel: showLabel,
          onPressed: onPressed,
        );
      },
    );
  }
}

Future<void> showNativeAndPluginActions(
  BuildContext context, {
  required String posId,
  required Map<String, dynamic> pageContext,
  required String nativeLabel,
  required IconData nativeIcon,
  required VoidCallback onNative,
}) async {
  final plugins = PluginManager.instance.actionsFor(posId);
  if (plugins.isEmpty) {
    onNative();
    return;
  }
  final replacesNative = plugins.any((action) => action.action.replacesNative);
  if (replacesNative && plugins.length == 1) {
    await openPluginAction(context, plugins.single, pageContext);
    return;
  }
  final selected = await showAppActions(
    context,
    title: '选择操作',
    actions: [
      if (!replacesNative)
        AppAction(value: '_native', label: nativeLabel, icon: nativeIcon),
      for (final action in plugins)
        AppAction(
          value: action.value,
          label: action.action.label,
          icon: pluginIcon(action.action.icon),
          subtitle: action.plugin.manifest.name,
        ),
    ],
  );
  if (!context.mounted || selected == null) return;
  if (selected == '_native') {
    onNative();
    return;
  }
  final action = plugins.where((e) => e.value == selected).firstOrNull;
  if (action != null) await openPluginAction(context, action, pageContext);
}

Future<void> _showPluginActions(
  BuildContext context,
  List<RegisteredPluginAction> actions,
  Map<String, dynamic> pageContext,
) async {
  final selected = await showAppActions(
    context,
    title: '插件操作',
    actions: [
      for (final action in actions)
        AppAction(
          value: action.value,
          label: action.action.label,
          icon: pluginIcon(action.action.icon),
          subtitle: action.plugin.manifest.name,
        ),
    ],
  );
  if (!context.mounted || selected == null) return;
  final action = actions.where((e) => e.value == selected).firstOrNull;
  if (action != null) await openPluginAction(context, action, pageContext);
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
