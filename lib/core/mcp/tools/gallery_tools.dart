import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/oss_api.dart';
import '../../../data/api/picture_api.dart';
import '../../../data/models/picture.dart';
import '../../storage/session_manager.dart';
import '../../util/formatters.dart';
import '../../watermark/watermark_service.dart';

/// 图库类工具。
void registerGalleryTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_gallery_list',
      title: '列出图库图片',
      description: '分页列出图库图片（默认不含回收站），返回图片地址、名称、大小与时间。',
      category: '图库',
      readOnly: true,
      properties: {
        'recycle': boolProp('是否查看回收站'),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'max': intProp('本次返回条数', defaultValue: 30, minimum: 1, maximum: 200),
      },
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final max = call.intOr('max', 30);
        final result = await PictureApi.getPictures(
          recycle: call.boolOr('recycle'),
          skip: skip,
          maxResultCount: max,
        );
        return pageData(
          items: [for (final item in result.items) _pictureJson(item)],
          total: result.total,
          skip: skip,
          max: max,
        );
      },
    ),
    mcpTool(
      name: 'tb_gallery_upload',
      title: '上传图片到图库',
      description:
          '把本机图片（path）或 Base64 图片上传到 OSS 并登记进图库。'
          '图片会带白水印（与 App 内上传一致）。',
      category: '图库',
      properties: {
        'path': strProp('本机图片路径，例如 C:\\Users\\me\\Pictures\\a.png'),
        'base64': strProp('图片 Base64（可带 data:image/...;base64, 前缀）'),
        'name': strProp('文件名，省略自动生成'),
        'mime': strProp('MIME 类型，省略按扩展名推断'),
      },
      run: (call) async {
        final binary = await readBinaryArg(
          call,
          fallbackName: 'image-${DateTime.now().millisecondsSinceEpoch}.png',
        );
        final mime = call.optString('mime') ?? mimeTypeOf(binary.name);
        final session = SessionManager.instance;
        // 与 App 内上传保持一致：先把当前学校 / 账号信息压进图片白水印。
        final stamped = await WatermarkService.stampImage(
          binary.bytes,
          fileName: binary.name,
          userId: session.session.userId,
          schoolCode: session.session.schoolCode,
        );
        final uploadName = _withExtension(binary.name, stamped.extension);
        final userId = session.session.userId.isNotEmpty
            ? session.session.userId
            : await OssApi.fetchUserId();
        final url = await OssApi.uploadBytes(
          bytes: stamped.bytes,
          fileName: uploadName,
          userId: userId,
          fc: 'note_v2',
          mime: stamped.stamped ? stamped.mime : mime,
        );
        final segments = Uri.parse(url).pathSegments;
        final nonce = segments.length >= 2
            ? segments[segments.length - 2]
            : OssApi.generateNonce();
        await PictureApi.addPicture(
          url,
          nonce,
          formatFileSize(stamped.bytes.length),
        );
        return {
          'ok': true,
          'url': url,
          'name': uploadName,
          'nonce': nonce,
          'bytes': stamped.bytes.length,
          'mime': stamped.stamped ? stamped.mime : mime,
          'watermarked': stamped.stamped,
        };
      },
    ),
    mcpTool(
      name: 'tb_gallery_trash',
      title: '图库图片移入回收站',
      description: '把一个或多个图库图片移入回收站。',
      category: '图库',
      destructive: true,
      properties: {'ids': arrayProp('图片 id 列表')},
      required: ['ids'],
      run: (call) async {
        final ids = call.requireStringList('ids');
        await PictureApi.moveToRecycleBin(ids);
        return {'ok': true, 'count': ids.length};
      },
    ),
    mcpTool(
      name: 'tb_gallery_delete',
      title: '彻底删除图库图片',
      description: '彻底删除回收站里的图片（不可恢复）。',
      category: '图库',
      destructive: true,
      properties: {'ids': arrayProp('图片 id 列表')},
      required: ['ids'],
      run: (call) async {
        final ids = call.requireStringList('ids');
        await PictureApi.deletePermanently(ids);
        return {'ok': true, 'count': ids.length};
      },
    ),
  ]);
}

Map<String, Object?> _pictureJson(PictureItem item) => {
  'id': item.id,
  'name': item.name,
  'url': item.picture,
  'size': item.size,
  'sizeText': item.sizeText,
  'createTime': item.createTime,
};

String _withExtension(String name, String extension) {
  final dot = name.lastIndexOf('.');
  final base = dot > 0 ? name.substring(0, dot) : name;
  return '$base.$extension';
}
