import 'package:flutter_test/flutter_test.dart';

import 'package:zhongyu_toolbox/data/api/picture_record_api.dart';

void main() {
  group('图片报备', () {
    test('请求体使用 Toolbox 的 appName', () {
      final body = PictureRecordApi.buildBody(['https://x/a.png']);
      expect(body['appName'], '中育Toolbox');
      expect(body['packageName'], 'com.zykj.student.dialogue');
      expect(body['pictures'], ['https://x/a.png']);
      expect(body.keys.toSet(), {'appName', 'packageName', 'pictures'});
    });

    test('多条地址按顺序保留', () {
      final body = PictureRecordApi.buildBody([
        'https://x/a.png',
        'https://x/b.jpg',
      ]);
      expect(body['pictures'], ['https://x/a.png', 'https://x/b.jpg']);
    });

    test('空列表不发起请求', () async {
      await PictureRecordApi.recordPictures(const []);
      await PictureRecordApi.recordPictures(const ['', '  ']);
    });
  });
}
