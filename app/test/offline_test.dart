import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/core/api_client.dart';
import 'package:kc_app/core/offline_store.dart';
import 'package:kc_app/core/token_storage.dart';
import 'package:kc_app/features/notes/notes_api.dart';
import 'package:kc_app/features/offline/outbox.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// 假的服务器：记下收到的请求；offline=true 时像断网一样失败
class FakeApi extends ApiClient {
  FakeApi() : super(TokenStorage());
  bool offline = false;
  final calls = <String>[];
  final conflictIds = <int>{};

  Future<T> _do<T>(String what, [T? result]) async {
    if (offline) throw ApiException('网络连接失败', offline: true);
    calls.add(what);
    return (result ?? <String, dynamic>{}) as T;
  }

  @override
  Future<T> post<T>(String path, [Object? data]) => _do('POST $path ${(data as Map?)?['title'] ?? ''}');

  @override
  Future<T> patch<T>(String path, [Object? data]) async {
    final id = int.parse(path.split('/').last);
    if (!offline && conflictIds.contains(id)) {
      throw ApiException('版本冲突', code: 4091, status: 409);
    }
    return _do('PATCH $path ${(data as Map?)?['content_md']}');
  }

  @override
  Future<T> delete<T>(String path) => _do('DELETE $path');
}

Note note(int id, {String content = '原文', int version = 3}) => Note.fromJson({
  'id': id,
  'title': '导数',
  'content_md': content,
  'version': version,
  'source': 'user',
  'updated_at': DateTime(2026, 12, 1).toUtc().toIso8601String(),
  'course_id': 7,
});

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  test('接口缓存：存、取，超过条数先删最久没用的', () async {
    final s = OfflineStore(maxEntries: 2);
    await s.putCache('a', {'x': 1});
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await s.putCache('b', [1, 2]);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await s.getCache('a'); // a 刚用过，b 变成最久没用的
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await s.putCache('c', 'z');
    expect((await s.getCache('a'))?.$1, {'x': 1});
    expect(await s.getCache('b'), isNull);
    expect((await s.getCache('c'))?.$1, 'z');
    await s.clearAll();
    expect(await s.getCache('a'), isNull);
  });

  group('离线修改', () {
    late ProviderContainer c;
    late FakeApi api;
    late Outbox box;

    setUp(() async {
      api = FakeApi();
      c = ProviderContainer(overrides: [apiClientProvider.overrideWithValue(api)]);
      box = c.read(outboxProvider.notifier);
      await Future<void>.delayed(Duration.zero); // 等它从本地读完
    });
    tearDown(() => c.dispose());

    test('离线新建 → 再改 → 列表里显示；又删掉就什么都不用发', () async {
      final n = await box.createNote({'title': '离线写的', 'content_md': '第一版', 'course_id': 7});
      expect(n.id, isNegative);
      expect(n.pending, isTrue);
      await box.updateNote(n, content: '第二版');
      expect(c.read(outboxProvider), hasLength(1)); // 改临时笔记 = 改它的新建内容
      final list = box.overlay([note(1)]);
      expect(list.first.contentMd, '第二版');
      expect(list.map((e) => e.id), [n.id, 1]);
      await box.deleteNote(n.id);
      expect(c.read(outboxProvider), isEmpty);
    });

    test('同一篇改多次合并成一条，保留离线前的版本号；删除的从列表里去掉', () async {
      final a = await box.updateNote(note(1), content: 'v1');
      await box.updateNote(a, content: 'v2');
      final ops = c.read(outboxProvider);
      expect(ops, hasLength(1));
      expect(ops.first['version'], 3);
      expect(ops.first['content_md'], 'v2');
      await box.deleteNote(2);
      final list = box.overlay([note(1), note(2)]);
      expect(list.map((e) => e.id), [1]);
      expect(list.first.contentMd, 'v2');
    });

    test('联网后按顺序同步；冲突时把离线内容另存成新笔记；还是断网就留着', () async {
      api.conflictIds.add(1);
      await box.createNote({'title': '新的', 'content_md': '内容'});
      await box.updateNote(note(1), content: '离线改的');
      await box.raw('POST', '/courses/7/items/9/markers', {'time_ms': 1000}, label: '标记');
      await box.deleteNote(5);

      api.offline = true;
      expect(await box.flush(), (0, 0));
      expect(c.read(outboxProvider), hasLength(4));

      api.offline = false;
      expect(await box.flush(), (4, 1));
      expect(api.calls, [
        'POST /notes 新的',
        'POST /notes 导数（离线修改的版本）',
        'POST /courses/7/items/9/markers ',
        'DELETE /notes/5',
      ]);
      expect(c.read(outboxProvider), isEmpty);
    });

    test('待同步的修改存在本地，App 重启后还在', () async {
      await box.updateNote(note(1), content: '没来得及同步');
      final again = ProviderContainer(overrides: [apiClientProvider.overrideWithValue(api)]);
      again.read(outboxProvider);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(again.read(outboxProvider).single['content_md'], '没来得及同步');
      again.dispose();
    });
  });
}
