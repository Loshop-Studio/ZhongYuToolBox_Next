import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';

void main() {
  test('QuoraSessionInfo parses ownership and understood state', () {
    final info = QuoraSessionInfo.fromJson({
      'id': 1208938,
      'askUserId': 30875,
      'state': 2,
      'isCollect': false,
      'sessionRole': 2,
      'summary': '11',
    });
    expect(info.id, '1208938');
    expect(info.askUserId, '30875');
    expect(info.understood, isTrue);
    expect(info.copyWith(state: 1).understood, isFalse);
  });

  test('QuoraSessionInfo tolerates string fields', () {
    final info = QuoraSessionInfo.fromJson({
      'id': '7',
      'askUserId': '42',
      'state': '1',
      'isCollect': true,
      'sessionRole': '2',
    });
    expect(info.askUserId, '42');
    expect(info.state, 1);
    expect(info.isCollect, isTrue);
  });
}
