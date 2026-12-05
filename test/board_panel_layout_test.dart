import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board/music/music_compose_page.dart';
import 'package:zhongyu_toolbox/features/qa/board/video/video_compose_page.dart';
import 'package:zhongyu_toolbox/features/qa/board_editor_page.dart'
    show BoardSubmitRequest;

Future<void> _pump(WidgetTester tester, Widget page, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: page));
  // 进入页面会尝试弹文件选择器；测试环境没有插件，被 catch 掉即可。
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('音乐面板在 360 宽下不横向溢出', (tester) async {
    await _pump(
      tester,
      MusicComposePage(
        sessionId: '1',
        submit: const BoardSubmitRequest(
          onSubmit: _noop,
        ),
      ),
      const Size(360, 800),
    );
    expect(tester.takeException(), isNull);

    // 外观页：模板换行 + 滑块 + 高亮色
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 模板卡片应等分整行：两张同宽、第三张换行
    final first = tester.getRect(
      find.ancestor(
        of: find.text('01 经典流光'),
        matching: find.byType(AnimatedContainer),
      ),
    );
    final second = tester.getRect(
      find.ancestor(
        of: find.text('02 沉浸影院'),
        matching: find.byType(AnimatedContainer),
      ),
    );
    final third = tester.getRect(
      find.ancestor(
        of: find.text('03 午夜深蓝'),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect(first.width, closeTo(second.width, 0.5));
    expect(first.top, closeTo(second.top, 0.5));
    expect(third.top, greaterThan(first.top + 10), reason: '第三张应换到下一行');
    expect(first.width, greaterThan(120));

    // 高级页
    await tester.tap(find.text('高级'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('音乐面板在 320 宽下也不溢出', (tester) async {
    await _pump(
      tester,
      MusicComposePage(
        sessionId: '1',
        submit: const BoardSubmitRequest(onSubmit: _noop),
      ),
      const Size(320, 720),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('视频面板在 360 宽下不横向溢出', (tester) async {
    await _pump(
      tester,
      VideoComposePage(
        sessionId: '1',
        send: (content, snapshot) async {},
      ),
      const Size(360, 800),
    );
    expect(tester.takeException(), isNull);
  });
}

Future<Object?> _noop(List<int> zip, List<int> png) async => null;
