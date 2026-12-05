import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/plugins/plugin_models.dart';
import 'package:zhongyu_toolbox/core/plugins/runtime/js_node_spec.dart';
import 'package:zhongyu_toolbox/core/plugins/runtime/js_widget_builder.dart';
import 'package:zhongyu_toolbox/core/plugins/runtime/plugin_session.dart';
import 'package:zhongyu_toolbox/core/plugins/runtime/tb_generated_factory.dart';

Map<String, Object?> _manifest() => <String, Object?>{
      'id': 'com.example.go',
      'name': '示例',
      'version': '1.0.0',
      'runtime': 'go',
      'bin': <String, Object?>{
        'windows-amd64': 'bin/windows-amd64/plugin.exe',
        'arm64-v8a': 'bin/arm64-v8a/plugin',
      },
    };

void main() {
  group('manifest（go）', () {
    test('解析 bin 与平台', () {
      final manifest = PluginManifest.fromJson(_manifest());
      expect(manifest.runtime, 'go');
      expect(manifest.bin.length, 2);
      expect(manifest.localBinaryRelative, isNotNull);
      expect(manifest.pages, isEmpty);
      expect(manifest.actions, isEmpty);
    });

    test('static 注册合并页面/按钮/权限', () {
      final declared = <String, dynamic>{
        'pages': <Object?>[
          <String, Object?>{'id': 'home', 'title': '首页'},
        ],
        'actions': <Object?>[
          <String, Object?>{
            'id': 'open',
            'posId': 'Homepage:Menu',
            'label': '打开',
            'pageId': 'home',
          },
        ],
        'permissions': <Object?>['http', 'files.read'],
      };
      final manifest =
          PluginManifest.fromJson(_manifest()).withStatic(declared);
      expect(manifest.pages.single.id, 'home');
      expect(manifest.actions.single.pageId, 'home');
      expect(manifest.permissions, contains('http'));
    });

    test('拒绝旧运行时', () {
      expect(
        () => PluginManifest.fromJson(<String, Object?>{
          'id': 'x.y',
          'name': 'x',
          'version': '1.0.0',
          'runtime': 'node',
          'bin': <String, Object?>{'windows-amd64': 'a.exe'},
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => PluginManifest.fromJson(<String, Object?>{
          'id': 'x.y',
          'name': 'x',
          'version': '1.0.0',
          'bytecode': 'plugin.evc',
        }),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('schema 工厂', () {
    testWidgets('生成 Text/Padding', (tester) async {
      final theme = ThemeData.light();
      final text = buildGeneratedTbWidget(
        'Text',
        <String, Object?>{'data': 'hello'},
        const <Widget>[],
        theme,
      );
      expect(text, isA<Text>());
      expect((text! as Text).data, 'hello');

      final padding = buildGeneratedTbWidget(
        'Padding',
        <String, Object?>{'padding': 12},
        const <Widget>[Text('x')],
        theme,
      );
      expect(padding, isA<Padding>());
    });
  });

  group('登录提供方', () {
    test('static 注册 + --auth 返回 token', () async {
      final declared = <String, dynamic>{
        'pages': <Object?>[],
        'actions': <Object?>[],
        'providers': <Object?>[
          <String, Object?>{'id': 'demo', 'name': '演示账号'},
        ],
      };
      final manifest =
          PluginManifest.fromJson(_manifest()).withStatic(declared);
      expect(manifest.providers.single.id, 'demo');

      final binary = File('plugin/go-example/plugin.exe');
      if (!binary.existsSync()) return;
      final session = await PluginSession.connect(
        pluginId: 'com.example.go',
        binaryPath: binary.path,
        host: const JsPluginHostInfo(pluginId: 'com.example.go'),
        dataDirectory:
            '${Directory.systemTemp.path}/zytb-go-example-auth',
      );
      addTearDown(session.dispose);
      final auth = await session.auth(
        provider: 'demo',
        account: const <String, Object?>{'userName': '小明'},
      );
      expect(auth['token'], contains('demo-token'));
    });
  });

  group('节点树', () {
    testWidgets('按钮/输入框事件按节点 id 回传', (tester) async {
      final events = <String>[];
      final context = JsRenderContext(
        onEvent: (node, event, args) {
          events.add('$node:$event:${args.join(',')}');
        },
      );
      addTearDown(context.dispose);

      final tree = JsNodeSpec.tryParse(<String, Object?>{
        'type': 'Column',
        'props': <String, Object?>{'padding': 16, 'gap': 8},
        'children': <Object?>[
          <String, Object?>{
            'id': 'n1',
            'type': 'FilledButton',
            'props': <String, Object?>{'label': '点我', 'onPress': true},
          },
          <String, Object?>{
            'id': 'n2',
            'type': 'TextField',
            'props': <String, Object?>{'label': '名字', 'onChange': true},
          },
        ],
      });
      expect(tree, isNotNull);

      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: buildJsNode(tree!, context))),
      );
      await tester.tap(find.text('点我'));
      await tester.enterText(find.byType(TextField), '小明');
      await tester.pump();

      expect(events, contains('n1:press:'));
      expect(events, contains('n2:change:小明'));
    });
  });

  group('Go 进程会话', () {
    final binary = File('plugin/go-example/plugin.exe');
    test(
      '挂载、事件、增量 patch',
      () async {
        final session = await PluginSession.start(
          pluginId: 'com.example.go',
          binaryPath: binary.path,
          pageId: 'home',
          host: const JsPluginHostInfo(
            pluginId: 'com.example.go',
            displayName: '测试用户',
          ),
          dataDirectory:
              '${Directory.systemTemp.path}/zytb-go-example-data',
        );
        addTearDown(session.dispose);

        final initial = session.latestTree;
        expect(initial, isNotNull);
        expect(initial!.collectText().join('\n'), contains('点击 0 次'));

        final button = initial.firstWhere(
          (node) => node.props['label'] == '加一',
        );
        expect(button, isNotNull);

        final updated = session.trees
            .firstWhere(
              (tree) => tree.collectText().any(
                (text) => text.contains('点击 1 次'),
              ),
            )
            .timeout(const Duration(seconds: 5));
        session.sendEvent(button!.id!, 'press', const <Object?>[]);
        final next = await updated;
        expect(
          next.collectText().any((text) => text.contains('点击 1 次')),
          isTrue,
        );
      },
      skip: !binary.existsSync() ? '先运行 go build 生成 plugin/go-example/plugin.exe' : false,
      timeout: const Timeout(Duration(seconds: 60)),
    );

    test(
      '按钮回调打开插件浮层',
      () async {
        final session = await PluginSession.start(
          pluginId: 'com.example.go',
          binaryPath: binary.path,
          pageId: 'home',
          host: const JsPluginHostInfo(pluginId: 'com.example.go'),
          dataDirectory:
              '${Directory.systemTemp.path}/zytb-go-example-overlay',
        );
        addTearDown(session.dispose);
        final tree = session.latestTree!;
        final button = tree.firstWhere(
          (node) => node.props['label'] == '弹窗',
        );
        expect(button, isNotNull);
        final pending = session.overlays
            .firstWhere((overlay) => overlay != null)
            .timeout(const Duration(seconds: 5));
        session.sendEvent(button!.id!, 'press', const <Object?>[]);
        final overlay = await pending;
        expect(overlay!.kind, 'dialog');
        expect(overlay.tree.type, 'Column');
      },
      skip: !binary.existsSync() ? '先运行 go build 生成 plugin/go-example/plugin.exe' : false,
      timeout: const Timeout(Duration(seconds: 60)),
    );

    test(
      '注入横幅关闭调用 injection.hide',
      () async {
        final session = await PluginSession.connect(
          pluginId: 'com.example.go',
          binaryPath: binary.path,
          host: const JsPluginHostInfo(pluginId: 'com.example.go'),
          dataDirectory:
              '${Directory.systemTemp.path}/zytb-go-example-injection',
        );
        addTearDown(session.dispose);
        var hidden = false;
        final completer = Completer<void>();
        session.configure(
          onHideInjection: () async {
            hidden = true;
            if (!completer.isCompleted) completer.complete();
          },
        );
        await session.openPage('banner', const {});
        final tree = session.latestTree!;
        final close = tree.firstWhere(
          (node) => node.props['label'] == '关闭',
        );
        expect(close, isNotNull);
        session.sendEvent(close!.id!, 'press', const <Object?>[]);
        await completer.future.timeout(const Duration(seconds: 5));
        expect(hidden, isTrue);
      },
      skip: !binary.existsSync() ? '先运行 go build 生成 plugin/go-example/plugin.exe' : false,
      timeout: const Timeout(Duration(seconds: 60)),
    );

    test(
      'Switch 写回 value 并联动禁用按钮',
      () async {
        final session = await PluginSession.start(
          pluginId: 'com.example.go',
          binaryPath: binary.path,
          pageId: 'home',
          host: const JsPluginHostInfo(
            pluginId: 'com.example.go',
            displayName: '测试用户',
          ),
          dataDirectory:
              '${Directory.systemTemp.path}/zytb-go-example-switch',
        );
        addTearDown(session.dispose);

        final initial = session.latestTree!;
        final switchNode = initial.firstWhere(
          (node) => node.type == 'Switch',
        );
        expect(switchNode, isNotNull);
        expect(switchNode!.props['value'], true);

        final updated = session.trees
            .firstWhere(
              (tree) => tree.firstWhere(
                    (node) =>
                        node.type == 'Switch' && node.props['value'] == false,
                  ) !=
                  null,
            )
            .timeout(const Duration(seconds: 5));
        session.sendEvent(switchNode.id!, 'change', const <Object?>[false]);
        final next = await updated;
        final button = next.firstWhere(
          (node) => node.props['label'] == '加一',
        );
        expect(button, isNotNull);
        expect(button!.props['disabled'], true);
      },
      skip: !binary.existsSync() ? '先运行 go build 生成 plugin/go-example/plugin.exe' : false,
      timeout: const Timeout(Duration(seconds: 60)),
    );
  });
}


