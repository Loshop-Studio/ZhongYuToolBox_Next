import '../../core/util/urls.dart';

/// 云笔记「教师分享」文件的类型。
///
/// 取值来自官方客户端 `com.friday.common.entity.FileType`（1.12.1 反编译结果），
/// 服务端把类型作为整数 `type` 返回，客户端全部按字符串比较：
///
/// | type | 常量 | 含义 |
/// | --- | --- | --- |
/// | 0 | FOLDER | 文件夹 |
/// | 1 | NOTE | 云笔记（旧版） |
/// | 2 | PAGE | 笔记页 |
/// | 3 | PPT | PPT（源文件） |
/// | 4 | WORD | Word（源文件） |
/// | 5 | PDF | PDF（源文件） |
/// | 6 | TXT | 纯文本（源文件） |
/// | 7 | PICTURE | 图片（源文件） |
/// | 8 | VIDEO | 视频（源文件） |
/// | 9 | AUDIO | 音频（源文件） |
/// | 10 | EXCEL | Excel（源文件） |
/// | 11 | MICRO_CLASS | 微课（随身答板式录制包） |
/// | 12 | NEW_NOTE | 云笔记（新版，默认） |
enum ShareFileKind {
  folder(0, '文件夹'),
  note(1, '云笔记'),
  page(2, '笔记页'),
  ppt(3, 'PPT'),
  word(4, 'Word'),
  pdf(5, 'PDF'),
  text(6, '文本'),
  picture(7, '图片'),
  video(8, '视频'),
  audio(9, '音频'),
  excel(10, 'Excel'),
  microClass(11, '微课'),
  newNote(12, '云笔记'),
  unknown(-1, '文件');

  const ShareFileKind(this.code, this.label);

  final int code;
  final String label;

  static ShareFileKind fromCode(int code) {
    for (final kind in values) {
      if (kind.code == code) return kind;
    }
    return unknown;
  }

  /// 三类内容：云笔记、资源包（zip）、源文件。
  bool get isCloudNote => this == note || this == newNote || this == page;

  bool get isMicroClass => this == microClass;

  bool get isSourceFile =>
      this == ppt ||
      this == word ||
      this == pdf ||
      this == text ||
      this == picture ||
      this == video ||
      this == audio ||
      this == excel;
}

/// 教师分享列表里的一个节点（文件或文件夹）。
///
/// 字段与官方 `com.friday.document.model.ShareFile` 一一对应；注意
/// [fileUrl] 对源文件是 OSS 对象键（可能不带域名），对云笔记是资源目录，
/// 对文件夹为空。
class TeacherShareFile {
  const TeacherShareFile({
    required this.fileId,
    required this.fileName,
    required this.fileUrl,
    required this.parentId,
    required this.ownerId,
    required this.ownerName,
    required this.shareTime,
    required this.type,
    this.shareId = 0,
    this.createTime = '',
    this.updateTime = '',
    this.version = 0,
    this.shared = false,
    this.isRecycleBin = false,
    this.expirationTimeStamp = 0,
  });

  final String fileId;
  final String fileName;
  final String fileUrl;
  final String parentId;

  /// 分享者（老师/同学）的账号编号，打开其资源时必须带上。
  final int ownerId;
  final String ownerName;
  final String shareTime;

  /// 官方类型编号，见 [ShareFileKind]。
  final int type;

  final int shareId;
  final String createTime;
  final String updateTime;
  final int version;
  final bool shared;
  final bool isRecycleBin;
  final int expirationTimeStamp;

  ShareFileKind get kind => ShareFileKind.fromCode(type);

  bool get isFolder => type == ShareFileKind.folder.code;

  /// 云笔记（新版 12 / 旧版 1）需要用 Resources 接口按页拉取。
  bool get isCloudNote =>
      type == ShareFileKind.note.code || type == ShareFileKind.newNote.code;

