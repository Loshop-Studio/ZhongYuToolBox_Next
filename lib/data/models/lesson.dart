/// 优客畅学课程（在学课程 / 公开课程列表共用）。
class LessonCourse {
  LessonCourse({
    required this.id,
    required this.title,
    required this.cover,
    required this.progress,
    required this.subjectName,
    required this.status,
    this.userName = '',
    this.levelName = '',
    this.gradeName = '',
    this.isPublic = false,
    this.learning = 0,
    this.likes = 0,
  });

  final int id;
  final String title;
  final String cover;
  final num progress;
  final String subjectName;
  final int status;

  /// 授课老师（公开课程列表返回）。
  final String userName;
  final String levelName;
  final String gradeName;
  final bool isPublic;

  /// 学习人数（公开课程列表返回）。
  final int learning;
  final int likes;

  factory LessonCourse.fromJson(Map<String, dynamic> json) {
    return LessonCourse(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      progress: (json['progress'] as num?) ?? 0,
      subjectName: (json['subjectName'] ?? '').toString(),
      status: (json['status'] as num?)?.toInt() ?? 0,
      userName: (json['userName'] ?? '').toString(),
      levelName: (json['levelName'] ?? '').toString(),
      gradeName: (json['gradeName'] ?? '').toString(),
      isPublic: json['isPublic'] == true,
      learning: (json['learning'] as num?)?.toInt() ?? 0,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 课程详情（`Learn/CourseDetail`）。
///
/// `isLearning` 表示当前用户是否已订阅 / 在学；公开课程在 `isLearning` 为
/// false 时只能看目录，需要先订阅。`isSupervised` 表示课程已绑定老师，
/// 此时不能取消订阅。
class LessonCourseDetail {
  const LessonCourseDetail({
    required this.id,
    required this.title,
    required this.cover,
    required this.userName,
    required this.description,
    required this.subjectName,
    required this.levelName,
    required this.gradeName,
    required this.progress,
    required this.learning,
    required this.likes,
    required this.status,
    required this.isPublic,
    required this.isLearning,
    required this.isSupervised,
    required this.isSuperviser,
    required this.catalogs,
  });

  final int id;
  final String title;
  final String cover;
  final String userName;
  final String description;
  final String subjectName;
  final String levelName;
  final String gradeName;
  final num progress;
  final int learning;
  final int likes;
  final int status;
  final bool isPublic;
  final bool isLearning;
  final bool isSupervised;
  final bool isSuperviser;
  final List<LessonCatalog> catalogs;

  /// 公开课程未订阅：目录可见但章节不可进入。
  bool get locked => isPublic && !isLearning;

  /// 课程归属描述，例如「高中 · 高二 · 化学」。
  String get metaText => [
    levelName,
    gradeName,
    subjectName,
  ].map((value) => value.trim()).where((value) => value.isNotEmpty).join(' · ');

  factory LessonCourseDetail.fromJson(Map<String, dynamic> json) {
    final catalogs = json['catalogs'];
    return LessonCourseDetail(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      userName: (json['userName'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      subjectName: (json['subjectName'] ?? '').toString(),
      levelName: (json['levelName'] ?? '').toString(),
      gradeName: (json['gradeName'] ?? '').toString(),
      progress: (json['progress'] as num?) ?? 0,
      learning: (json['learning'] as num?)?.toInt() ?? 0,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      status: (json['status'] as num?)?.toInt() ?? 0,
      isPublic: json['isPublic'] == true,
      isLearning: json['isLearning'] == true,
      isSupervised: json['isSupervised'] == true,
      isSuperviser: json['isSuperviser'] == true,
      catalogs: catalogs is List
          ? catalogs
                .whereType<Map>()
                .map(
                  (e) => LessonCatalog.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : <LessonCatalog>[],
    );
  }

  LessonCourseDetail copyWith({bool? isLearning, bool? isSupervised}) {
    return LessonCourseDetail(
      id: id,
      title: title,
      cover: cover,
      userName: userName,
      description: description,
      subjectName: subjectName,
      levelName: levelName,
      gradeName: gradeName,
      progress: progress,
      learning: learning,
      likes: likes,
      status: status,
      isPublic: isPublic,
      isLearning: isLearning ?? this.isLearning,
      isSupervised: isSupervised ?? this.isSupervised,
      isSuperviser: isSuperviser,
      catalogs: catalogs,
    );
  }
}

class LessonCatalog {
  LessonCatalog({
    required this.id,
    required this.title,
    required this.isLeaf,
    required this.children,
  });

  final String id;
  final String title;
  final bool isLeaf;
  final List<LessonCatalog> children;

  factory LessonCatalog.fromJson(Map<String, dynamic> json) {
    final children = json['children'];
    return LessonCatalog(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      isLeaf:
          json['isLeaf'] == true ||
          children == null ||
          (children is List && children.isEmpty),
      children: children is List
          ? children
                .whereType<Map>()
                .map(
                  (e) => LessonCatalog.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : <LessonCatalog>[],
    );
  }
}
