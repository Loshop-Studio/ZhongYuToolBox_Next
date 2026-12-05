import 'package:flutter/widgets.dart';

/// 一段带粗体标记的文本。
@immutable
class MarkupSpan {
  const MarkupSpan(this.text, {this.bold = false});

  final String text;
  final bool bold;

  @override
  bool operator ==(Object other) =>
      other is MarkupSpan && other.text == text && other.bold == bold;

  @override
  int get hashCode => Object.hash(text, bold);

  @override
  String toString() => 'MarkupSpan("$text", bold: $bold)';
}

/// 解析服务端文案里的 `*xxx*` 粗体标记。
///
/// - 成对的 `*` 之间渲染为粗体，标记本身不显示；
/// - 落单的 `*`、空标记 `**` 原样保留，避免把正常星号吃掉；
/// - 支持多段粗体与跨行文本。
List<MarkupSpan> parseBoldMarkup(String source) {
  if (source.isEmpty) return const <MarkupSpan>[];

  final spans = <MarkupSpan>[];
  final buffer = StringBuffer();
  var index = 0;

  void flush() {
    if (buffer.isEmpty) return;
    spans.add(MarkupSpan(buffer.toString()));
    buffer.clear();
  }

  while (index < source.length) {
    final start = source.indexOf('*', index);
    if (start < 0) {
      buffer.write(source.substring(index));
      break;
    }
    if (start > index) buffer.write(source.substring(index, start));

    final end = source.indexOf('*', start + 1);
    if (end < 0) {
      // 没有配对的星号，按普通字符处理。
      buffer.write(source.substring(start));
      break;
    }

    final content = source.substring(start + 1, end);
    if (content.isEmpty) {
      // `**` 不构成粗体标记。
      buffer.write('**');
      index = end + 1;
      continue;
    }

    flush();
    spans.add(MarkupSpan(content, bold: true));
    index = end + 1;
  }

  flush();
  return spans;
}

/// 渲染带 `*xxx*` 粗体标记的服务端文案。
///
/// 粗体只加字重、不改颜色，跟随外层 [style]。
class MarkupText extends StatelessWidget {
  const MarkupText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;

  @override
  Widget build(BuildContext context) {
    final spans = parseBoldMarkup(text);
    if (spans.isEmpty) {
      return Text(
        '',
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        softWrap: softWrap,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          for (final span in spans)
            TextSpan(
              text: span.text,
              style: span.bold
                  ? const TextStyle(fontWeight: FontWeight.w700)
                  : null,
            ),
        ],
      ),
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      softWrap: softWrap,
    );
  }
}
