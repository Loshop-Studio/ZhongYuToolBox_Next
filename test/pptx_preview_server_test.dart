import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/study/pptx_preview_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test 默认把 HttpClient 换成返回 400 的 mock，这里要访问真实的回环服务。
  HttpOverrides.global = null;

  test(
    'serves the viewer page, renderer assets and deck under a token',
    () async {
      final dir = await Directory.systemTemp.createTemp('zy_pptx_server_test');
      addTearDown(() => dir.delete(recursive: true));
      final deck = File('${dir.path}/deck.pptx');
      final deckBytes = List<int>.generate(4096, (index) => index % 251);
      await deck.writeAsBytes(deckBytes);

      final server = await PptxPreviewServer.start(deck);
      addTearDown(server.close);

      Future<HttpClientResponse> request(
        String url, {
        String method = 'GET',
      }) async {
        final client = HttpClient();
        addTearDown(() => client.close(force: true));
        final httpRequest = await client.openUrl(method, Uri.parse(url));
        return httpRequest.close();
      }

      Future<List<int>> readBody(HttpClientResponse response) => response
          .fold<List<int>>(<int>[], (buffer, chunk) => buffer..addAll(chunk));

      final index = await request('${server.origin}/');
      expect(index.statusCode, HttpStatus.ok);
      expect(index.headers.contentType?.mimeType, 'text/html');
      final indexBody = await readBody(index);
      expect(String.fromCharCodes(indexBody), contains('viewer.js'));

      final viewer = await request('${server.origin}/viewer.js');
      expect(viewer.statusCode, HttpStatus.ok);
      expect(
        String.fromCharCodes(await readBody(viewer)),
        contains('pptx_state'),
      );

      final vue = await request('${server.origin}/vue.global.prod.js');
      expect(vue.statusCode, HttpStatus.ok);
      expect((await readBody(vue)).length, greaterThan(100000));

      final office = await request('${server.origin}/vue-office-pptx.umd.js');
      expect(office.statusCode, HttpStatus.ok);
      expect((await readBody(office)).length, greaterThan(1000000));

      final deckResponse = await request('${server.origin}/file.pptx');
      expect(deckResponse.statusCode, HttpStatus.ok);
      expect(await readBody(deckResponse), deckBytes);

      final head = await request('${server.origin}/file.pptx', method: 'HEAD');
      expect(head.statusCode, HttpStatus.ok);
      expect(head.contentLength, deckBytes.length);

      final unauthenticated = Uri.parse(
        server.origin,
      ).replace(path: '/file.pptx');
      final blocked = await request(unauthenticated.toString());
      expect(blocked.statusCode, HttpStatus.notFound);

      final missing = await request('${server.origin}/nope.js');
      expect(missing.statusCode, HttpStatus.notFound);
    },
  );
}
