import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/config/app_config.dart';
import 'package:zhongyu_toolbox/core/crypto/zy_aes.dart';
import 'package:zhongyu_toolbox/features/dev/cloud_note_api_decrypt.dart';
import 'package:zhongyu_toolbox/features/dev/cloud_note_api_decrypt_card.dart';

void main() {
  final encryptDate = DateTime(2026, 3, 14);
  final key = generateZyAesKeyFor(encryptDate);
  const jsonPayload = '{"noteList":[{"fileId":"abc","fileName":"测试笔记"}]}';

  String encryptFor(DateTime date, String plain) =>
      ZyAes.encryptWithKey(plain, generateZyAesKeyFor(date));

  test('按日期生成密钥：同一天稳定、长度为 16', () {
    expect(key.length, 16);
    expect(generateZyAesKeyFor(DateTime(2026, 3, 14)), key);
    expect(
      generateZyAesKeyFor(DateTime(2027, 7, 15)),
      isNot(generateZyAesKeyFor(encryptDate)),
    );
  });

  test('指定密钥可加密并解密往返', () {
    final cipher = ZyAes.encryptWithKey(jsonPayload, key);
    expect(ZyAes.decryptWithKey(cipher, key), jsonPayload);
  });

  test('识别纯密文', () {
    final cipher = encryptFor(encryptDate, jsonPayload);
    final input = parseCloudNoteCipherInput('  $cipher\n');
    expect(input.source, CloudNoteCipherSource.raw);
    final result = decryptCloudNote(input, keyDate: encryptDate);
    expect(result.plainText, jsonPayload);
    expect(result.isJson, isTrue);
    expect(result.formattedText, contains('\n  "noteList"'));
  });

  test('识别完整请求 URL（含 URL 编码的密文）', () {
    final cipher = encryptFor(encryptDate, jsonPayload);
    final url =
        'https://sxz.api.zykj.org/CloudNotes/api/Notes/Search?'
        '${Uri.encodeComponent(cipher)}';
    final input = parseCloudNoteCipherInput(url);
    expect(input.source, CloudNoteCipherSource.url);
    final result = decryptCloudNote(input, keyDate: encryptDate);
    expect(result.plainText, jsonPayload);
  });

  test('识别 URL 中被转义成空格的加号', () {
    final plain = '{"a":"${'x' * 80}","b":"${'y' * 80}"}';
    final cipher = encryptFor(encryptDate, plain);
    expect(cipher, contains('+'));
    final url =
        'https://sxz.api.zykj.org/CloudNotes/api/Notes/GetAll?'
        '${cipher.replaceAll('+', ' ')}';
    final input = parseCloudNoteCipherInput(url);
    expect(decryptCloudNote(input, keyDate: encryptDate).plainText, plain);
  });

  test('识别带参数名的请求 URL', () {
    final cipher = encryptFor(encryptDate, jsonPayload);
    final url =
        'https://sxz.api.zykj.org/CloudNotes/api/Resources/GetByFileId'
        '?fileId=${Uri.encodeComponent(cipher)}';
    final input = parseCloudNoteCipherInput(url);
    expect(
      decryptCloudNote(input, keyDate: encryptDate).plainText,
      jsonPayload,
    );
  });

  test('识别响应 JSON 的 data 字段', () {
    final cipher = encryptFor(encryptDate, jsonPayload);
    final body = jsonEncode({'code': 0, 'msg': '', 'data': cipher});
    final input = parseCloudNoteCipherInput(body);
    expect(input.source, CloudNoteCipherSource.response);
    expect(
      decryptCloudNote(input, keyDate: encryptDate).plainText,
      jsonPayload,
    );
  });

  test('GET 参数形式的明文也能解密', () {
    const plain = 'parentid=0&isNoteNode=true';
    final cipher = encryptFor(encryptDate, plain);
    final input = parseCloudNoteCipherInput(cipher);
    final result = decryptCloudNote(input, keyDate: encryptDate);
    expect(result.plainText, plain);
    expect(result.isJson, isFalse);
    expect(result.formattedText, plain);
  });

  test('自动尝试前后日期找到正确密钥', () {
    final cipher = encryptFor(encryptDate, jsonPayload);
    final input = parseCloudNoteCipherInput(cipher);
    final result = decryptCloudNote(
      input,
      keyDate: encryptDate.add(const Duration(days: 3)),
      autoRangeDays: 7,
    );
    expect(result.plainText, jsonPayload);
    expect(result.keyDate, encryptDate);
    expect(result.dayOffset, -3);
  });

  test('密钥日期不匹配且不自动探测时给出错误', () {
    final cipher = encryptFor(encryptDate, jsonPayload);
    final input = parseCloudNoteCipherInput(cipher);
    expect(
      () => decryptCloudNote(
        input,
        keyDate: encryptDate.add(const Duration(days: 40)),
      ),
      throwsA(isA<CloudNoteDecryptException>()),
    );
  });

  test('拒绝非法 Base64 和缺少 data 的响应', () {
    expect(
      () => parseCloudNoteCipherInput('not-base64!!!'),
      throwsA(isA<CloudNoteDecryptException>()),
    );
    expect(
      () => parseCloudNoteCipherInput('{"code":0,"msg":"ok"}'),
      throwsA(isA<CloudNoteDecryptException>()),
    );
    expect(
      () => parseCloudNoteCipherInput(''),
      throwsA(isA<CloudNoteDecryptException>()),
    );
  });

  testWidgets('解密卡片可以粘贴密文并展示结果', (tester) async {
    final cipher = ZyAes.encrypt(jsonPayload);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: CloudNoteApiDecryptCard()),
        ),
      ),
    );
    expect(find.text('云笔记 API 解密'), findsOneWidget);

    await tester.enterText(find.byType(TextField), cipher);
    await tester.tap(find.text('解密'));
    await tester.pumpAndSettle();

    expect(find.text('复制结果'), findsOneWidget);
    expect(find.textContaining('测试笔记'), findsOneWidget);
  });
}