  /// Word / PPT / Excel 在 OSS 上会同时放一份转换后的 PDF。
  bool get isOffice =>
      type == ShareFileKind.ppt.code ||
      type == ShareFileKind.word.code ||
      type == ShareFileKind.excel.code;

  /// 源文件的 OSS 绝对地址；文件夹与无地址节点返回空串。
  String get absoluteUrl => absoluteOssUrl(fileUrl);

  /// `fileUrl` / `fileName` 里的小写扩展名（不含点）。
  String get extension {
    for (final value in [fileUrl, fileName]) {
      final path = Uri.tryParse(value)?.path ?? value;
      final name = path.split('/').last;
      final dot = name.lastIndexOf('.');
      if (dot > 0 && dot < name.length - 1) {
        return name.substring(dot + 1).toLowerCase();
      }
    }
    return '';
  }

  /// 官方客户端约定的「同目录同名 PDF」：office 文件预览时优先下载它，
  /// 404 时再调用 OfficeConvertToPdf 转换服务。
  String? get convertedPdfUrl {
    if (!isOffice) return null;
    final url = absoluteUrl;
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final path = uri.path;
    final dot = path.lastIndexOf('.');
    if (dot <= 0) return null;
    final pdfPath = '${path.substring(0, dot)}.pdf';
    return uri.replace(path: pdfPath, query: null, fragment: null).toString();
  }

  /// 资源包（type 11）的封面图：把 `.zip` 换成 `.jpg`。
  String? get packageCoverUrl {
    if (!kind.isMicroClass) return null;
    final url = absoluteUrl;
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final path = uri.path;
    final dot = path.lastIndexOf('.');
    if (dot <= 0) return null;
    return uri
        .replace(
          path: '${path.substring(0, dot)}.jpg',
          query: null,
          fragment: null,
        )
        .toString();
  }

  /// 展示用副标题：文件夹 / 类型 + 分享时间。
  String get subtitle {
    if (isFolder) return '文件夹';
    final time = shareTime.trim();
    final label = kind.label;
    return time.isEmpty || time.startsWith('1900') ? label : '$label · $time';
  }

  factory TeacherShareFile.fromJson(Map<String, dynamic> json) {
    return TeacherShareFile(
      fileId: (json['fileId'] ?? '').toString(),
      fileName: (json['fileName'] ?? '').toString(),
      fileUrl: (json['fileUrl'] ?? '').toString(),
      parentId: (json['parentId'] ?? '0').toString(),
      ownerId: (json['ownerId'] as num?)?.toInt() ?? 0,
      ownerName: (json['ownerName'] ?? '').toString(),
      shareTime: (json['shareTime'] ?? '').toString(),
      type: (json['type'] as num?)?.toInt() ?? ShareFileKind.unknown.code,
      shareId: (json['shareId'] as num?)?.toInt() ?? 0,
      createTime: (json['createTime'] ?? '').toString(),
      updateTime: (json['updateTime'] ?? '').toString(),
      version: (json['version'] as num?)?.toInt() ?? 0,
      shared: json['shared'] == true,
      isRecycleBin: json['isRecycleBin'] == true,
      expirationTimeStamp: (json['expirationTimeStamp'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 「教师分享」里的老师条目（`SuperShare/RetrieveTeachers`）。
class TeacherShareTeacher {
  const TeacherShareTeacher({
    required this.teacherId,
    required this.teacherName,
    this.picture = '',
    this.updateTime = '',
  });

  final int teacherId;
  final String teacherName;

  /// 头像地址，可能为空。
  final String picture;

  /// 该老师最近一次分享的时间。
  final String updateTime;

  factory TeacherShareTeacher.fromJson(Map<String, dynamic> json) {
    return TeacherShareTeacher(
      teacherId: (json['teacherId'] as num?)?.toInt() ?? 0,
      teacherName: (json['teacherName'] ?? '').toString(),
      picture: (json['picture'] ?? '').toString(),
      updateTime: (json['updateTime'] ?? '').toString(),
    );
  }
}
