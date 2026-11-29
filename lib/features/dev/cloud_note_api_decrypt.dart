import 'dart:convert';

import '../../core/config/app_config.dart';
import '../../core/crypto/zy_aes.dart';

/// 云笔记接口密文的识别来源，仅用于界面提示。
enum CloudNoteCipherSource {
  response('响应 data'),
  url('请求 URL'),
  raw('原始密文');

  const CloudNoteCipherSource(this.label);

  final String label;
}

/// 从用户输入中解析出的待解密密文。
class CloudNoteCipherInput {
  const CloudNoteCipherInput({required this.cipher, required this.source});

  /// 已归一化（补齐 Base64 padding、还原被转义的 `+`）的密文。
  final String cipher;

  final CloudNoteCipherSource source;
}

/// 解密成功后返回的结果。
class CloudNoteDecryptResult {
  const CloudNoteDecryptResult({
    required this.plainText,
    required this.formattedText,
    required this.isJson,
    required this.keyDate,
    required this.key,
    required this.source,
    this.dayOffset = 0,
  });

  /// 解密出的原始明文。
  final String plainText;

  /// 便于阅读的明文（JSON 会缩进格式化）。
  final String formattedText;

  final bool isJson;

  /// 实际生效的密钥日期（可能是自动探测出的邻近日期）。
  final DateTime keyDate;

  /// 实际使用的 16 位 AES key。
  final String key;

  final CloudNoteCipherSource source;

  /// 实际密钥日期相对用户所选日期的天数差。
  final int dayOffset;

  CloudNoteDecryptResult copyWith({int? dayOffset}) {
    return CloudNoteDecryptResult(
      plainText: plainText,
      formattedText: formattedText,
      isJson: isJson,
      keyDate: keyDate,
      key: key,
      source: source,
      dayOffset: dayOffset ?? this.dayOffset,
    );
  }
}

