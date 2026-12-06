/// 全局常量中心（对应旧项目 src/config/index.ts）
class AppConfig {
  AppConfig._();

  static const String appName = '中育Toolbox';
  static const String appVersion = '1.5.3';

  /// 本地调试用的版本号覆盖（`--dart-define=TB_VERSION=1.4.0`）。
  /// dev 分支上的 appVersion 是占位 9.9.9，比服务端真实版本还"新"，
  /// 会导致检查更新永远判定"已是最新"；调试更新流程时用它把版本号压回真实值。
  /// 正式包不传这个 define，行为不变。
  static const String _versionOverride = String.fromEnvironment('TB_VERSION');

  /// 参与版本比较的实际版本号
  static String get effectiveVersion =>
      _versionOverride.isEmpty ? appVersion : _versionOverride;

  /// 更新通道：stable / dev（由构建参数注入，运行时不可切换）
  static const String channel = String.fromEnvironment(
    'TB_CHANNEL',
    defaultValue: 'stable',
  );

  static bool get isDev => channel == 'dev';

  /// 界面上显示的名称：dev 构建叫 Toolbox Dev
  static String get brandName => isDev ? 'Toolbox Dev' : appName;

  /// 官网下载页（iOS / macOS 无法自助更新时跳转）
  static const String downloadPage = 'https://zytb.loshop.com.cn';

  /// 学校发现网关
  static const String discoveryBase =
      'https://hagateway.zykj.org/api/discovery';

  /// 未登录时的兜底 API 地址（登录后会替换为当前学校 server）
  static const String defaultApiBaseUrl = 'http://sxz.api.zykj.org';

  /// 个人信息等 zytbapi 扩展接口网关。
  static const String workerApiBaseUrl = 'https://worker.loshop.com.cn';

  /// 云笔记资源 OSS 前缀
  static const String ossBase =
      'http://friday-note.oss-cn-hangzhou.aliyuncs.com/';

  /// 优客畅学平板端 Web（章节内容用官方页面渲染，比接口 + HTML 更完整）
  static const String lessonPadBase = 'http://ykcx-pad.school.zykj.org/';

  /// alicdn 图片域名替换规则（复刻 proxyImgSrc）
  static const String alicdnHost = 'http://sxz.alicdn.zykj.org/';
  static const String ossImageHost =
      'https://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/';

  static const String supportQqGroup = '1067807011';
  static const String projectUrl = 'https://github.com/Loshop-Studio';

  /// 预设学校（其它学校通过 discover 解析）
  ///
  static const List<SchoolPreset> schoolPresets = [
    SchoolPreset(code: 'sxz', name: '省锡中'),
    SchoolPreset(code: 'sxzbh', name: '省锡中滨湖分校'),
    SchoolPreset(code: 'bjbsz', name: '北京80中学'),
    SchoolPreset(code: 'sxzxx', name: '江苏省锡山高级中学锡西分校'),
    SchoolPreset(code: 'sxzsyxx', name: '匡园双语学校'),
    SchoolPreset(code: 'nswgy', name: '深圳市南山外国语学校'),
    SchoolPreset(code: 'szgy', name: '苏州国裕外语学校'),
  ];
}

class SchoolPreset {
  const SchoolPreset({required this.code, required this.name});

  final String code;
  final String name;

  String get displayName => name.isNotEmpty ? name : code.toUpperCase();
}

/// 中育 AES 密钥（复刻 index.js generateAesKey）：按当天日期动态生成 16 字符 key
String generateZyAesKey() => generateZyAesKeyFor(DateTime.now());

/// 按指定日期生成云笔记 AES key。
///
/// 密钥与加密当天绑定，调试历史流量（例如昨天的接口密文）时需要传入那一天。
String generateZyAesKeyFor(DateTime date) {
  const table = ":F0wKU!Qg3}UkbW+w[:9|D3-5h=:T;7t#_GZ4#G;~ZNSq{8;}QIP>'{q.lje";
  final year = date.year;
  final month = date.month;
  final day = date.day;

  final mixed = 33 + day * month * 33;
  final head = String.fromCharCode((mixed % 94) + 33);
  final tailIndex = day + month;
  final tail = tailIndex < table.length
      ? table[tailIndex]
      : table[table.length - 1];

  final offset = (year * month * day) % table.length;
  final rotated = table.substring(offset) + table.substring(0, offset);
  final middle = rotated.substring(0, 14);

  return '$head$middle$tail';
}
