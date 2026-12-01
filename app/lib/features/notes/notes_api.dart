import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

class Note {
  Note({
    required this.id,
    required this.title,
    required this.contentMd,
    required this.version,
    required this.source,
    required this.updatedAt,
    this.courseId,
    this.courseTitle,
    this.itemId,
    this.itemTitle,
    this.itemKind,
    this.anchorMs,
    this.anchorPage,
  });

  factory Note.fromJson(Json j) => Note(
        id: j['id'] as int,
        title: j['title'] as String? ?? '',
        contentMd: j['content_md'] as String? ?? '',
        version: j['version'] as int,
        source: j['source'] as String? ?? 'user',
        updatedAt: DateTime.parse(j['updated_at'] as String).toLocal(),
        courseId: j['course_id'] as int?,
        courseTitle: j['course_title'] as String?,
        itemId: j['item_id'] as int?,
        itemTitle: j['item_title'] as String?,
        itemKind: j['item_kind'] as String?,
        anchorMs: j['anchor_ms'] as int?,
        anchorPage: j['anchor_page'] as int?,
      );

  final int id;
  final String title;
  final String contentMd;
  final int version;
  final String source;
  final DateTime updatedAt;
  final int? courseId;
  final String? courseTitle;
  final int? itemId;
  final String? itemTitle;
  final String? itemKind;
  final int? anchorMs;
  final int? anchorPage;

  /// 列表里显示的标题：有标题用标题，没有就用正文第一行
  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    final first = plainText(contentMd.trim().split('\n').first);
    return first.isEmpty ? '无标题笔记' : first;
  }

  /// 列表里的摘要：去掉 Markdown 符号
  String get snippet => plainText(
    contentMd.trim().split('\n').skip(title.trim().isEmpty ? 1 : 0).join('\n'),
  ).replaceAll('\n', ' ');
}

/// Markdown → 给人看的纯文本（列表标题、摘要用）：链接只留文字，去掉加粗、标题等符号，待办显示成 ☐ / ☑
String plainText(String markdown) {
  final lines = <String>[];
  for (var line in markdown.split('\n')) {
    line = line.trim();
    if (line.isEmpty || line.startsWith('```')) continue;
    line = line
        .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
        .replaceFirst(RegExp(r'^>\s?'), '')
        .replaceFirst(RegExp(r'^[-*+]\s+\[[xX]\]\s+'), '☑ ')
        .replaceFirst(RegExp(r'^[-*+]\s+\[ \]\s+'), '☐ ')
        .replaceFirst(RegExp(r'^[-*+]\s+'), '• ')
        .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '[图片]')
        .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
        .replaceAll(RegExp(r'(\*\*|__|~~|`)'), '')
        .replaceAllMapped(RegExp(r'(^|[^\w*])[*_]([^*_\s][^*_]*)[*_]'), (m) => '${m[1]}${m[2]}')
        .replaceAll(RegExp(r'\s{2,}$'), '');
    lines.add(line);
  }
  return lines.join('\n').trim();
}

/// 同步冲突：别的设备已经改过，latest 是服务器上的最新版本
class NoteConflict implements Exception {
  NoteConflict(this.latest);
  final Note latest;
}

/// 00:12 / 1:02:03
String formatMs(int ms) {
  final s = ms ~/ 1000;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

class NotesQuery {
  const NotesQuery({this.inbox = false, this.courseId, this.keyword = ''});
  final bool inbox;
  final int? courseId;
  final String keyword;

  @override
  bool operator ==(Object other) =>
      other is NotesQuery && other.inbox == inbox && other.courseId == courseId && other.keyword == keyword;

  @override
  int get hashCode => Object.hash(inbox, courseId, keyword);
}

final notesProvider = FutureProvider.autoDispose.family<List<Note>, NotesQuery>((ref, q) async {
  final page = await ref.watch(apiClientProvider).get<Json>('/notes', query: {
    'size': 100,
    if (q.inbox) 'inbox': true,
    'course_id': ?q.courseId,
    if (q.keyword.isNotEmpty) 'keyword': q.keyword,
  });
  return (page['items'] as List).map((e) => Note.fromJson(e as Json)).toList();
});

final noteProvider = FutureProvider.autoDispose.family<Note, int>((ref, id) async {
  return Note.fromJson(await ref.watch(apiClientProvider).get<Json>('/notes/$id'));
});

class NotesApi {
  NotesApi(this._api);
  final ApiClient _api;

  Future<Note> create({
    String title = '',
    required String content,
    int? courseId,
    int? itemId,
    int? anchorMs,
    int? anchorPage,
  }) async =>
      Note.fromJson(await _api.post<Json>('/notes', {
        'title': title,
        'content_md': content,
        'course_id': ?courseId,
        'item_id': ?itemId,
        'anchor_ms': ?anchorMs,
        'anchor_page': ?anchorPage,
      }));

  /// 保存；版本不一致时抛 [NoteConflict]
  Future<Note> save(Note n, {String? title, String? content}) async {
    try {
      return Note.fromJson(await _api.patch<Json>('/notes/${n.id}', {
        'version': n.version,
        'title': ?title,
        'content_md': ?content,
      }));
    } on ApiException catch (e) {
      if (e.code == 4091 && e.data is Json) throw NoteConflict(Note.fromJson(e.data! as Json));
      rethrow;
    }
  }

  Future<void> delete(int id) => _api.delete<void>('/notes/$id');
}

final notesApiProvider = Provider<NotesApi>((ref) => NotesApi(ref.watch(apiClientProvider)));
