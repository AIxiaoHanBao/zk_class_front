import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

class KbInfo {
  KbInfo(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get name => j['name'] as String;
  String get description => j['description'] as String? ?? '';
  int get sourceCount =>
      j['source_count'] as int? ?? (j['sources'] as List? ?? const []).length;
  List<KbSource> get sources => [
    for (final s in j['sources'] as List? ?? const []) KbSource(s as Json),
  ];
}

class KbSource {
  KbSource(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get kind => j['kind'] as String; // note / item / file
  String get title => j['title'] as String;
  String get status => j['status'] as String;
  String get error => j['error'] as String? ?? '';
  int get chunkCount => j['chunk_count'] as int? ?? 0;
  int get charCount => j['char_count'] as int? ?? 0;
  bool get busy => status == 'pending' || status == 'processing';
}

class Citation {
  Citation(this.j);
  final Json j;
  int get n => j['n'] as int;
  String get kind => j['kind'] as String;
  String get title => j['title'] as String;
  String get snippet => j['snippet'] as String? ?? '';
  Json get anchor => (j['anchor'] as Json?) ?? const {};

  /// 跳转地址：视频时间点 / 教案页码 / 笔记；上传的文件没有地址
  String? get route {
    final a = anchor;
    if (a['note_id'] != null) return '/notes/${a['note_id']}';
    if (a['course_id'] != null && a['item_id'] != null) {
      final base = '/courses/${a['course_id']}/items/${a['item_id']}';
      if (a['time_ms'] != null) return '$base?t=${a['time_ms']}';
      if (a['page'] != null) return '$base?p=${a['page']}';
      return base;
    }
    return null;
  }

  String get where {
    final a = anchor;
    if (a['time_ms'] != null) {
      final s = (a['time_ms'] as int) ~/ 1000;
      return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
    }
    if (a['page'] != null) return '第 ${a['page']} 页';
    return '';
  }
}

class KbChat {
  KbChat(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get question => j['question'] as String;
  String get answer => j['answer'] as String;
  List<Citation> get citations => [
    for (final c in j['citations'] as List? ?? const []) Citation(c as Json),
  ];
}

final kbStatusProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(apiClientProvider).get<Json>('/kb/status'),
);

final kbListProvider = FutureProvider.autoDispose<List<KbInfo>>((ref) async {
  return [
    for (final k
        in await ref.watch(apiClientProvider).get<List<dynamic>>('/kb'))
      KbInfo(k as Json),
  ];
});

final kbProvider = FutureProvider.autoDispose.family<KbInfo, int>((
  ref,
  id,
) async {
  return KbInfo(await ref.watch(apiClientProvider).get<Json>('/kb/$id'));
});