class CloudNoteDecryptException implements Exception {
  const CloudNoteDecryptException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 识别输入形态：响应 JSON、完整 URL 或纯密文。
CloudNoteCipherInput parseCloudNoteCipherInput(String raw) {
  final text = raw.trim();
  if (text.isEmpty) {
    throw const CloudNoteDecryptException('请先粘贴要解密的内容');
  }

  final decoded = _tryJsonDecode(text);
  if (decoded is Map) {
    final data = decoded['data'];
    if (data is! String || data.trim().isEmpty) {
      throw const CloudNoteDecryptException('响应 JSON 中没有可解密的 data 字段');
    }
    return CloudNoteCipherInput(
      cipher: _validatedCipher(data),
      source: CloudNoteCipherSource.response,
    );
  }
  if (text.startsWith('{')) {
    throw const CloudNoteDecryptException('响应 JSON 解析失败，请检查是否完整复制');
  }

  if (text.contains('CloudNotes/') || text.contains('://')) {
    final queryStart = text.indexOf('?');
    if (queryStart < 0) {
      throw const CloudNoteDecryptException('URL 中没有找到 `?` 后面的密文参数');
    }
    var query = text.substring(queryStart + 1);
    final fragment = query.indexOf('#');
    if (fragment >= 0) query = query.substring(0, fragment);
    query = query.trim();
    if (query.isEmpty) {
      throw const CloudNoteDecryptException('URL 中没有找到 `?` 后面的密文参数');
    }
    return CloudNoteCipherInput(
      cipher: _validatedCipher(_cipherFromQuery(query)),
      source: CloudNoteCipherSource.url,
    );
  }

  return CloudNoteCipherInput(
    cipher: _validatedCipher(text),
    source: CloudNoteCipherSource.raw,
  );
}

/// 用指定日期（或自动探测的邻近日期）解密。
///
/// [autoRangeDays] 大于 0 时，会按「当天 → 前一天/后一天 → …」的顺序
/// 最多尝试 ±[autoRangeDays] 天的密钥，命中后通过 [CloudNoteDecryptResult.dayOffset]
/// 返回实际日期偏差。
CloudNoteDecryptResult decryptCloudNote(
  CloudNoteCipherInput input, {
  required DateTime keyDate,
  int autoRangeDays = 0,
}) {
  final selected = _dateOnly(keyDate);
  final range = autoRangeDays < 0 ? 0 : autoRangeDays;
  for (var offset = 0; offset <= range; offset++) {
    final candidates = offset == 0
        ? <DateTime>[selected]
        : <DateTime>[
            selected.subtract(Duration(days: offset)),
            selected.add(Duration(days: offset)),
          ];
    for (final date in candidates) {
      final result = _tryDecrypt(input, date);
      if (result != null) {
        return result.copyWith(dayOffset: date.difference(selected).inDays);
      }
    }
  }

  final message = range == 0
      ? '解密失败：所选日期生成的密钥无法解密这段密文。'
            '云笔记密钥按日期生成，请选择密文对应的日期，'
            '或开启「自动尝试前后 7 天」。'
      : '解密失败：已尝试所选日期前后 $range 天的密钥，仍无法解密。'
            '请确认粘贴的是云笔记接口密文（响应 data / 请求 URL 参数）。';
  throw CloudNoteDecryptException(message);
}

CloudNoteDecryptResult? _tryDecrypt(CloudNoteCipherInput input, DateTime date) {
  final key = generateZyAesKeyFor(date);
  final String plain;
  try {
    plain = ZyAes.decryptWithKey(input.cipher, key);
  } catch (_) {
    return null;
  }
  if (!_looksLikeApiPayload(plain)) return null;

  final decoded = _tryJsonDecode(plain);
  final isJson = decoded != null;
  return CloudNoteDecryptResult(
    plainText: plain,
    formattedText: isJson
        ? const JsonEncoder.withIndent('  ').convert(decoded)
        : plain,
    isJson: isJson,
    keyDate: date,
    key: key,
    source: input.source,
  );
}

/// 从 URL query 中取密文。
///
/// 云笔记 GET 接口把密文直接拼在 `?` 后（无参数名）；这里同时兼容
/// `fileId=<密文>` 这类带参数名的写法。
String _cipherFromQuery(String query) {
  const namedKeys = {
    'fileid',
    'parentid',
    'param',
    'params',
    'data',
    'q',
    'keyword',
  };
  for (final part in query.split('&')) {
    final index = part.indexOf('=');
    if (index <= 0) continue;
    final name = part.substring(0, index).toLowerCase();
    if (namedKeys.contains(name)) return part.substring(index + 1);
  }
  return query;
}

String _validatedCipher(String raw) {
  final cipher = _padBase64(_normalizeCipher(raw));
  if (cipher.isEmpty) {
    throw const CloudNoteDecryptException('没有识别到密文内容');
  }
  final List<int> bytes;
  try {
    bytes = base64.decode(cipher);
  } on FormatException {
    throw const CloudNoteDecryptException('识别到的内容不是有效的 Base64 密文，请检查是否完整复制');
  }
  if (bytes.isEmpty || bytes.length % 16 != 0) {
    throw const CloudNoteDecryptException('密文长度不是 AES 分组的整数倍，请检查是否完整复制');
  }
  return cipher;
}

String _normalizeCipher(String value) {
  var text = value.trim();
  if (text.length >= 2 &&
      ((text.startsWith('"') && text.endsWith('"')) ||
          (text.startsWith("'") && text.endsWith("'")))) {
    text = text.substring(1, text.length - 1).trim();
  }
  if (text.contains('%')) {
    try {
      text = Uri.decodeComponent(text);
    } on ArgumentError {
      // 保留原始文本，让后续 Base64 校验给出明确的错误。
    }
  }
  // 从 URL / 聊天工具复制时，密文里的 `+` 经常变成空格；换行只是排版，直接去掉。
  text = text.replaceAll(RegExp(r'[\r\n\t]'), '');
  text = text.replaceAll(' ', '+');
  // 兼容 URL-safe Base64。
  text = text.replaceAll('-', '+').replaceAll('_', '/');
  return text;
}

String _padBase64(String text) {
  final remainder = text.length % 4;
  if (remainder == 0) return text;
  return text + ('=' * (4 - remainder));
}

Object? _tryJsonDecode(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

/// 解密结果必须像接口业务数据：JSON，或 `a=b&c=d` 形式的 GET 参数。
bool _looksLikeApiPayload(String plain) {
  if (plain.isEmpty || plain.contains('\uFFFD')) return false;
  for (final rune in plain.runes) {
    if (rune == 0x09 || rune == 0x0A || rune == 0x0D) continue;
    if (rune < 0x20 || rune == 0x7F) return false;
  }
  if (_tryJsonDecode(plain) != null) return true;
  return RegExp(
    r'^[A-Za-z][A-Za-z0-9_]*=[^&]*(?:&[A-Za-z][A-Za-z0-9_]*=[^&]*)*$',
  ).hasMatch(plain);
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
