import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 登录凭证保存在系统安全存储（iOS Keychain / Android Keystore / Web 加密存储）。
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage]) : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;
  static const _access = 'kc_access_token';
  static const _refresh = 'kc_refresh_token';

  String? _cachedAccess;

  Future<String?> get access async => _cachedAccess ??= await _s.read(key: _access);
  Future<String?> get refresh => _s.read(key: _refresh);

  Future<void> save(String access, String refresh) async {
    _cachedAccess = access;
    await _s.write(key: _access, value: access);
    await _s.write(key: _refresh, value: refresh);
  }

  Future<void> clear() async {
    _cachedAccess = null;
    await _s.delete(key: _access);
    await _s.delete(key: _refresh);
  }
}
