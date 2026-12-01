import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/offline_store.dart';
import '../notes/notes_api.dart';

/// 离线时的修改先放这里，联网后按顺序发出去。
///
/// - note_create：离线新建的笔记（临时 id 是负数），之后对它的修改直接合进来
/// - note_update：改已有笔记，带上离线前的版本号；服务器那边已经被别的设备改过时，
///   不覆盖，把离线写的内容另存成一篇新笔记（标题后面注明），两边都不丢
/// - note_delete：删笔记
/// - raw：其他简单的写操作（打标记、标记学完），原样重发
class Outbox extends Notifier<List<Json>> {
  late final OfflineStore _store = ref.read(offlineStoreProvider);
  bool _flushing = false;

  @override
  List<Json> build() {
    _store.outbox().then((ops) => state = ops);
    return const [];
  }

  Future<void> _save(List<Json> ops) async {
    state = ops;
    await _store.saveOutbox(ops);
  }

  // ---------------- 笔记 ----------------

  /// 离线新建：返回本地的临时笔记
  Future<Note> createNote(Json payload) async {
    final tmp = -DateTime.now().millisecondsSinceEpoch;
    final note = Note.fromJson({
      ...payload,
      'id': tmp,
      'version': 0,
      'source': 'user',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      '_pending': true,
    });
    await _save([
      ...state,
      {'op': 'note_create', 'tmp': tmp, 'note': note.toJson(), 'data': payload},
    ]);
    return note;
  }

  /// 离线修改：临时笔记直接改它的新建内容；已有笔记合并成一条修改（保留最早的版本号）
  Future<Note> updateNote(Note n, {String? title, String? content}) async {
    final ops = [...state];
    final updated = n.copyWith(title: title, contentMd: content, pending: true);
    final i = ops.indexWhere(
      (o) => (o['op'] == 'note_create' && o['tmp'] == n.id) || (o['op'] == 'note_update' && o['id'] == n.id),
    );
    if (i >= 0 && ops[i]['op'] == 'note_create') {
      ops[i] = {
        ...ops[i],
        'note': updated.toJson(),
        'data': {...(ops[i]['data'] as Json), 'title': ?title, 'content_md': ?content},
      };
    } else if (i >= 0) {
      ops[i] = {...ops[i], 'title': ?title, 'content_md': ?content, 'note': updated.toJson()};
    } else {
      ops.add({
        'op': 'note_update',
        'id': n.id,
        'version': n.version,
        'title': ?title,
        'content_md': ?content,
        'note': updated.toJson(),
      });
    }
    await _save(ops);
    return updated;
  }

  Future<void> deleteNote(int id) async {
    final ops = state.where((o) => !((o['op'] == 'note_update' && o['id'] == id))).toList();
    final created = ops.indexWhere((o) => o['op'] == 'note_create' && o['tmp'] == id);
    if (created >= 0) {
      ops.removeAt(created); // 离线新建又离线删掉：什么都不用发
    } else {
      ops.add({'op': 'note_delete', 'id': id});
    }
    await _save(ops);
  }

  /// 本地还没同步的笔记（离线新建 / 修改过的），列表和详情页用它盖住服务器（或缓存）的数据
  Note? pendingNote(int id) {
    for (final o in state) {
      if ((o['op'] == 'note_create' && o['tmp'] == id) || (o['op'] == 'note_update' && o['id'] == id)) {
        return Note.fromJson({...(o['note'] as Json), '_pending': true});
      }
    }
    return null;
  }

  List<Note> overlay(List<Note> notes, {int? courseId}) {
    final deleted = {
      for (final o in state)
        if (o['op'] == 'note_delete') o['id'],
    };
    final out = [
      for (final o in state.reversed)
        if (o['op'] == 'note_create') Note.fromJson({...(o['note'] as Json), '_pending': true}),
      for (final n in notes)
        if (!deleted.contains(n.id)) pendingNote(n.id) ?? n,
    ];
    return courseId == null ? out : out.where((n) => n.courseId == courseId).toList();
  }

