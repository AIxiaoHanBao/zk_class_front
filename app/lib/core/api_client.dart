import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'offline_store.dart';
import 'token_storage.dart';

typedef Json = Map<String, dynamic>;

/// 后端统一返回 {code, message, data}；失败时抛出 ApiException。
class ApiException implements Exception {
  ApiException(this.message, {this.code, this.status, this.data, this.offline = false});

  /// 网络不通（不是服务器拒绝）：可以先存到本地，联网后再同步
  final bool offline;

  final String message;
  final int? code;
  final int? status;

  /// 出错时后端附带的数据（如笔记同步冲突时的最新内容）
  final Object? data;

  bool get unauthorized => status == 401;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this._tokens, {void Function()? onUnauthorized, this.store, this.onNetwork})
      : _onUnauthorized = onUnauthorized,
        _dio = Dio(BaseOptions(
          baseUrl: AppConfig.apiBase,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
        )) {
    _dio.interceptors.add(QueuedInterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _tokens.access;
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        // 当前学校（0 = 个人 / 平台）；X-Client 让后端记住 App 里最近用的学校（提醒、推荐按它取学校配置）
        options.headers['X-Tenant'] = '${await _tokens.tenant ?? 0}';
        options.headers['X-Client'] = 'app';
        handler.next(options);
      },
      onError: (err, handler) async {
        final req = err.requestOptions;
        final isAuthCall = req.path.startsWith('/auth/login') || req.path.startsWith('/auth/refresh');
        if (err.response?.statusCode == 401 && !isAuthCall && req.extra['retried'] != true) {
          if (await _refresh()) {
            req.extra['retried'] = true;
            req.headers['Authorization'] = 'Bearer ${await _tokens.access}';
            try {
              return handler.resolve(await _dio.fetch(req));
            } on DioException catch (e) {
              return handler.next(e);
            }
          }
          await _tokens.clear();
          _onUnauthorized?.call();
        }
        handler.next(err);
      },
    ));
  }

  final Dio _dio;
  final TokenStorage _tokens;
  final void Function()? _onUnauthorized;

  /// 离线缓存（为空时不缓存，测试里用）
  final OfflineStore? store;

  /// 网络状态变化：true = 能连上服务器，false = 连不上（离线）
  final void Function(bool online)? onNetwork;

  static bool _isNetworkError(DioException e) =>
      e.response == null &&
      (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.unknown);

  /// 这些接口不缓存：结果有时效（签名地址、未读数）或者没必要
  static bool _cacheable(String path) =>
      !path.startsWith('/auth/login') &&
      !path.startsWith('/auth/refresh') &&
      !path.startsWith('/notifications/unread') &&
      !path.contains('/generate') &&
      !path.endsWith('/file');

  Future<String> _cacheKey(String path, Map<String, dynamic>? query) async {
    final q = (query?.entries.where((e) => e.value != null).toList() ?? [])..sort((a, b) => a.key.compareTo(b.key));
    final qs = q.map((e) => '${e.key}=${e.value}').join('&');
    return '${await _tokens.tenant ?? 0}|$path${qs.isEmpty ? '' : '?$qs'}';
  }

  Future<bool> _refresh() async {
    final refresh = await _tokens.refresh;
    if (refresh == null) return false;
    try {
      final r = await Dio(BaseOptions(baseUrl: AppConfig.apiBase))
          .post('/auth/refresh', data: {'refresh_token': refresh});
      final data = r.data['data'] as Map<String, dynamic>;
      await _tokens.save(data['access_token'] as String, data['refresh_token'] as String);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<T> _send<T>(Future<Response<dynamic>> Function() call) async {
    try {
      final r = await call();
      onNetwork?.call(true);
      return r.data['data'] as T;
    } on DioException catch (e) {
      final body = e.response?.data;
      final msg = body is Map ? (body['message'] as String?) : null;
      final offline = _isNetworkError(e);
      if (offline) onNetwork?.call(false);
      throw ApiException(
        msg ?? (offline ? '网络连接失败，请检查网络' : '请求失败'),
        code: body is Map ? body['code'] as int? : null,
        status: e.response?.statusCode,
        data: body is Map ? body['data'] : null,
        offline: offline,
      );
    }
  }

  /// GET：成功时存一份到本地；断网时用上次存的（离线浏览）
  Future<T> get<T>(String path, {Map<String, dynamic>? query}) async {
    final s = store;
    final cacheable = s != null && _cacheable(path);
    try {
      final data = await _send<T>(() => _dio.get(path, queryParameters: query));
      if (cacheable) s.putCache(await _cacheKey(path, query), data).ignore();
      return data;
    } on ApiException catch (e) {
      if (!e.offline || !cacheable) rethrow;
      final hit = await s.getCache(await _cacheKey(path, query));
      if (hit == null) throw ApiException('现在离线，这个页面之前没有打开过，联网后再看', offline: true);
      return hit.$1 as T;
    }
  }

  Future<T> post<T>(String path, [Object? data]) => _send(() => _dio.post(path, data: data));

  Future<T> patch<T>(String path, [Object? data]) => _send(() => _dio.patch(path, data: data));

  Future<T> put<T>(String path, [Object? data]) => _send(() => _dio.put(path, data: data));

  Future<T> delete<T>(String path) => _send(() => _dio.delete(path));

  /// 把文件直传到对象存储的预签名地址（不带登录头，不走统一返回格式）
  Future<void> putToStorage(
    String url,
    Stream<List<int>> data, {
    required int length,
    required Map<String, String> headers,
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      await Dio().put<void>(
        url,
        data: data,
        options: Options(headers: {...headers, Headers.contentLengthHeader: length}),
        onSendProgress: onProgress,
      );
    } on DioException catch (e) {
      throw ApiException(
        e.type == DioExceptionType.connectionError ? '上传失败：连不上存储服务' : '上传失败（${e.response?.statusCode ?? '网络错误'}）',
      );
    }
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

/// 登录失效计数：每次 401 且刷新失败时 +1，session 监听它并退出登录
class UnauthorizedTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final unauthorizedTickProvider = NotifierProvider<UnauthorizedTick, int>(UnauthorizedTick.new);

final offlineStoreProvider = Provider<OfflineStore>((ref) => OfflineStore());

/// 能不能连上服务器：每次请求成功 / 网络失败时更新，离线横幅和自动同步用
class NetworkStatus extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool online) {
    if (state != online) state = online;
  }
}

final networkStatusProvider = NotifierProvider<NetworkStatus, bool>(NetworkStatus.new);

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    ref.watch(tokenStorageProvider),
    onUnauthorized: () => ref.read(unauthorizedTickProvider.notifier).bump(),
    store: ref.watch(offlineStoreProvider),
    // 在请求回调里改状态：放到下一个微任务，避免在 provider 构建过程中改别的 provider
    onNetwork: (online) => Future.microtask(() => ref.read(networkStatusProvider.notifier).set(online)),
  );
});
