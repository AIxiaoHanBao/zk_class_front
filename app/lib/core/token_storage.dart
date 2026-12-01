import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 登录凭证保存在系统安全存储（iOS Keychain / Android Keystore / Web 加密存储）。
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage]) : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;
  static const _access = 'kc_access_token';
  static const _refresh = 'kc_refresh_token';
  static const _tenant = 'kc_tenant';

  String? _cachedAccess;
  String? _cachedTenant;

  /// 当前选择的学校（空 = 个人 / 平台）
  Future<int?> get tenant async => int.tryParse(_cachedTenant ??= await _s.read(key: _tenant) ?? '');

  Future<void> setTenant(int? id) async {
    _cachedTenant = id?.toString() ?? '';
    if (id == null) {
      await _s.delete(key: _tenant);
    } else {
      await _s.write(key: _tenant, value: '$id');
    }
  }

  Future<String?> get access async => _cachedAccess ??= await _s.read(key: _access);
  Future<String?> get refresh => _s.read(key: _refresh);

  Future<void> save(String access, String refresh) async {
    _cachedAccess = access;
    await _s.write(key: _access, value: access);
    await _s.write(key: _refresh, value: refresh);
  }

  Future<void> clear() async {
    _cachedAccess = null;
    _cachedTenant = '';
    await _s.delete(key: _access);
    await _s.delete(key: _refresh);
    await _s.delete(key: _tenant); // 换账号登录不沿用上一个人的学校
  }
}
