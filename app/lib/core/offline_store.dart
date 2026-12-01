import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 离线数据：接口缓存（GET 的结果，断网时拿出来显示）和待同步的修改（outbox）。
///
/// 存在 shared_preferences（手机上是本地文件，Web 上是 localStorage），
/// 缓存超过条数 / 大小上限时先删最久没用的。退出登录时整个清掉。
class OfflineStore {
  OfflineStore({SharedPreferencesAsync? prefs, this.maxEntries = 400, this.maxBytes = 3 * 1024 * 1024})
    : _p = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _p;
  final int maxEntries;
  final int maxBytes; // Web 的 localStorage 一般只有 5MB
  static const _cachePrefix = 'kc_cache:';
  static const _indexKey = 'kc_cache_index';
  static const _outboxKey = 'kc_outbox';

  // ---- 接口缓存 ----

  Map<String, List<int>>? _index; // key → [最后使用时间, 字节数]

  Future<Map<String, List<int>>> _loadIndex() async {
    if (_index != null) return _index!;
    final raw = await _p.getString(_indexKey);
    final m = <String, List<int>>{};
    if (raw != null) {
      try {
        (jsonDecode(raw) as Map<String, dynamic>).forEach((k, v) => m[k] = List<int>.from(v as List));
      } catch (_) {}
    }
    return _index = m;
  }

  Future<void> _saveIndex() async => _p.setString(_indexKey, jsonEncode(_index));

  Future<void> putCache(String key, Object? data) async {
    final s = jsonEncode(data);
    if (s.length > maxBytes ~/ 4) return; // 单条太大不缓存
    final idx = await _loadIndex();
    await _p.setString('$_cachePrefix$key', s);
    idx[key] = [DateTime.now().millisecondsSinceEpoch, s.length];
    // 超出上限：删最久没用的
    var total = idx.values.fold<int>(0, (a, v) => a + v[1]);
    if (idx.length > maxEntries || total > maxBytes) {
      final keys = idx.keys.toList()..sort((a, b) => idx[a]![0].compareTo(idx[b]![0]));
      for (final k in keys) {
        if (idx.length <= maxEntries && total <= maxBytes) break;
        if (k == key) continue;
        total -= idx[k]![1];
        idx.remove(k);
        await _p.remove('$_cachePrefix$k');
      }
    }
    await _saveIndex();
  }

  /// 返回 (数据, 缓存时间)；没有返回 null
  Future<(Object?, DateTime)?> getCache(String key) async {
    final s = await _p.getString('$_cachePrefix$key');
    if (s == null) return null;
    final idx = await _loadIndex();
    final at = DateTime.fromMillisecondsSinceEpoch(idx[key]?[0] ?? 0);
    idx[key] = [DateTime.now().millisecondsSinceEpoch, s.length];
    await _saveIndex();
    try {
      return (jsonDecode(s), at);
    } catch (_) {
      return null;
    }
  }

  // ---- 待同步的修改 ----

  Future<List<Map<String, dynamic>>> outbox() async {
    final raw = await _p.getString(_outboxKey);
    if (raw == null) return [];
    try {
      return [for (final e in jsonDecode(raw) as List) Map<String, dynamic>.from(e as Map)];
    } catch (_) {
      return [];
    }
  }

  Future<void> saveOutbox(List<Map<String, dynamic>> ops) => _p.setString(_outboxKey, jsonEncode(ops));

  // ---- 其他小数据（离线时没发出去的学习事件等）----

  Future<Object?> getJson(String key) async {
    final s = await _p.getString('kc_json:$key');
    return s == null ? null : jsonDecode(s);
  }

  Future<void> setJson(String key, Object? value) async =>
      value == null ? _p.remove('kc_json:$key') : _p.setString('kc_json:$key', jsonEncode(value));

  /// 退出登录：缓存和没同步的修改都清掉（换账号登录不能看到上一个人的数据）
  Future<void> clearAll() async {
    final idx = await _loadIndex();
    for (final k in idx.keys) {
      await _p.remove('$_cachePrefix$k');
    }
    idx.clear();
    await _p.remove(_indexKey);
    await _p.remove(_outboxKey);
    await _p.remove('kc_json:events');
  }
}
