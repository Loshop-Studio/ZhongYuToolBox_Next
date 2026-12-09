import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/oobe/oobe_agreement.dart';
import 'package:zhongyu_toolbox/features/oobe/oobe_store.dart';

/// 协议 asset 是 `installer/c.rtf` 的生成物（见 tool/legal/build_agreement.py），
/// 这里钉住「App 内协议」的关键事实，避免重新生成时把正文或版本号弄丢。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AgreementDocument document;

  setUpAll(() async {
    final raw = await rootBundle.loadString(OobeAgreement.assetPath);
    document = AgreementDocument.parse(raw);
  });

  test('标题、版本、生效日期都在', () {
    expect(document.title, contains('中育Toolbox'));
    expect(document.title, contains('协议'));
    expect(document.version, isNotEmpty);
    expect(document.effectiveDate, isNotEmpty);
  });

  test('版本号与 OobeStore 记录的当前版本一致', () {
    expect(
      document.version,
      OobeStore.agreementVersion,
      reason: '版本不一致会导致用户每次启动都被要求重新同意',
    );
  });

  test('十四条正文都在，且引言单独成节', () {
    final headings = document.headings;
    expect(headings.first, '引言');
    for (var i = 1; i <= 14; i++) {
      expect(
        headings.any((h) => h.startsWith('第${_cn(i)}条')),
        isTrue,
        reason: '缺少第${_cn(i)}条',
      );
    }
    expect(headings.length, 15);
  });

  test('没有残留的 RTF 控制字或生成脚本注释', () {
    final raw = StringBuffer();
    for (final section in document.sections) {
      raw.write(section.heading);
      for (final block in section.blocks) {
        raw.write(block.text);
      }
    }
    final text = raw.toString();
    expect(text.contains(r'\par'), isFalse);
    expect(text.contains('HYPERLINK'), isFalse);
    expect(text.contains('//'), isFalse);
    expect(text.contains('\\'), isFalse);
  });

  test('正文里能读到关键条款（防止空文件 / 截断）', () {
    final text = StringBuffer();
    for (final section in document.sections) {
      text.write(section.heading);
      for (final block in section.blocks) {
        text.write(block.text);
      }
    }
    final body = text.toString();
    expect(body, contains('免责声明'));
    expect(body, contains('未成年人'));
    expect(body, contains('隐私'));
    expect(body.length, greaterThan(3000));
  });

  test('条目型条款被解析成 bullet', () {
    final useRestriction = document.sections.firstWhere(
      (section) => section.heading.startsWith('第四条'),
    );
    final bullets = useRestriction.blocks.where(
      (block) => block.kind == AgreementBlockKind.bullet,
    );
    expect(bullets.length, greaterThanOrEqualTo(3));
  });
}

String _cn(int n) {
  const digits = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];
  if (n < 10) return digits[n];
  if (n < 20) return n == 10 ? '十' : '十${digits[n % 10]}';
  return digits[n ~/ 10] + '十' + (n % 10 == 0 ? '' : digits[n % 10]);
}
