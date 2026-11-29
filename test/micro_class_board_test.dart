import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zy_board_renderer/src/codec/board_file.dart';

/// 验证「微课」zip（type 11）能被随身答那套画板渲染器直接解析。
///
/// ```powershell
/// $env:MICRO_CLASS_ZIP = "build\api_probe\microclass.zip"
/// flutter test test\micro_class_board_test.dart
/// ```
void main() {
  final path = Platform.environment['MICRO_CLASS_ZIP'] ?? '';

  test('微课 zip 按画板包解析出一页板书', () {
    final bytes = File(path).readAsBytesSync();
    final archive = BoardArchive.open('micro-class.zip', bytes);

    expect(archive.entries, isNotEmpty, reason: '至少要识别出一个页面');
    final page = archive.current;
    expect(page.format, BoardFormat.pageSnapshot);
    expect(page.size.width, greaterThan(0));
    expect(page.size.height, greaterThan(0));

    // 有录音的微课带时间轴/回放；示例包没有录音，只静态显示板书快照。
    final blackboard = page as BlackboardPage;
    // ignore: avoid_print
    print(
      'replay.available=${blackboard.replay.available} '
      'audioDurationMs=${blackboard.pageAudio.durationMs}',
    );
  }, skip: path.isEmpty ? '设置 MICRO_CLASS_ZIP 后运行' : false);
}
