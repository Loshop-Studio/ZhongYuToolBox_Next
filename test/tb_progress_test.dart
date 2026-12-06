import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/shared/widgets/tb_progress.dart';

Widget _host(Widget child) => MaterialApp(
  theme: ThemeData(useMaterial3: true),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('确定进度在圆环中心显示百分比', (tester) async {
    await tester.pumpWidget(
      _host(
        const TbCircularProgress(value: 0.42, size: 64, showPercentage: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('42%'), findsOneWidget);

    await tester.pumpWidget(
      _host(const TbCircularProgress(value: 1, size: 64, showPercentage: true)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('100%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('确定进度平滑爬升而不是瞬跳', (tester) async {
    await tester.pumpWidget(
      _host(
        const TbCircularProgress(value: 0.8, size: 64, showPercentage: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('80%'), findsNothing);
    expect(find.text('0%'), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('80%'), findsOneWidget);
  });

  testWidgets('不确定进度持续旋转且不抛异常', (tester) async {
    await tester.pumpWidget(_host(const TbCircularProgress(size: 48)));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.takeException(), isNull);
  });

  testWidgets('线性进度支持确定与不确定两种状态', (tester) async {
    await tester.pumpWidget(
      _host(const SizedBox(width: 200, child: TbLinearProgress(value: 0.5))),
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _host(const SizedBox(width: 200, child: TbLinearProgress())),
    );
    await tester.pump(const Duration(milliseconds: 1500));
    expect(tester.takeException(), isNull);
  });

  testWidgets('进度视图在对话框尺寸下不溢出', (tester) async {
    await tester.pumpWidget(
      _host(
        const TbProgressView(label: '正在上传', value: 0.33, detail: '第 2/5 张'),
      ),
    );
    expect(find.text('正在上传'), findsOneWidget);
    expect(find.text('第 2/5 张'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('长文案在窄屏对话框里换行且不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const AlertDialog(
                    content: TbProgressView(
                      label: '正在上传图片并创建错题…',
                      value: 0.6,
                      detail: '第 3/8 张 · 1.2/3.4 MB',
                    ),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('正在上传图片并创建错题…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
