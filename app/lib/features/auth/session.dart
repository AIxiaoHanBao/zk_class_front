import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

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
  AiQuota({required this.period, required this.granted, required this.bonus, required this.used, required this.remaining});

  factory AiQuota.fromJson(Map<String, dynamic> j) => AiQuota(
        period: j['period'] as String,
        granted: j['granted'] as int,
        bonus: j['bonus'] as int,
        used: j['used'] as int,
        remaining: j['remaining'] as int,
      );

  final String period;
  final int granted;
  final int bonus;
  final int used;
  final int remaining;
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

  String get displayName => nickname.isNotEmpty ? nickname : username;

  bool hasPerm(String p) => perms.contains('*:*:*') || perms.contains(p);
}

/// 登录状态：null = 未登录
class SessionNotifier extends AsyncNotifier<Me?> {
  ApiClient get _api => ref.read(apiClientProvider);

  @override
  Future<Me?> build() async {
    // 任意接口 401 且刷新失败 → 视为退出登录
    ref.listen(unauthorizedTickProvider, (_, __) => state = const AsyncData(null));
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

  Future<void> login(String username, String password) async {
    final t = await _api.post<Map<String, dynamic>>('/auth/login', {'username': username, 'password': password});
    await _saveTokens(t);
    state = AsyncData(await _fetchMe());
  }

  Future<void> register(String username, String password, String nickname) async {
    final t = await _api.post<Map<String, dynamic>>(
      '/auth/register',
      {'username': username, 'password': password, 'nickname': nickname},
    );
    await _saveTokens(t);
    state = AsyncData(await _fetchMe());
  }

  Future<void> reload() async => state = AsyncData(await _fetchMe());

  Future<void> updatePrivacy({bool? allowAiAnalysis, bool? allowPersonalizedPush}) async {
    await _api.patch<Map<String, dynamic>>('/auth/privacy', {
      if (allowAiAnalysis != null) 'allow_ai_analysis': allowAiAnalysis,
      if (allowPersonalizedPush != null) 'allow_personalized_push': allowPersonalizedPush,
    });
    await reload();
  }

  Future<void> logout() async {
    await ref.read(tokenStorageProvider).clear();
    state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Me?>(SessionNotifier.new);
