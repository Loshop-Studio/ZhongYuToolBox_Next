import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/qa/qa_unread_store.dart';

void main() {
  test('catalog 解析后端拼写错误的 primary 未读字段', () {
    final catalog = QuoraCatalog.fromJson({
      'id': 89502,
      'name': '其他同学',
      'hasNewMsgs': true,
      'newMsgCount': 40,
      'hasNewParimaryMsgs': true,
      'newParimarMsgCount': 30,
      'sort': 1,
    });
    expect(catalog.hasNewMsgs, isTrue);
    expect(catalog.newMsgCount, 40);
    expect(catalog.hasNewPrimaryMsgs, isTrue);
    expect(catalog.newPrimaryMsgCount, 30);
  });

  test('session 未读看 primaryUnRead，兼容 0/1 和 bool', () {
    QuoraSession session(Map<String, Object?> extra) => QuoraSession.fromJson({
      'id': 1,
      'askUserName': 'a',
      'askUserPhoto': '',
      'summary': '',
      'snapshot': '',
      'topicName': '生物',
      'class': '高三',
      ...extra,
    });

    expect(session({'primaryUnRead': 1}).unRead, isTrue);
    expect(session({'primaryUnRead': true}).unRead, isTrue);
    expect(session({'primaryUnRead': 0}).unRead, isFalse);
    expect(session({'primaryUnRead': false}).unRead, isFalse);
    // primaryUnRead 存在时不再看 unRead。
    expect(session({'primaryUnRead': 0, 'unRead': 1}).unRead, isFalse);
    // 老数据没有 primaryUnRead 时回退。
    expect(session({'unRead': 1}).unRead, isTrue);
  });

  test('未读总数只累加 primary 未读', () {
    final store = QaUnreadStore.instance;
    store.clear();
    store.applyCatalogs([
      QuoraCatalog(id: '1', name: 'a', newPrimaryMsgCount: 30),
      QuoraCatalog(id: '2', name: 'b', newPrimaryMsgCount: 102),
      QuoraCatalog(id: '3', name: 'c', newPrimaryMsgCount: 0),
    ]);
    expect(store.count, 132);
    store.clear();
  });
}
