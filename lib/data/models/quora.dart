class QuoraCatalog {
  QuoraCatalog({
    required this.id,
    required this.name,
    this.hasNewMsgs = false,
    this.newMsgCount = 0,
    this.hasNewPrimaryMsgs = false,
    this.newPrimaryMsgCount = 0,
    this.sort = 0,
  });

  final String id;
  final String name;

  /// 后端字段名是 hasNewMsgs / newMsgCount。
  final bool hasNewMsgs;
  final int newMsgCount;

  /// 后端拼写为 hasNewParimaryMsgs / newParimarMsgCount。
  final bool hasNewPrimaryMsgs;
  final int newPrimaryMsgCount;

  final int sort;

  /// 系统分类（sort == 0）：「讨论中 / 已归档」由后端固定，不能改名、
  /// 删除或参与自定义分类的拖动排序。
  bool get isSystem => sort == 0;

  /// 接口下发的 id 是数字，模型统一存字符串；改名/删除/排序接口要 int。
  int get numericId => int.tryParse(id) ?? 0;

  /// 空名字的分类在官方数据里存在（零宽字符），展示时统一兜底。
  String get displayName => name.trim().isEmpty ? '未命名' : name;

  QuoraCatalog copyWith({String? name, int? sort}) => QuoraCatalog(
    id: id,
    name: name ?? this.name,
    hasNewMsgs: hasNewMsgs,
    newMsgCount: newMsgCount,
    hasNewPrimaryMsgs: hasNewPrimaryMsgs,
    newPrimaryMsgCount: newPrimaryMsgCount,
    sort: sort ?? this.sort,
  );

  factory QuoraCatalog.fromJson(Map<String, dynamic> json) {
    return QuoraCatalog(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      hasNewMsgs: _boolOf(json['hasNewMsgs']),
      newMsgCount: _intOf(json['newMsgCount']),
      hasNewPrimaryMsgs:
          _boolOf(json['hasNewParimaryMsgs']) ||
          _boolOf(json['hasNewPrimaryMsgs']),
      newPrimaryMsgCount: _intOf(
        json['newParimarMsgCount'] ?? json['newPrimaryMsgCount'],
      ),
      sort: _intOf(json['sort']),
    );
  }

  static int _intOf(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static bool _boolOf(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = value?.toString().toLowerCase();
    return text == 'true' || text == '1';
  }
}

/// 分类展示顺序：系统分类（`sort == 0`：讨论中 / 已归档）固定在最前，
/// 自定义分类按 `sort` 升序；`sort` 相同时保持接口返回顺序。
extension QuoraCatalogOrdering on List<QuoraCatalog> {
  List<QuoraCatalog> orderedForDisplay() {
    final system = <QuoraCatalog>[];
    final custom = <QuoraCatalog>[];
    for (final catalog in this) {
      (catalog.isSystem ? system : custom).add(catalog);
    }
    // List.sort 不保证稳定，用原始下标兜底相同 sort 的顺序。
    final indexed = custom.indexed.toList()
      ..sort((a, b) {
        final bySort = a.$2.sort.compareTo(b.$2.sort);
        return bySort != 0 ? bySort : a.$1.compareTo(b.$1);
      });
    return [...system, for (final entry in indexed) entry.$2];
  }

  /// 按当前列表顺序把自定义分类的 `sort` 重排为 1..N（系统分类保持 0），
  /// 与 `AlterQuoraCatalogSortAsync` 的入参格式一致。
  List<QuoraCatalog> withContinuousSort() {
    var next = 1;
    return [
      for (final catalog in this)
        catalog.isSystem ? catalog : catalog.copyWith(sort: next++),
    ];
  }
}

/// 随身答当前学生可用的科目（GetQuoraStudentTopicsAsync）。
class QuoraTopic {
  const QuoraTopic({required this.id, required this.name});

  final int id;
  final String name;

  factory QuoraTopic.fromJson(Map<String, dynamic> json) {
    final rawId = json['topicId'];
    return QuoraTopic(
      id: rawId is num
          ? rawId.toInt()
          : int.tryParse(rawId?.toString() ?? '') ?? 0,
      name: (json['topicName'] ?? '').toString(),
    );
  }
}

/// 随身答「提问」可选的课程（`StudentUser/CoursesSubscribed`）。
///
/// 只有 `allowQuora && state == 1` 的课程才允许发起提问；展示时只需要 [title]。
class QuoraCourse {
  const QuoraCourse({
    required this.id,
    required this.title,
    required this.allowQuora,
    required this.state,
  });

  final String id;
  final String title;
  final bool allowQuora;
  final int state;

  bool get canAsk => allowQuora && state == 1;

  factory QuoraCourse.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawState = json['state'];
    return QuoraCourse(
      id: rawId is num ? rawId.toInt().toString() : (rawId ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      allowQuora: json['allowQuora'] == true,
      state: rawState is num
          ? rawState.toInt()
          : int.tryParse(rawState?.toString() ?? '') ?? 0,
    );
  }
}

class QuoraSession {
  QuoraSession({
    required this.id,
    required this.askUserName,
    required this.askUserPhoto,
    required this.summary,
    required this.snapshot,
    required this.topicName,
    required this.className,
    required this.unRead,
    this.isCollect = false,
  });

  final String id;
  final String askUserName;
  final String askUserPhoto;
  final String summary;
  final String snapshot;
  final String topicName;
  final String className;
  final bool unRead;
  final bool isCollect;

  factory QuoraSession.fromJson(Map<String, dynamic> json) {
    // 随身答会话的未读状态看 primaryUnRead；老数据没有该字段时才回退 unRead。
    final primaryUnRead = json['primaryUnRead'];
    return QuoraSession(
      id: (json['id'] ?? '').toString(),
      askUserName: (json['askUserName'] ?? '').toString(),
      askUserPhoto: (json['askUserPhoto'] ?? '').toString(),
      summary: (json['summary'] ?? '').toString(),
      snapshot: (json['snapshot'] ?? '').toString(),
      topicName: (json['topicName'] ?? '').toString(),
      className: (json['class'] ?? '').toString(),
      // primaryUnRead / unRead 在接口里是 0/1，也兼容 bool / 字符串。
      unRead: QuoraCatalog._boolOf(primaryUnRead ?? json['unRead']),
      isCollect: QuoraCatalog._boolOf(json['isCollect']),
    );
  }
}

/// `Quora/GetSessionById` 的会话详情。
class QuoraSessionInfo {
  const QuoraSessionInfo({
    required this.id,
    required this.askUserId,
    required this.state,
    required this.isCollect,
    required this.sessionRole,
    required this.summary,
  });

  final String id;
  final String askUserId;
  final int state;
  final bool isCollect;
  final int sessionRole;
  final String summary;

  bool get understood => state == 2;

  QuoraSessionInfo copyWith({int? state}) => QuoraSessionInfo(
    id: id,
    askUserId: askUserId,
    state: state ?? this.state,
    isCollect: isCollect,
    sessionRole: sessionRole,
    summary: summary,
  );

  factory QuoraSessionInfo.fromJson(Map<String, dynamic> json) {
    final askUserId = json['askUserId'];
    final state = json['state'];
    final role = json['sessionRole'];
    return QuoraSessionInfo(
      id: (json['id'] ?? '').toString(),
      askUserId: askUserId is num
          ? askUserId.toInt().toString()
          : (askUserId ?? '').toString(),
      state: state is num
          ? state.toInt()
          : int.tryParse(state?.toString() ?? '') ?? 0,
      isCollect: json['isCollect'] == true,
      sessionRole: role is num
          ? role.toInt()
          : int.tryParse(role?.toString() ?? '') ?? 0,
      summary: (json['summary'] ?? '').toString(),
    );
  }
}

class QuoraMessage {
  QuoraMessage({
    required this.id,
    required this.userName,
    required this.sendTime,
    required this.snapshot,
    required this.content,
    required this.isPrimary,
    required this.userPhoto,
    this.userId = '',
    this.roleType = 0,
  });

  final String id;
  final String userName;
  final String sendTime;
  final String snapshot;
  final String content;
  final bool isPrimary;

  /// 消息里的头像；GetMessages 各版本字段名不统一，解析时逐个兜底，
  /// 都取不到时由详情页回退到会话的 askUserPhoto。
  final String userPhoto;

  /// 发送者 id（GetMessages 的 `userId`），用于判断能否删除自己发的回复。
  final String userId;

  /// `roleType`：1 学生、2 老师。
  final int roleType;

  factory QuoraMessage.fromJson(Map<String, dynamic> json) {
    var photo = '';
    for (final key in [
      'userPhoto',
      'photo',
      'picture',
      'headImg',
      'userImg',
      'senderPhoto',
      'askUserPhoto',
      'updateUserPhoto',
    ]) {
      final value = json[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        photo = value.toString();
        break;
      }
    }
    if (photo.isEmpty) {
      final sender = json['senderInfo'];
      if (sender is Map) {
        photo = (sender['picture'] ?? sender['photo'] ?? '').toString();
      }
    }
    final rawUserId = json['userId'];
    final rawRole = json['roleType'];
    return QuoraMessage(
      id: (json['id'] ?? '').toString(),
      userName: (json['userName'] ?? '').toString(),
      sendTime: (json['sendTime'] ?? '').toString(),
      snapshot: (json['snapShot'] ?? json['snapshot'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      isPrimary: json['isPrimary'] == true,
      userPhoto: photo,
      userId: rawUserId is num
          ? rawUserId.toInt().toString()
          : (rawUserId ?? '').toString(),
      roleType: rawRole is num
          ? rawRole.toInt()
          : int.tryParse(rawRole?.toString() ?? '') ?? 0,
    );
  }
}
