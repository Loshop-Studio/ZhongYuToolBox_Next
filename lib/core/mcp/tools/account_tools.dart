import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/user_profile_api.dart';
import '../../../data/models/account.dart';
import '../../../data/models/sms_verification.dart';
import '../../../data/models/user_profile.dart';
import '../../storage/session_manager.dart';

/// 账号 / 学校 / 个人资料类工具。
void registerAccountTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_accounts_list',
      title: '列出本地账号',
      description: '列出 App 内已保存的账号（密码已脱敏），并标出当前账号。',
      category: '账号',
      readOnly: true,
      run: (call) {
        final manager = SessionManager.instance;
        return {
          'current': manager.currentAccount?.id,
          'items': [
            for (final account in manager.accounts)
              {
                'id': account.id,
                'schoolCode': account.schoolCode,
                'schoolName': account.schoolLabel,
                'userName': account.userName,
                'realName': account.realName,
                'userId': account.userId,
                'apiBaseUrl': account.apiBaseUrl,
                'webServer': account.webServer,
                'lastLoginAt': account.lastLoginAt?.toIso8601String(),
                'password': '******',
                'isCurrent': account.id == manager.currentAccount?.id,
              },
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_account_current',
      title: '当前登录账号',
      description: '返回当前登录用户、学校、接口地址与登录是否有效。',
      category: '账号',
      readOnly: true,
      run: (call) {
        final session = SessionManager.instance;
        return {
          'loggedIn': session.isLoggedIn,
          'displayName': session.displayName,
          'schoolLabel': session.schoolLabel,
          'schoolCode': session.session.schoolCode,
          'userName': session.session.userName,
          'userId': session.session.userId,
          'apiBaseUrl': session.session.apiBaseUrl,
          'webServer': session.session.webServer,
          'realName': session.session.realName,
          'photo': session.session.photo,
          'tokenExpire': session.session.tokenExpire?.toIso8601String(),
        };
      },
    ),
    mcpTool(
      name: 'tb_school_discover',
      title: '学校代码发现',
      description: '调用学校发现网关，返回学校名称、接口服务器与网页端地址。',
      category: '账号',
      readOnly: true,
      properties: {'schoolCode': strProp('学校代码，例如 sxz')},
      required: ['schoolCode'],
      run: (call) async {
        final result = await SessionManager.instance.discoverSchool(
          call.requireString('schoolCode', example: 'sxz'),
        );
        return {
          'name': result.name,
          'server': result.server,
          'webServer': result.webServer,
          'lcid': result.lcid,
        };
      },
    ),
    mcpTool(
      name: 'tb_account_login',
      title: '登录并保存账号',
      description:
          '用学校代码 + 用户名 + 密码登录，成功后写入本地账号列表并切换为当前账号。'
          '若服务端判定为新设备（needSmsVerification），会把短信验证码发到账号绑定手机，'
          '并返回 needSmsVerification / userId / mobile；让用户提供验证码后带 smsCode '
          '再调用一次即可完成登录。密码只在本次请求中使用，工具不会回显密码。',
      category: '账号',
      properties: {
        'schoolCode': strProp('学校代码，例如 sxz'),
        'schoolName': strProp('学校名称，可省略（自动从发现接口取）'),
        'userName': strProp('用户名'),
        'password': strProp('密码'),
        'smsCode': strProp('手机收到的短信验证码（新设备首次登录时使用）'),
      },
      required: ['schoolCode', 'userName', 'password'],
      run: (call) async {
        final manager = SessionManager.instance;
        try {
          final account = await manager.login(
            schoolCode: call.requireString('schoolCode', example: 'sxz'),
            schoolName: call.stringOr('schoolName', ''),
            userName: call.requireString('userName'),
            password: call.requireString('password'),
            smsVerificationCode: call.optString('smsCode') ?? '',
          );
          return {
            'ok': true,
            'accountId': account.id,
            'displayName': account.displayName,
            'schoolName': account.schoolLabel,
            'userId': account.userId,
          };
        } on SmsVerificationRequired catch (challenge) {
          final wait = await manager.requestDeviceSmsCode(challenge);
          return _smsChallengeJson(
            challenge,
            waitSeconds: wait,
            tool: 'tb_account_login',
          );
        }
      },
    ),
    mcpTool(
      name: 'tb_account_switch',
      title: '切换账号',
      description:
          '按账号 id 或用户名切换到本地已保存的账号（自动用保存的凭据重新登录）。'
          '若服务端要求新设备短信验证，会先发送验证码并返回 needSmsVerification，'
          '让用户提供验证码后带 smsCode 再调用一次。',
      category: '账号',
      properties: {
        'accountId': strProp('账号 id，可用 tb_accounts_list 查询'),
        'userName': strProp('用户名（accountId 省略时使用）'),
        'smsCode': strProp('手机收到的短信验证码（新设备首次登录时使用）'),
      },
      run: (call) async {
        final manager = SessionManager.instance;
        final id = call.optString('accountId');
        final userName = call.optString('userName');
        Account? account;
        for (final item in manager.accounts) {
          if (id != null ? item.id == id : item.userName == userName) {
            account = item;
            break;
          }
        }
        if (account == null) {
          throw McpToolException('找不到账号，请先调用 tb_accounts_list');
        }
        final ok = await manager.switchAccount(
          account,
          smsVerificationCode: call.optString('smsCode') ?? '',
        );
        if (!ok) {
          final challenge = manager.pendingSmsChallenge;
          if (challenge != null) {
            final wait = await manager.requestDeviceSmsCode(challenge);
            return _smsChallengeJson(
              challenge,
              waitSeconds: wait,
              tool: 'tb_account_switch',
            );
          }
          throw McpToolException(manager.lastError ?? '切换账号失败');
        }
        return {
          'ok': true,
          'accountId': account.id,
          'displayName': manager.displayName,
        };
      },
    ),
    mcpTool(
      name: 'tb_account_logout',
      title: '退出登录',
      description: '清除当前会话 token（保留本地账号，便于下次切换）。',
      category: '账号',
      destructive: true,
      run: (call) async {
        await SessionManager.instance.logout();
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_account_remove',
      title: '删除本地账号',
      description: '从本地账号列表删除一个账号的保存凭据（不会注销服务端账号）。',
      category: '账号',
      destructive: true,
      properties: {'accountId': strProp('账号 id，可用 tb_accounts_list 查询')},
      required: ['accountId'],
      run: (call) async {
        final manager = SessionManager.instance;
        final id = call.requireString('accountId');
        Account? account;
        for (final item in manager.accounts) {
          if (item.id == id) {
            account = item;
            break;
          }
        }
        if (account == null) throw McpToolException('账号不存在：$id');
        await manager.removeAccount(account);
        return {'ok': true, 'removed': id};
      },
    ),
    mcpTool(
      name: 'tb_profile_get',
      title: '获取个人资料',
      description: '读取 zytbapi 个人资料（姓名、班级、学籍号、联系方式等）。',
      category: '账号',
      readOnly: true,
      run: (call) => _profileGet(),
    ),
    mcpTool(
      name: 'tb_profile_update',
      title: '更新个人资料',
      description:
          '更新个人资料中的 姓/名/头像地址，其余字段沿用当前资料。'
          '头像请先调用 tb_gallery_upload 或 tb_dev_oss_upload 得到 URL。',
      category: '账号',
      properties: {
        'surname': strProp('姓'),
        'name': strProp('名'),
        'picture': strProp('头像 URL'),
      },
      run: (call) async {
        final manager = SessionManager.instance;
        final school = manager.session.schoolCode;
        final userId = manager.session.userId;
        final current = await UserProfileApi.getUserInfo(
          school: school,
          userId: userId,
        );
        final surname = call.optString('surname') ?? current.surname;
        final name = call.optString('name') ?? current.name;
        final picture = call.optString('picture') ?? current.pictrue;
        final updated = current.copyWith(
          surname: surname,
          name: name,
          pictrue: picture,
        );
        await UserProfileApi.updateUserInfo(
          school: school,
          userId: userId,
          profile: updated,
          surname: surname,
          name: name,
          picture: picture,
        );
        final account = manager.currentAccount;
        if (account != null) {
          await manager.editAccount(
            account,
            realName: updated.fullName,
            photo: picture,
          );
        }
        return {
          'ok': true,
          'surname': surname,
          'name': name,
          'picture': picture,
          'fullName': updated.fullName,
        };
      },
    ),
  ]);
}

