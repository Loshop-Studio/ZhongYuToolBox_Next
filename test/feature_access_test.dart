import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/storage/session_manager.dart';
import 'package:zhongyu_toolbox/core/util/feature_access.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_create_page.dart';

void main() {
  group('FeatureAccess.isOwnerUserName', () {
    test('仅 24wuyixuan 是白名单账号', () {
      expect(FeatureAccess.isOwnerUserName('24wuyixuan'), isTrue);
      expect(FeatureAccess.isOwnerUserName(' 24wuyixuan '), isTrue);
      expect(FeatureAccess.isOwnerUserName('other'), isFalse);
      expect(FeatureAccess.isOwnerUserName('24wuyixuan2'), isFalse);
      expect(FeatureAccess.isOwnerUserName('24Wuyixuan'), isFalse);
      expect(FeatureAccess.isOwnerUserName(''), isFalse);
    });
  });

  group('FeatureAccess.canSeeOwnerOnlyFeatures', () {
    final session = SessionManager.instance.session;
    tearDown(() => session.userName = '');

    test('登录用户名不是 24wuyixuan 时隐藏专属入口', () {
      session.userName = 'someone-else';
      expect(FeatureAccess.canSeeOwnerOnlyFeatures, isFalse);
    });

    test('登录用户名为 24wuyixuan 时展示专属入口', () {
      session.userName = '24wuyixuan';
      expect(FeatureAccess.canSeeOwnerOnlyFeatures, isTrue);
    });
  });

  testWidgets('非白名单账号无法进入创建或编辑错题', (tester) async {
    final session = SessionManager.instance.session;
    session.userName = 'someone-else';
    addTearDown(() => session.userName = '');

    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) {
            context = ctx;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(await showCreateMistake(context), isNull);
    expect(
      await showEditMistake(
        context,
        detail: const <String, dynamic>{},
        custom: true,
        itemId: 1,
      ),
      isFalse,
    );
  });
}
