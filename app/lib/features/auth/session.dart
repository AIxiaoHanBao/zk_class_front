import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../offline/downloads.dart';

/// 后台配置的 App 入口（菜单管理 → App 用户端入口）
class AppMenu {
  AppMenu({required this.id, required this.name, required this.path, required this.icon, required this.perms});

  factory AppMenu.fromJson(Map<String, dynamic> j) => AppMenu(
        id: j['id'] as int,
        name: j['name'] as String,
        path: j['path'] as String,
        icon: j['icon'] as String? ?? '',
        perms: j['perms'] as String? ?? '',
      );

  final int id;
  final String name;
  final String path;
  final String icon;
  final String perms;
}

class AiQuota {
  AiQuota({
    required this.period,
    required this.granted,
    required this.bonus,
    required this.used,
    required this.remaining,
    this.school,
  });

  factory AiQuota.fromJson(Map<String, dynamic> j) => AiQuota(
        period: j['period'] as String,
        granted: j['granted'] as int,
        bonus: j['bonus'] as int,
        used: j['used'] as int,
        remaining: j['remaining'] as int,
        school: j['source'] == 'school' ? j['school'] as String? : null,
      );

  final String period;
  final int granted;
  final int bonus;
  final int used;
  final int remaining;
  final String? school; // 在开了点数池的学校里：扣的是学校的点数
}

class TenantBrief {
  TenantBrief({required this.id, required this.code, required this.name});

  factory TenantBrief.fromJson(Map<String, dynamic> j) =>
      TenantBrief(id: j['id'] as int, code: j['code'] as String, name: j['name'] as String);

  final int id;
  final String code;
  final String name;
}

class Me {
  Me({
    required this.id,
    required this.username,
    required this.nickname,
    required this.roles,
    required this.perms,
    required this.menus,
    required this.planName,
    required this.storageQuotaBytes,
    required this.quota,
    required this.allowAiAnalysis,
    required this.allowPersonalizedPush,
    required this.agreementVersion,
    required this.agreementAgreed,
    required this.tenant,
    required this.tenants,
    this.mustChangePassword = false,
  });

  factory Me.fromJson(Map<String, dynamic> j) {
    final user = j['user'] as Map<String, dynamic>;
    final membership = j['membership'] as Map<String, dynamic>;
    return Me(
      id: user['id'] as int,
      username: user['username'] as String,
      nickname: (user['nickname'] as String?) ?? '',
      roles: List<String>.from(j['roles'] as List),
      perms: Set<String>.from(j['perms'] as List),
      menus: (j['menus'] as List).map((e) => AppMenu.fromJson(e as Map<String, dynamic>)).toList(),
      planName: membership['name'] as String,
      storageQuotaBytes: membership['storage_quota_bytes'] as int,
      quota: AiQuota.fromJson(j['ai_quota'] as Map<String, dynamic>),
      allowAiAnalysis: user['allow_ai_analysis'] as bool? ?? false,
      allowPersonalizedPush: user['allow_personalized_push'] as bool? ?? false,
      agreementVersion: (j['agreement'] as Map<String, dynamic>?)?['version'] as String? ?? '',
      agreementAgreed: (j['agreement'] as Map<String, dynamic>?)?['agreed'] as bool? ?? true,
      mustChangePassword: user['must_change_password'] as bool? ?? false,
      tenant: switch ((j['tenant'] as Map<String, dynamic>?)?['current']) {
        final Map<String, dynamic> t => TenantBrief.fromJson(t),
        _ => null,
      },
      tenants: [
        for (final t in ((j['tenant'] as Map<String, dynamic>?)?['mine'] as List? ?? const []))
          TenantBrief.fromJson(t as Map<String, dynamic>),
      ],
    );
  }

  final int id;
  final String username;
  final String nickname;
  final List<String> roles;
  final Set<String> perms;
  final List<AppMenu> menus;
  final String planName;
  final int storageQuotaBytes;
  final AiQuota quota;
  final bool allowAiAnalysis;
  final bool allowPersonalizedPush;
  final String agreementVersion;
  final bool agreementAgreed; // 没同意过当前版本的用户协议：打开 App 时请用户确认
  final TenantBrief? tenant; // 当前学校（空 = 个人空间）
  final List<TenantBrief> tenants; // 我加入的学校
  final bool mustChangePassword; // 初始密码（批量导入 / 管理员重置）：先改密码才能用

  String get displayName => nickname.isNotEmpty ? nickname : username;

  bool hasPerm(String p) => perms.contains('*:*:*') || perms.contains(p);
}

/// 登录状态：null = 未登录
class SessionNotifier extends AsyncNotifier<Me?> {
  ApiClient get _api => ref.read(apiClientProvider);

  @override
  Future<Me?> build() async {
    // 任意接口 401 且刷新失败 → 视为退出登录
    ref.listen(unauthorizedTickProvider, (_, _) => state = const AsyncData(null));
    final token = await ref.read(tokenStorageProvider).access;
    if (token == null) return null;
    try {
      return await _fetchMe();
    } on ApiException catch (e) {
      if (e.unauthorized) return null;
      rethrow;
    }
  }

  Future<Me> _fetchMe() async =>
      Me.fromJson(await _api.get<Map<String, dynamic>>('/auth/me', query: {'client': 'app'}));

  Future<void> _saveTokens(Map<String, dynamic> t) =>
      ref.read(tokenStorageProvider).save(t['access_token'] as String, t['refresh_token'] as String);

  /// agree：登录页勾选了同意协议（还没同意过的账号会记录下来）
  Future<void> login(String username, String password, {bool agree = false}) async {
    final t = await _api.post<Map<String, dynamic>>(
      '/auth/login',
      {'username': username, 'password': password, 'agree': agree},
    );
    await _saveTokens(t);
    state = AsyncData(await _fetchMe());
  }

  /// 注册必须同意用户协议；allowAiAnalysis 默认开启，用户可以取消勾选
  Future<void> register(String username, String password, String nickname, {bool allowAiAnalysis = true}) async {
    final t = await _api.post<Map<String, dynamic>>('/auth/register', {
      'username': username,
      'password': password,
      'nickname': nickname,
      'agree': true,
      'allow_ai_analysis': allowAiAnalysis,
    });
    await _saveTokens(t);
    state = AsyncData(await _fetchMe());
  }

  Future<void> agree(String version, bool allowAiAnalysis) async {
    await _api.post<Map<String, dynamic>>('/auth/agree', {'version': version, 'allow_ai_analysis': allowAiAnalysis});
    await reload();
  }

  Future<void> reload() async => state = AsyncData(await _fetchMe());

  /// 改密码：其他设备下线，本机换成新的登录凭证
  Future<void> changePassword(String oldPassword, String newPassword) async {
    final t = await _api.post<Map<String, dynamic>>(
      '/auth/change-password',
      {'old_password': oldPassword, 'new_password': newPassword},
    );
    await _saveTokens(t);
    await reload();
  }

  Future<void> updatePrivacy({bool? allowAiAnalysis, bool? allowPersonalizedPush}) async {
    await _api.patch<Map<String, dynamic>>('/auth/privacy', {
      'allow_ai_analysis': ?allowAiAnalysis,
      'allow_personalized_push': ?allowPersonalizedPush,
    });
    await reload();
  }

  Future<void> logout() async {
    await ref.read(tokenStorageProvider).clear();
    await ref.read(offlineStoreProvider).clearAll(); // 换账号登录不能看到上一个人的离线数据
    await ref.read(downloadsProvider.notifier).removeAll();
    state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Me?>(SessionNotifier.new);
