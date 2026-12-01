import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

/// 复习卡片
class Flashcard {
  Flashcard(this.j);
  final Json j;

  int get id => j['id'] as int;
  int get courseId => j['course_id'] as int;
  int? get itemId => j['item_id'] as int?;
  String? get itemTitle => j['item_title'] as String?;
  String get front => j['front'] as String;
  String get back => j['back'] as String;
  bool get ai => j['source'] == 'ai';
  int? get anchorMs => j['anchor_ms'] as int?;
  int? get anchorPage => j['anchor_page'] as int?;
  String? get anchorLabel => j['anchor_label'] as String?;
  bool get suspended => j['suspended'] as bool? ?? false;
  bool get isNew => j['new'] as bool? ?? true;
  double get intervalDays => (j['interval_days'] as num?)?.toDouble() ?? 0;

  /// 四个评分按钮各自的下次间隔（天）
  double previewDays(int rating) => ((j['preview'] as Json?)?['$rating'] as num?)?.toDouble() ?? 0;

  /// 回到出处（课时里的时间点 / 页码）
  String? get route {
    if (itemId == null) return null;
    final q = anchorMs != null ? '?t=$anchorMs' : (anchorPage != null ? '?p=$anchorPage' : '');
    return '/courses/$courseId/items/$itemId$q';
  }
}

class CardStats {
  CardStats(this.j);
  final Json j;
  int get due => j['due'] as int? ?? 0;
  int get fresh => j['new'] as int? ?? 0;
  int get total => j['total'] as int? ?? 0;
  int get learned => j['learned'] as int? ?? 0;
  int get reviewedToday => j['reviewed_today'] as int? ?? 0;
  int get streak => j['streak'] as int? ?? 0;
  int get todo => due + fresh;
}

/// 下次间隔的说明：10 分钟 / 1 天 / 2.5 个月
String intervalLabel(double days) {
  if (days < 1 / 24) return '${(days * 24 * 60).round()} 分钟';
  if (days < 1) return '${(days * 24).round()} 小时';
  if (days < 30) return '${days % 1 == 0 ? days.toInt() : days.toStringAsFixed(1)} 天';
  if (days < 365) return '${(days / 30).toStringAsFixed(1)} 个月';
  return '1 年';
}

class ReviewApi {
  ReviewApi(this._c);
  final ApiClient _c;

  Future<(List<Flashcard>, CardStats)> queue({int? courseId}) async {
    final j = await _c.get<Json>('/flashcards/review', query: {'course_id': ?courseId});
    return ([for (final c in j['cards'] as List) Flashcard(c as Json)], CardStats(j['stats'] as Json));
  }

  Future<CardStats> stats() async => CardStats(await _c.get<Json>('/flashcards/stats'));

  Future<void> rate(int id, int rating) => _c.post<Json>('/flashcards/$id/review', {'rating': rating});

  Future<List<Flashcard>> list({int? courseId, int? itemId}) async {
    final j = await _c.get<Json>('/flashcards', query: {'course_id': ?courseId, 'item_id': ?itemId, 'size': 200});
    return [for (final c in j['items'] as List) Flashcard(c as Json)];
  }

  Future<Flashcard> create({
    required int courseId,
    int? itemId,
    required String front,
    required String back,
    int? anchorMs,
  }) async => Flashcard(
    await _c.post<Json>('/flashcards', {
      'course_id': courseId,
      'item_id': ?itemId,
      'front': front,
      'back': back,
      'anchor_ms': ?anchorMs,
    }),
  );

  Future<Flashcard> update(int id, Json patch) async => Flashcard(await _c.patch<Json>('/flashcards/$id', patch));

  Future<void> remove(int id) => _c.delete<Object?>('/flashcards/$id');
}

final reviewApiProvider = Provider((ref) => ReviewApi(ref.watch(apiClientProvider)));

/// 首页「今日复习」用；复习完 / 生成新卡后 invalidate
final cardStatsProvider = FutureProvider.autoDispose<CardStats>((ref) => ref.read(reviewApiProvider).stats());
