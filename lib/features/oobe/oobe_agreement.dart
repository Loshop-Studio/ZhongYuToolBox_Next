import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

/// App 内的《中育Toolbox 客户端安装协议》。
///
/// 正文来自安装包里的同一份 `installer/c.rtf`：由
/// `tool/legal/build_agreement.py` 预生成到 `assets/legal/client_agreement.txt`，
/// 运行时只读这份 asset，不解析 RTF。
class OobeAgreement {
  OobeAgreement._();

  static const String assetPath = 'assets/legal/client_agreement.txt';

  /// 正文的行块类型。
  static const String sectionPrefix = '## ';
  static const String bulletPrefix = '- ';

  /// 协议正文是静态资源，读一次就缓存（引导预览和完整协议页共用）。
  static AgreementDocument? _cached;

  static Future<AgreementDocument> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    final raw = await rootBundle.loadString(assetPath);
    final document = AgreementDocument.parse(raw);
    _cached = document;
    return document;
  }
}

/// 协议文档：标题 + 元信息（版本 / 生效日期 / 联系方式）+ 章节。
class AgreementDocument {
  const AgreementDocument({
    required this.title,
    required this.meta,
    required this.sections,
  });

  final String title;

  /// 首页的几行键值信息（`版本`、`生效日期`、`项目主页`…）。
  final List<AgreementMeta> meta;
  final List<AgreementSection> sections;

  /// `版本` 那一行的值，例如 `2.0`。
  String get version {
    for (final item in meta) {
      if (item.label == '版本') return item.value;
    }
    return '';
  }

  /// `生效日期` 那一行的值。
  String get effectiveDate {
    for (final item in meta) {
      if (item.label == '生效日期') return item.value;
    }
    return '';
  }

  /// 章节标题列表（`引言`、`第一条 定义`…）。
  List<String> get headings => [for (final section in sections) section.heading];

  static AgreementDocument parse(String raw) {
    final title = <String>[];
    final meta = <AgreementMeta>[];
    final sections = <AgreementSection>[];
    var currentHeading = '';
    var currentBlocks = <AgreementBlock>[];

    void flushSection() {
      if (currentHeading.isEmpty) return;
      sections.add(
        AgreementSection(heading: currentHeading, blocks: currentBlocks),
      );
      currentBlocks = <AgreementBlock>[];
    }

    for (final rawLine in raw.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      // 生成脚本写在文件末尾的说明，不参与渲染
      if (line.startsWith('//')) continue;

      if (line.startsWith(OobeAgreement.sectionPrefix)) {
        flushSection();
        currentHeading = line.substring(OobeAgreement.sectionPrefix.length)
            .trim();
        continue;
      }

      if (currentHeading.isEmpty) {
        // 章节之前：第一行是标题，其余是键值信息
        if (title.isEmpty) {
          title.add(line);
          continue;
        }
        final separator = line.indexOf(RegExp('[:：]'));
        if (separator > 0) {
          meta.add(
            AgreementMeta(
              label: line.substring(0, separator).trim(),
              value: line.substring(separator + 1).trim(),
            ),
          );
        } else {
          meta.add(AgreementMeta(label: '', value: line));
        }
        continue;
      }

      if (line.startsWith(OobeAgreement.bulletPrefix)) {
        currentBlocks.add(
          AgreementBlock(
            kind: AgreementBlockKind.bullet,
            text: line.substring(OobeAgreement.bulletPrefix.length).trim(),
          ),
        );
      } else if (line.startsWith('特别提示')) {
        currentBlocks.add(
          AgreementBlock(kind: AgreementBlockKind.notice, text: line),
        );
      } else {
        currentBlocks.add(
          AgreementBlock(kind: AgreementBlockKind.paragraph, text: line),
        );
      }
    }
    flushSection();

    return AgreementDocument(
      title: title.isEmpty ? '中育Toolbox 客户端安装协议' : title.first,
      meta: meta,
      sections: sections,
    );
  }
}

class AgreementMeta {
  const AgreementMeta({required this.label, required this.value});

  final String label;
  final String value;
}

class AgreementSection {
  const AgreementSection({required this.heading, required this.blocks});

  final String heading;
  final List<AgreementBlock> blocks;
}

enum AgreementBlockKind { paragraph, bullet, notice }

class AgreementBlock {
  const AgreementBlock({required this.kind, required this.text});

  final AgreementBlockKind kind;
  final String text;
}

/// 协议正文渲染：分段 + 小标题 + 条目，不依赖 markdown 包。
class AgreementBody extends StatelessWidget {
  const AgreementBody({
    super.key,
    required this.document,
    this.padding = const EdgeInsets.fromLTRB(18, 18, 18, 20),
    this.maxSections,
    this.compactMeta = false,
  });

  final AgreementDocument document;
  final EdgeInsets padding;

  /// 只渲染前 N 个章节（第 2 步的预览用）。
  final int? maxSections;

  /// 预览里只用一行「版本 · 生效日期」，把纵向空间留给正文；
  /// 完整协议页仍然把联系方式等元信息全列出来。
  final bool compactMeta;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final sections = maxSections == null
        ? document.sections
        : document.sections.take(maxSections!).toList();

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            document.title,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          if (compactMeta)
            Text(
              '版本 ${document.version} · 生效日期 ${document.effectiveDate}',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            for (final item in document.meta)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  item.label.isEmpty
                      ? item.value
                      : '${item.label}：${item.value}',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ),
          const SizedBox(height: 14),
          for (final section in sections) ...[
            Text(
              section.heading,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            for (final block in section.blocks) _buildBlock(context, block),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildBlock(BuildContext context, AgreementBlock block) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final style = textTheme.bodySmall?.copyWith(height: 1.75);

    switch (block.kind) {
      case AgreementBlockKind.bullet:
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1, right: 6),
                child: Text('·', style: style),
              ),
              Expanded(child: Text(block.text, style: style)),
            ],
          ),
        );
      case AgreementBlockKind.notice:
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            block.text,
            style: style?.copyWith(color: scheme.onSecondaryContainer),
          ),
        );
      case AgreementBlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(block.text, style: style),
        );
    }
  }
}

/// 完整协议只读页：引导里的「查看完整协议」、设置页的「用户协议」都走这里。
class AgreementPage extends StatelessWidget {
  const AgreementPage({super.key});

  /// 路由地址，与 [OobePage.route] 同前缀，引导门禁会放行。
  static const String route = '/oobe/agreement';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('用户协议'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: FutureBuilder<AgreementDocument>(
            future: OobeAgreement.load(),
            builder: (context, snapshot) {
              final document = snapshot.data;
              if (document == null) {
                return Center(
                  child: snapshot.hasError
                      ? Text(
                          '协议读取失败：${snapshot.error}',
                          style: TextStyle(color: scheme.error),
                        )
                      : const CircularProgressIndicator(),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
                children: [
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: AgreementBody(document: document),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '本协议从即日起生效（v${document.version}，'
                      '最后一次修改日期 ${document.effectiveDate}）。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
