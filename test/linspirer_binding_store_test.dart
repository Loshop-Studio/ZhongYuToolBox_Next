import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/storage/local_store.dart';
import 'package:zhongyu_toolbox/features/linspirer/linspirer_binding_store.dart';

void main() {
  late LocalStore local;
  late LinspirerBindingStore store;

  setUp(() {
    local = LocalStore.inMemory();
    store = LinspirerBindingStore.withStore(local);
  });

  test('不同账号的绑定信息各存各的，互不覆盖', () async {
    await store.save(
      'https://a.example:8080|1001',
      const LinspirerBinding(swdid: 'S-1001', model: 'Pixel 6'),
    );
    await store.save(
      'https://a.example:8080|1002',
      const LinspirerBinding(swdid: 'S-1002', model: 'Mi 14'),
    );

    final first = await store.load('https://a.example:8080|1001');
    expect(first.swdid, 'S-1001');
    expect(first.model, 'Pixel 6');

    final second = await store.load('https://a.example:8080|1002');
    expect(second.swdid, 'S-1002');
    expect(second.model, 'Mi 14');

    final unknown = await store.load('https://a.example:8080|1003');
    expect(unknown.isBound, isFalse);
  });

  test('clear 只清掉指定账号的绑定', () async {
    await store.save('account-a', const LinspirerBinding(swdid: 'S-A'));
    await store.save('account-b', const LinspirerBinding(swdid: 'S-B'));

    await store.clear('account-a');

    expect((await store.load('account-a')).isBound, isFalse);
    expect((await store.load('account-b')).swdid, 'S-B');
    expect(local.getString(LinspirerBindingStore.keyFor('account-a')), isNull);
  });

  test('保存空设备号视为解除绑定', () async {
    await store.save('account-a', const LinspirerBinding(swdid: 'S-A'));
    await store.save('account-a', LinspirerBinding.none);

    expect((await store.load('account-a')).isBound, isFalse);
  });

  test('旧的全局绑定只迁移给第一个读取的账号', () async {
    await local.setString(LinspirerBindingStore.legacySwdidKey, 'LEGACY');
    await local.setString(LinspirerBindingStore.legacyModelKey, 'Pixel 6');
    await local.setString(LinspirerBindingStore.legacyStudentIdKey, '42');

    final first = await store.load('account-a');
    expect(first.swdid, 'LEGACY');
    expect(first.model, 'Pixel 6');
    expect(first.studentId, '42');
    expect(local.getString(LinspirerBindingStore.legacySwdidKey), isNull);
    expect(local.getString(LinspirerBindingStore.legacyModelKey), isNull);
    expect(local.getString(LinspirerBindingStore.legacyStudentIdKey), isNull);

    // 另一个账号不会继承，但第一个账号仍然读得到。
    expect((await store.load('account-b')).isBound, isFalse);
    expect((await store.load('account-a')).swdid, 'LEGACY');
  });

  test('存储内容损坏时按未绑定处理，不抛错', () async {
    await local.setString(LinspirerBindingStore.keyFor('account-a'), '{oops');

    expect((await store.load('account-a')).isBound, isFalse);
  });

  test('账号键为空时不读也不写', () async {
    expect((await store.load('')).isBound, isFalse);
    await store.save('', const LinspirerBinding(swdid: 'S-A'));
    expect(local.getString(LinspirerBindingStore.keyFor('')), isNull);
  });
}
