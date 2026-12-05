import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/theme/app_theme.dart';
import 'package:zhongyu_toolbox/data/models/mistake_review.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_review_home.dart';

ReviewHome _home() => ReviewHome.fromJson({
  'recommendCount': 21,
  'shouldDefaultReviewTab': true,
  'recommend': {
    'mode': 1,
    'name': '推荐练习',
    'description': '按记忆节奏推荐今天该练的题',
    'count': 21,
    'canPractice': true,
  },
  'needStrengthen': {
    'mode': 2,
    'name': '待加强',
    'description': '推荐练习中做错或需要重点复习的题',
    'count': 20,
    'canPractice': true,
  },
  'consolidating': {
    'mode': 3,
    'name': '巩固中',
    'description': '正在按复习计划巩固的题',
    'count': 1,
    'canPractice': true,
  },
  'mastered': {
    'mode': 4,
    'name': '已掌握',
    'description': '已完成常规复习，可自由抽查',
    'count': 0,
    'canPractice': false,
  },
  'performance': {
    'summaryText': '近7天你复习了 *1* 题，今天继续推荐练习，保持复习节奏',
    'newMistakeCount': 2,
    'practiceQuestionCount': 1,
    'practiceDayCount': 1,
    'consolidatingItemCount': 1,
    'masteredItemCount': 0,
    'continuousReviewDays': 0,
  },
});

Future<void> _pumpHome(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: MistakeReviewHomeView(homeLoader: () async => _home()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('桌面端展示推荐练习、近七天数据与三种模式', (tester) async {
    await _pumpHome(tester, const Size(1280, 900));

    expect(find.text('近七天数据表现'), findsOneWidget);
    expect(find.text('推荐练习'), findsOneWidget);
    expect(find.text('待加强'), findsOneWidget);
    expect(find.text('巩固中'), findsOneWidget);
    expect(find.text('已掌握'), findsOneWidget);
    expect(find.text('去练习'), findsNWidgets(3));
    expect(find.text('去抽查'), findsOneWidget);
    expect(find.text('共 21 道'), findsOneWidget);
    expect(find.textContaining('最近添加错题'), findsOneWidget);

    // 服务端文案里的 *1* 渲染为粗体。
    final rich = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.textSpan?.toPlainText().contains('近7天你复习了') == true,
      ),
    );
    final children = (rich.textSpan! as TextSpan).children!.cast<TextSpan>();
    final bold = children.where((span) => span.text == '1').single;
    expect(bold.style?.fontWeight, FontWeight.w700);
  });

  testWidgets('移动端单列排布且不溢出', (tester) async {
    await _pumpHome(tester, const Size(390, 844));

    expect(find.text('近七天数据表现'), findsOneWidget);
    expect(find.text('推荐练习'), findsOneWidget);
    expect(find.text('去练习'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
