import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

/// 会员中心（§11.3）：当前档位、到期时间、兑换码开通、超额宽限期、存储整理。

class MemberPlan {
  MemberPlan(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get code => j['code'] as String;
  String get name => j['name'] as String;
  int get level => j['level'] as int? ?? 0;
  int get storageBytes => j['storage_quota_bytes'] as int;
  int get maxFileBytes => j['max_file_bytes'] as int;
  int get aiPoints => j['monthly_ai_points'] as int;
  int? get maxVideoMinutes => j['max_video_minutes'] as int?;
}

class MemberInfo {
  MemberInfo(this.j);
  final Json j;
  MemberPlan get plan => MemberPlan(j['plan'] as Json);
  bool get isVip => j['is_vip'] as bool? ?? false;
  DateTime? get expiresAt =>
      j['expires_at'] == null ? null : DateTime.parse(j['expires_at'] as String).toLocal();
  int? get daysLeft => j['days_left'] as int?;
  Json get storage => (j['storage'] as Json?) ?? const {};
  int get usedBytes => storage['used_bytes'] as int? ?? 0;
  int get quotaBytes => storage['quota_bytes'] as int? ?? 0;
  bool get overQuota => storage['over_quota'] as bool? ?? false;
  Json? get grace => j['grace'] as Json?;
  DateTime? get purgeAt =>
      grace == null ? null : DateTime.parse(grace!['purge_at'] as String).toLocal();
  int? get purgeDaysLeft => grace?['days_left'] as int?;
  List<MemberPlan> get plans => [
    for (final p in j['plans'] as List? ?? const []) MemberPlan(p as Json),
  ];
  List<Json> get history => [for (final h in j['history'] as List? ?? const []) h as Json];
}

class StorageFile {
  StorageFile(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get filename => j['filename'] as String;
  int get size => j['size'] as int;
  String get mime => j['mime'] as String? ?? '';
  DateTime get createdAt => DateTime.parse(j['created_at'] as String).toLocal();
  DateTime? get lastAccessedAt => j['last_accessed_at'] == null
      ? null
      : DateTime.parse(j['last_accessed_at'] as String).toLocal();
  bool get keep => j['keep'] as bool? ?? false;
  List<String> get usedIn => [for (final u in j['used_in'] as List? ?? const []) u as String];
}

class MemberApi {
  MemberApi(this._c);
  final ApiClient _c;

  Future<MemberInfo> info() async => MemberInfo(await _c.get<Json>('/member'));

  Future<Json> redeem(String code) => _c.post<Json>('/member/redeem', {'code': code});

  Future<(int quota, List<StorageFile>)> files() async {
    final j = await _c.get<Json>('/me/storage/files');
    return (j['quota_bytes'] as int, [for (final f in j['files'] as List) StorageFile(f as Json)]);
  }

  Future<void> setKeep(List<int> ids) => _c.put<Json>('/me/storage/keep', {'keep_ids': ids});
}

final memberApiProvider = Provider((ref) => MemberApi(ref.watch(apiClientProvider)));

final memberInfoProvider = FutureProvider.autoDispose<MemberInfo>(
  (ref) => ref.watch(memberApiProvider).info(),
);

/// 兑换码输入时自动加横线：ABCD-EFGH-JKLM-NPQR
String formatCodeInput(String raw) {
  final s = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final cut = s.length > 16 ? s.substring(0, 16) : s;
  final parts = <String>[];
  for (var i = 0; i < cut.length; i += 4) {
    parts.add(cut.substring(i, i + 4 > cut.length ? cut.length : i + 4));
  }
  return parts.join('-');
}
