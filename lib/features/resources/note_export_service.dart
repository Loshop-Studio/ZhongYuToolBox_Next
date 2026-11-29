import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/app_file_store.dart';
import '../../data/api/note_api.dart';
import '../../data/models/note.dart';
import '../../data/models/note_resource_local_index.dart';
import 'cloud_note_local_document.dart';
import 'cloud_note_pdf_exporter.dart';
import 'cloud_note_text_font.dart';
import 'note_renderer.dart';

/// 云笔记导出（复刻 NoteDetailView 的导出 PDF / 下载笔记）
///
/// PDF 使用本地矢量数据渲染：背景、网格、笔迹、几何图形写成 PDF 路径，
/// 文字以内嵌的笔记字体绘制（可复制/搜索），页内图片按原图嵌入。
/// 只有本地缺少矢量数据的页才回退为整页截图位图。
class NoteExportService {
  NoteExportService._();

  static final Dio _dio = Dio(
    BaseOptions(validateStatus: (_) => true, responseType: ResponseType.bytes),
  );

  static Future<Uint8List> _download(String url) async {
    final response = await _dio.get<dynamic>(url);
    final data = response.data;
    if (data is! List<int> || data.isEmpty) {
      throw ApiException('资源下载失败');
    }
    return Uint8List.fromList(data);
  }

  /// 图片资源的打包条目：zip 根目录、按页命名。
  ///
  /// `第x页_缩略图.后缀` 对应整页截图（resourceType 2），
  /// `第x页_图片n.后缀` 对应页内图片（resourceType 0），n 从 1 开始。
  static List<({NoteResource resource, String name})> imageEntries(
    List<NoteResource> resources,
  ) {
    final byPage = <int, List<NoteResource>>{};
    for (final resource in resources) {
      if (resource.resourceType != 0 && resource.resourceType != 2) continue;
      byPage
          .putIfAbsent(resource.pageIndex, () => <NoteResource>[])
          .add(resource);
    }
    final pages = byPage.keys.toList()..sort();
    final entries = <({NoteResource resource, String name})>[];
    for (final pageIndex in pages) {
      final pageResources = byPage[pageIndex]!;
      final screenshots = pageResources
          .where((resource) => resource.resourceType == 2)
          .toList(growable: false);
      final images = pageResources
          .where((resource) => resource.resourceType != 2)
          .toList(growable: false);
      if (screenshots.isNotEmpty) {
        final shot = screenshots.first;
        entries.add((
          resource: shot,
          name: '第${pageIndex + 1}页_缩略图${_imageExtension(shot.ossImageUrl)}',
        ));
      }
      for (var index = 0; index < images.length; index++) {
        final image = images[index];
        entries.add((
          resource: image,
          name:
              '第${pageIndex + 1}页_图片${index + 1}'
              '${_imageExtension(image.ossImageUrl)}',
        ));
      }
    }
    return entries;
  }

  static String _imageExtension(String url) {
    final path = Uri.tryParse(url)?.path ?? url;
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    if (dot > 0 && dot < name.length - 1) {
      return name.substring(dot).toLowerCase();
    }
    return '.png';
  }

  /// 下载全部图片并打包 zip（根目录平铺，按页编号命名）。
  static Future<Uint8List> buildZip(
    String fileId, {
    void Function(String message)? onProgress,
  }) async {
    final resources = await NoteApi.getResources(fileId, syncLocal: false);
    if (resources.isEmpty) throw ApiException('该笔记没有可下载的资源');
    final entries = imageEntries(resources);
    if (entries.isEmpty) throw ApiException('该笔记没有可下载的图片');

    final archive = Archive();
    var done = 0;
    for (final entry in entries) {
      final url = absoluteResourceUrl(entry.resource.ossImageUrl);
      if (url.isEmpty) continue;
      onProgress?.call('正在下载 ${done + 1}/${entries.length}：${entry.name}');
      try {
        final bytes = await _download(url);
        archive.addFile(ArchiveFile(entry.name, bytes.length, bytes));
      } catch (_) {
        // 单张图片失败不影响整体打包
      }
      done++;
    }
    if (archive.isEmpty) throw ApiException('没有可下载的图片');
    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  /// 生成矢量 PDF
  static Future<Uint8List> buildPdf(
    String fileId, {
    void Function(String message)? onProgress,
  }) async {
    onProgress?.call('正在获取笔记资源…');
    final resources = await NoteApi.getResources(fileId, syncLocal: false);
    if (resources.isEmpty) throw ApiException('该笔记没有可导出的页面');

    // Vector export needs the page databases and pictures, not just previews.
    onProgress?.call('正在同步本地矢量数据…');
    await NoteApi.syncLocalResources(
      resources,
      fileId: fileId,
      waitForAll: true,
    );

    final pages = await _collectPages(
      resources,
      fileId: fileId,
      onProgress: onProgress,
    );
    if (pages.isEmpty) throw ApiException('该笔记没有可导出的内容');

    final font = CloudNoteTextFonts.current;
    final fontData = await CloudNoteTextFonts.fontBytesFor(font);
    if (fontData == null) throw ApiException('缺少笔记字体，无法生成矢量 PDF');

    onProgress?.call('正在生成矢量 PDF…');
    return CloudNotePdfExporter.build(
      pages: pages,
      textFont: font,
      fontData: fontData,
    );
  }

  static Future<List<CloudNotePdfPage>> _collectPages(
    List<NoteResource> resources, {
    required String fileId,
    void Function(String message)? onProgress,
  }) async {
    final pageData = groupNotePages(resources);
    if (pageData.isEmpty) return const <CloudNotePdfPage>[];
    final localPages = await _openLocalPages(resources, fileId: fileId);
    final pages = <CloudNotePdfPage>[];
    for (var index = 0; index < pageData.length; index++) {
      final page = pageData[index];
      onProgress?.call('正在准备第 ${index + 1}/${pageData.length} 页…');
      final localPage = localPages[page.pageNumber];
      if (localPage != null) {
        final pdfPage = await cloudNotePdfPageFromLocalPage(localPage);
        if (pdfPage != null) {
          pages.add(pdfPage);
          continue;
        }
      }
      final url = page.screenshotUrl;
      if (url != null && url.isNotEmpty) {
        try {
          pages.add(
            CloudNotePdfPage.bitmap(await _download(absoluteResourceUrl(url))),
          );
          continue;
        } on Object {
          // Fall through to the "skipped page" message below.
        }
      }
      onProgress?.call('第 ${index + 1} 页缺少可导出内容，已跳过');
    }
    return pages;
  }

  /// 本地页面按 API 页号索引（与预览页一致的目录映射）。
  static Future<Map<int, CloudNoteLocalPage>> _openLocalPages(
    List<NoteResource> resources, {
    required String fileId,
  }) async {
    final index = NoteResourceLocalIndex.fromResources(
      resources,
      fileId: fileId,
    );
    if (index == null) return const <int, CloudNoteLocalPage>{};
    try {
      final root = await AppFileStore.instance.directory();
      final path = [
        root.path,
        'note',
        'filesystem',
        ...index.noteRelativePath.split('/'),
      ].join(Platform.pathSeparator);
      final document = await CloudNoteLocalDocument.open(
        path,
        pageIndicesByVersion: index.pageIndicesByVersion,
      );
      return <int, CloudNoteLocalPage>{
        for (final page in document.pages)
          if (page.pageIndex != null) page.pageIndex! + 1: page,
      };
    } on Object {
      return const <int, CloudNoteLocalPage>{};
    }
  }
}