  // ---------------- 其他写操作 ----------------

  Future<void> raw(String method, String path, Object? data, {required String label}) async => _save([
    ...state,
    {'op': 'raw', 'method': method, 'path': path, 'data': data, 'label': label},
  ]);

  // ---------------- 同步 ----------------

  /// 按顺序发出去；遇到断网就停下，下次再接着发。返回 (成功条数, 冲突另存的笔记数)
  Future<(int, int)> flush() async {
    if (_flushing || state.isEmpty) return (0, 0);
    _flushing = true;
    final api = ref.read(apiClientProvider);
    var done = 0, conflicts = 0;
    try {
      while (state.isNotEmpty) {
        final o = state.first;
        try {
          switch (o['op']) {
            case 'note_create':
              await api.post<Json>('/notes', o['data']);
            case 'note_update':
              try {
                await api.patch<Json>('/notes/${o['id']}', {
                  'version': o['version'],
                  'title': ?o['title'],
                  'content_md': ?o['content_md'],
                });
              } on ApiException catch (e) {
                if (e.code != 4091 && e.status != 404) rethrow;
                // 别的设备改过（或已删掉）：离线写的内容另存成新笔记
                final n = Note.fromJson(o['note'] as Json);
                await api.post<Json>('/notes', {
                  'title': '${n.title.isEmpty ? '笔记' : n.title}（离线修改的版本）',
                  'content_md': n.contentMd,
                  'course_id': ?n.courseId,
                  'item_id': ?n.itemId,
                  'anchor_ms': ?n.anchorMs,
                  'anchor_page': ?n.anchorPage,
                });
                conflicts++;
              }
            case 'note_delete':
              try {
                await api.delete<Object?>('/notes/${o['id']}');
              } on ApiException catch (e) {
                if (e.status != 404) rethrow; // 已经删掉了也算成功
              }
            case 'raw':
              final path = o['path'] as String;
              await switch (o['method']) {
                'PUT' => api.put<Object?>(path, o['data']),
                'PATCH' => api.patch<Object?>(path, o['data']),
                'DELETE' => api.delete<Object?>(path),
                _ => api.post<Object?>(path, o['data']),
              };
          }
        } on ApiException catch (e) {
          if (e.offline) break; // 还是连不上：留着下次发
          // 服务器拒绝（比如课程已被删除）：这条发不出去了，丢掉，避免卡住后面的
        }
        done++;
        await _save(state.skip(1).toList());
      }
    } finally {
      _flushing = false;
    }
    if (done > 0) ref.invalidate(notesProvider);
    return (done, conflicts);
  }
}

final outboxProvider = NotifierProvider<Outbox, List<Json>>(Outbox.new);

/// 自动同步：联网时立刻发，离线时每 20 秒试一次。在 App 主框架里 watch 它就会启动
final outboxSyncProvider = Provider<void>((ref) {
  Future<void> run() async {
    final (n, conflicts) = await ref.read(outboxProvider.notifier).flush();
    if (n > 0) ref.read(syncResultProvider.notifier).set((n, conflicts));
  }

  final timer = Timer.periodic(const Duration(seconds: 20), (_) {
    if (ref.read(outboxProvider).isNotEmpty) run();
  });
  ref.listen(networkStatusProvider, (prev, online) {
    if (online && prev == false) run();
  });
  Future.microtask(run); // 启动时把上次没发完的发出去
  ref.onDispose(timer.cancel);
});

/// 最近一次同步的结果（主框架弹提示用）
class SyncResult extends Notifier<(int, int)?> {
  @override
  (int, int)? build() => null;

  void set((int, int) r) => state = r;
}

final syncResultProvider = NotifierProvider<SyncResult, (int, int)?>(SyncResult.new);
