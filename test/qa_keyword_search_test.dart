import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/qa_keyword_search.dart';

void main() {
  testWidgets('关键词搜索框使用 M3 搜索栏并支持提交/清除', (tester) async {
    final controller = TextEditingController();
    String? submitted;
    var cleared = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: QaKeywordSearchField(
                controller: controller,
                onSubmitted: (value) => submitted = value,
                onClear: () {
                  cleared = true;
                  controller.clear();
                },
              ),
            ),
          ),
        ),
      ),
    );

    final bar = tester.widget<SearchBar>(find.byType(SearchBar));
    expect(bar.hintText, '搜索关键词');
    expect(bar.shape?.resolve(const <WidgetState>{}), isA<StadiumBorder>());
    expect(bar.elevation?.resolve(const <WidgetState>{}), 0);

    await tester.enterText(find.byType(TextField), '物理');
    await tester.pump();
    expect(find.byIcon(Icons.close), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(submitted, '物理');

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(cleared, isTrue);
    expect(controller.text, isEmpty);
  });
}
