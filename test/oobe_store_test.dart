import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/oobe/oobe_store.dart';

void main() {
  group('OobeStore', () {
    test('默认没走过引导', () {
      final store = OobeStore.inMemory();
      expect(store.needsOobe, isTrue);
      expect(store.completed, isFalse);
      expect(store.agreementAccepted, isFalse);
      expect(store.step, 0);
    });

    test('同意当前版本协议后仍然需要走完引导', () {
      final store = OobeStore.inMemory();
      store.acceptAgreement();
      expect(store.agreementAccepted, isTrue);
      expect(store.needsOobe, isTrue);
      expect(store.agreedAt, isNotNull);
    });

    test('走完引导后不再需要', () async {
      final store = OobeStore.inMemory();
      await store.acceptAgreement();
      await store.complete();
      expect(store.completed, isTrue);
      expect(store.needsOobe, isFalse);
      expect(store.completedAt, isNotNull);
      expect(store.step, 0, reason: '完成后步骤号归零，下次回看从第 1 步开始');
    });

    test('同意过的是旧版协议时需要重新同意', () async {
      final store = OobeStore.inMemory();
      await store.acceptAgreement(version: '1.9');
      await store.complete();
      expect(store.completed, isTrue);
      expect(store.agreementAccepted, isFalse);
      expect(store.needsOobe, isTrue);
    });

    test('重置后回到初始状态', () async {
      final store = OobeStore.inMemory();
      await store.acceptAgreement();
      await store.complete();
      store.rememberStep(4);
      expect(store.step, 4);

      await store.reset();
      expect(store.needsOobe, isTrue);
      expect(store.completed, isFalse);
      expect(store.agreementAccepted, isFalse);
      expect(store.step, 0);
    });

    test('rememberStep 只记合法步骤，且不广播', () {
      final store = OobeStore.inMemory();
      var notified = 0;
      store.addListener(() => notified++);

      store.rememberStep(3);
      expect(store.step, 3);
      store.rememberStep(-1);
      expect(store.step, 3);
      expect(notified, 0, reason: '步骤号只进内存，不触发全局重建');
    });

    test('同意是幂等的，不会重复写盘或广播', () async {
      final store = OobeStore.inMemory();
      var notified = 0;
      store.addListener(() => notified++);

      await store.acceptAgreement();
      await store.acceptAgreement();
      expect(notified, 1);
      expect(store.agreedVersion, OobeStore.agreementVersion);
    });
  });
}
