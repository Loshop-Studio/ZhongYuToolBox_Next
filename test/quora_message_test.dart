import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';

void main() {
  group('QuoraMessage.fromJson', () {
    test('解析 GetMessages 的真实字段（userId / roleType / snapShot）', () {
      final message = QuoraMessage.fromJson({
        'sessionId': 1214429,
        'userId': 10022,
        'roleType': 2,
        'userName': '陈彬',
        'snapShot': 'http://x/a.png',
        'content': 'http://x/a.zip',
        'msgFlag': 2,
        'sendTime': '2026-12-04 19:09:21',
        'isPrimary': true,
        'id': 3561280,
      });

      expect(message.id, '3561280');
      expect(message.userId, '10022');
      expect(message.roleType, 2);
      expect(message.userName, '陈彬');
      expect(message.snapshot, 'http://x/a.png');
      expect(message.content, 'http://x/a.zip');
      expect(message.sendTime, '2026-12-04 19:09:21');
      expect(message.isPrimary, isTrue);
    });

    test('老版本没有 userId / roleType 时给空值', () {
      final message = QuoraMessage.fromJson({
        'id': '3561214',
        'userName': '胡仁可',
        'sendTime': '2026-12-04 18:54:50',
        'snapshot': 'http://x/b.png',
        'content': '',
        'isPrimary': 1,
      });

      expect(message.userId, '');
      expect(message.roleType, 0);
      // 只有 snapshot 字段时同样能取到。
      expect(message.snapshot, 'http://x/b.png');
      // isPrimary 在接口里只有 true 才算公开。
      expect(message.isPrimary, isFalse);
    });

    test('头像多字段兜底，取到第一个非空值', () {
      final message = QuoraMessage.fromJson({
        'id': '1',
        'userName': 'A',
        'userPhoto': ' ',
        'picture': 'http://x/avatar.png',
        'senderInfo': {'photo': 'http://x/other.png'},
      });
      expect(message.userPhoto, 'http://x/avatar.png');
    });
  });
}
