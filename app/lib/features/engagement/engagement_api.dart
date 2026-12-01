import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/offline_store.dart';

/// 学习事件上报（§2.8）：先进队列，攒一下再批量发；发不出去（离线）就留着下次一起发。
class EventReporter {
  EventReporter(this._c, [this._store]) {
    // 上次没发出去（离线时关了 App）的事件接着发
    _store?.getJson('events').then((v) {
      if (v is List && v.isNotEmpty) {
        _queue.insertAll(0, [for (final e in v) Json.from(e as Map)]);
        _store.setJson('events', null);
        flush();
      }
    });
  }
  final ApiClient _c;
  final OfflineStore? _store;
  final List<Json> _queue = [];
  bool _flushing = false;
  Timer? _timer;
  bool _opened = false;

  void add(
    String kind, {
    int? courseId,
    int? itemId,
    int? slotId,
    int durationSec = 0,
    Json? meta,
  }) {
    _queue.add({
      'kind': kind,
      'at': DateTime.now().toUtc().toIso8601String(),
      'course_id': ?courseId,
      'item_id': ?itemId,
      'slot_id': ?slotId,
      if (durationSec > 0) 'duration_sec': durationSec,
      'meta': ?meta,
    });
    if (_queue.length > 200) _queue.removeRange(0, _queue.length - 200);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), flush);
  }

  /// 每次启动 App 记一次
  void appOpen() {
    if (_opened) return;
    _opened = true;
    add('app_open');
  }

  Future<void> flush() async {
    if (_flushing || _queue.isEmpty) return;
    _flushing = true;
    final batch = List<Json>.of(_queue);
    try {
      await _c.post<Json>('/events', {'events': batch});
      _queue.removeRange(0, batch.length);
    } catch (_) {
      // 离线或出错：留在队列里，下次再发；也存一份到本地，App 关掉了下次启动再发
      _store?.setJson('events', _queue).ignore();
    } finally {
      _flushing = false;
    }
  }
}

final eventReporterProvider = Provider<EventReporter>(
  (ref) => EventReporter(ref.watch(apiClientProvider), ref.read(offlineStoreProvider)),
);

/// 一次学习会话：进入学习页 / 开始专注时 start，离开时 end。
/// 切到后台时暂停计时；时长累加，攒够 1 分钟就上报一次（App 在后台被杀掉最多丢 1 分钟）。
/// study_start 最多 5 分钟报一次（前后台来回切不会刷屏）。
class StudySession {
  StudySession(this._r, {this.courseId, this.itemId, this.slotId, this.source = 'lesson'});
  final EventReporter _r;
  final int? courseId;
  final int? itemId;
  final int? slotId;
  final String source;
  DateTime? _since; // 正在计时的起点
  int _acc = 0; // 已累计、还没上报的秒数
  DateTime? _lastStart;
  AppLifecycleListener? _life;

  void start() {
    _life ??= AppLifecycleListener(onHide: _pause, onShow: _resume);
    _resume();
  }

  void _resume() {
    if (_since != null) return;
    final now = DateTime.now();
    _since = now;
    if (_lastStart == null || now.difference(_lastStart!) > const Duration(minutes: 5)) {
      _lastStart = now;
      _r.add(
        'study_start',
        courseId: courseId,
        itemId: itemId,
        slotId: slotId,
        meta: {'source': source},
      );
    }
  }

  void _pause({bool ending = false}) {
    final s = _since;
    if (s != null) {
      _acc += DateTime.now().difference(s).inSeconds;
      _since = null;
    }
    if (_acc >= 60 || (ending && _acc >= 10)) {
      _r.add(
        'study',
        courseId: courseId,
        itemId: itemId,
        slotId: slotId,
        durationSec: _acc,
        meta: {'source': source},
      );
      _acc = 0;
    }
    _r.flush();
  }

  void end() {
    _pause(ending: true);
    _life?.dispose();
    _life = null;
  }
}

// ---------------- 通知 ----------------

class AppNotification {
  AppNotification(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get kind => j['kind'] as String;
  int get level => j['level'] as int? ?? 1;
  String get title => j['title'] as String;
  String get body => j['body'] as String? ?? '';
  Json get payload => (j['payload'] as Json?) ?? const {};
  bool get read => j['read'] as bool? ?? false;
  DateTime get createdAt => DateTime.parse(j['created_at'] as String).toLocal();
  int? get courseId => payload['course_id'] as int?;
  int? get itemId => payload['item_id'] as int?;
  int? get slotId => payload['slot_id'] as int?;
  int? get focusMinutes => payload['focus_minutes'] as int?;
  String? get lessonTitle => payload['title'] as String?;
}

class EngagementApi {
  EngagementApi(this._c);
  final ApiClient _c;

  Future<(int, List<AppNotification>)> notifications() async {
    final j = await _c.get<Json>('/notifications');
    return (j['unread'] as int, [for (final n in j['items'] as List) AppNotification(n as Json)]);
  }

  Future<(int, AppNotification?)> unread() async {
    final j = await _c.get<Json>('/notifications/unread');
    final l = j['latest'] as Json?;
    return (j['unread'] as int, l == null ? null : AppNotification(l));
  }

  Future<void> markRead([List<int>? ids]) => _c.post<Object?>('/notifications/read', {'ids': ?ids});

  Future<Json> stats() => _c.get<Json>('/stats/me');

  Future<Json> reminders() => _c.get<Json>('/plan/reminders');

  Future<Json> updateReminders({bool? enabled, List<String>? quiet, bool quietOff = false}) =>
      _c.put<Json>('/plan/reminders', {
        'enabled': ?enabled,
        'quiet': ?quiet,
        if (quietOff) 'quiet_off': true,
      });
}

final engagementApiProvider = Provider((ref) => EngagementApi(ref.watch(apiClientProvider)));

/// 未读通知（首页铃铛和提醒条）：每分钟刷新一次
final unreadProvider = StreamProvider.autoDispose<(int, AppNotification?)>((ref) async* {
  final api = ref.watch(engagementApiProvider);
  while (true) {
    try {
      yield await api.unread();
    } catch (_) {
      // 网络问题：下一轮再试
    }
    await Future<void>.delayed(const Duration(minutes: 1));
  }
});

final statsProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(engagementApiProvider).stats(),
);

/// 点开通知 / 提醒条后去哪：有专注时长就进专注页，有课时就去学习页，否则去计划
String notificationRoute(AppNotification n) {
  final route = n.payload['route'] as String?; // 会员到期、存储超额等通知直接带了页面地址
  if (route != null && route.startsWith('/')) return route;
  if (n.focusMinutes != null) {
    return Uri(
      path: '/plan/focus',
      queryParameters: {
        'minutes': '${n.focusMinutes}',
        if (n.courseId != null) 'course': '${n.courseId}',
        if (n.itemId != null) 'item': '${n.itemId}',
        if (n.slotId != null) 'slot': '${n.slotId}',
        if (n.lessonTitle != null) 'title': n.lessonTitle!,
      },
    ).toString();
  }
  if (n.courseId != null && n.itemId != null) return '/courses/${n.courseId}/items/${n.itemId}';
  return '/plan';
}
