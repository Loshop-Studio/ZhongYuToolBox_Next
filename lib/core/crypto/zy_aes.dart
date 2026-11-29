import 'dart:convert';

import 'package:encrypt/encrypt.dart' as enc;

import '../config/app_config.dart';

/// 中育 AES-ECB/PKCS7 加解密（复刻 CryptoJS.enc.Utf8 + AES ECB）
///
/// 注意：key 与当前日期绑定，跨天会变化；每次调用都重新生成。
class ZyAes {
  ZyAes._();

  static final enc.IV _iv = enc.IV.fromLength(16);

  static enc.Encrypter _encrypterForKey(String key) {
    final bytes = utf8.encode(key);
    if (bytes.length != 16 && bytes.length != 24 && bytes.length != 32) {
      throw ArgumentError.value(key, 'key', 'AES 密钥必须是 16/24/32 字节');
    }
    return enc.Encrypter(
      enc.AES(enc.Key(bytes), mode: enc.AESMode.ecb, padding: 'PKCS7'),
    );
  }

  static String encrypt(String data) =>
      encryptWithKey(data, generateZyAesKey());

  /// 用指定密钥加密，供按日期调试历史密文使用。
  static String encryptWithKey(String data, String key) {
    return _encrypterForKey(key).encrypt(data, iv: _iv).base64;
  }

  static String decrypt(String? cipherBase64) {
    if (cipherBase64 == null || cipherBase64.isEmpty) return '';
    final text = cipherBase64.trim();
    if (text.isEmpty) return '';
    try {
      return decryptWithKey(text, generateZyAesKey());
    } catch (_) {
      return '';
    }
  }

  /// 用指定密钥解密；密钥或密文不匹配时抛出异常（区别于 [decrypt] 的静默失败）。
  static String decryptWithKey(String cipherBase64, String key) {
    final text = cipherBase64.trim();
    if (text.isEmpty) throw const FormatException('密文为空');
    return _encrypterForKey(
      key,
    ).decrypt(enc.Encrypted.fromBase64(text), iv: _iv);
  }

  /// 解密后再按 JSON 解析（云笔记接口固定格式）
  static Map<String, dynamic> decryptJson(String? cipherBase64) {
    final plain = decrypt(cipherBase64);
    if (plain.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(plain);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }
}