/// 新设备短信验证的结构化返回：告诉调用方验证码发到哪、怎么继续。
Map<String, Object?> _smsChallengeJson(
  SmsVerificationRequired challenge, {
  required int waitSeconds,
  required String tool,
}) {
  final sent = waitSeconds == 0;
  return {
    'ok': false,
    'needSmsVerification': true,
    'userId': challenge.userId,
    'mobile': challenge.mobile,
    'codeSent': sent,
    'resendAfterSeconds': waitSeconds,
    'hint': sent
        ? '短信验证码已发送至 ${challenge.mobileLabel}。请让用户提供验证码，'
              '然后带 smsCode 重新调用 $tool 完成登录。'
        : '验证码 $waitSeconds 秒内刚发送过，请让用户先查收短信；'
              '稍后带 smsCode 调用 $tool，或等待冷却结束后重新调用以重发。',
  };
}

Future<Map<String, Object?>> _profileGet() async {
  final manager = SessionManager.instance;
  final profile = await UserProfileApi.getUserInfo(
    school: manager.session.schoolCode,
    userId: manager.session.userId,
  );
  return _profileJson(profile);
}

Map<String, Object?> _profileJson(UserProfile profile) => {
  'id': profile.id,
  'userName': profile.userName,
  'fullName': profile.fullName,
  'surname': profile.surname,
  'name': profile.name,
  'number': profile.number,
  'gender': profile.gender,
  'classId': profile.classId,
  'className': profile.className,
  'gradeName': profile.gradeName,
  'enterSchoolYear': profile.enterSchoolYear,
  'enterSchoolYearGradeId': profile.enterSchoolYearGradeId,
  'credentialsType': profile.credentialsType,
  'idNumber': profile.idNumber,
  'brithDay': profile.brithDay,
  'birthplace': profile.birthplace,
  'nation': profile.nation,
  'homeAddress': profile.homeAddress,
  'mobile': profile.mobile,
  'telephone': profile.telephone,
  'picture': profile.pictrue,
  'schoolRollState': profile.schoolRollState,
  'state': profile.state,
};
