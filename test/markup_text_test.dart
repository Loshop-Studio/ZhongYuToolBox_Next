import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/shared/widgets/markup_text.dart';

void main() {
  group('parseBoldMarkup', () {
    test('把成对的 *xxx* 识别为粗体', () {
      final spans = parseBoldMarkup('近7天你复习了 *1* 题，继续保持');
      expect(spans, [
        const MarkupSpan('近7天你复习了 '),
        const MarkupSpan('1', bold: true),
        const MarkupSpan(' 题，继续保持'),
      ]);
    });

    test('支持多段粗体', () {
      final spans = parseBoldMarkup('*今天* 要复习 *3* 题');
      expect(spans, [
        const MarkupSpan('今天', bold: true),
        const MarkupSpan(' 要复习 '),
        const MarkupSpan('3', bold: true),
        const MarkupSpan(' 题'),
      ]);
    });

    test('没有配对或空标记时保留星号原文', () {
      expect(parseBoldMarkup('a * b'), [const MarkupSpan('a * b')]);
      expect(parseBoldMarkup('a ** b'), [const MarkupSpan('a ** b')]);
      expect(parseBoldMarkup('未闭合 *1'), [const MarkupSpan('未闭合 *1')]);
      expect(parseBoldMarkup(''), isEmpty);
    });

    test('粗体内容可以跨行', () {
      final spans = parseBoldMarkup('复习了 *1\n2* 题');
      expect(spans[1], const MarkupSpan('1\n2', bold: true));
    });
  });

  testWidgets('MarkupText 只给标记内文字加粗', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkupText(
            '近7天你复习了 *1* 题',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w400),
          ),
        ),
      ),
    );

    final text = tester.widget<Text>(find.byType(Text));
    expect(text.style?.fontSize, 16);
    final span = text.textSpan! as TextSpan;
    final children = span.children!.cast<TextSpan>();
    expect(children[1].text, '1');
    expect(children[1].style?.fontWeight, FontWeight.w700);
    expect(children[0].style?.fontWeight, isNull);
  });
}
