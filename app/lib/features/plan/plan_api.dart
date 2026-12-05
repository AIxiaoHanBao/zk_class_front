import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_timezone/flutter_timezone.dart';

import '../../core/api_client.dart';

/// 学习计划（§2.7）：约束 + 算法排出来的时间段。

class PlanSlot {
  PlanSlot(this.j);
  final Json j;
  int get id => j['id'] as int;
  int get courseId => j['course_id'] as int;
  int? get itemId => j['item_id'] as int?;
  String get title => j['title'] as String;
  DateTime get start => DateTime.parse(j['start'] as String).toLocal();
  DateTime get end => DateTime.parse(j['end'] as String).toLocal();
  int get minutes => j['minutes'] as int;
  int get part => j['part'] as int? ?? 1;
  int get parts => j['parts'] as int? ?? 1;

  /// planned / done / skipped / missed（时间过了还没学完）
  String get status => j['status'] as String;
  bool get locked => j['locked'] as bool? ?? false;

  /// 「高数 · 导数」→ 课程名、课时名分开显示
  String get courseTitle => title.split(' · ').first;
  String get lessonTitle {
    final i = title.indexOf(' · ');
    final t = i < 0 ? title : title.substring(i + 3);
    return parts > 1 ? '$t（$part/$parts）' : t;
  }
}

class PlanCourse {
  PlanCourse(this.j);
  final Json j;
  int get courseId => j['course_id'] as int;
  String get title => j['title'] as String;
  int get lessonsLeft => j['lessons_left'] as int? ?? 0;
  int get minutesLeft => j['minutes_left'] as int? ?? 0;
  String? get deadline => j['deadline'] as String?;
  int get priority => j['priority'] as int? ?? 2;
  bool get included => j['included'] as bool? ?? true;
}

class ChatState {
  ChatState(this.j);
  final Json j;
  bool get active => j['active'] as bool? ?? false;
  bool get ready => j['ready'] as bool? ?? false;
  int get step => j['step'] as int? ?? 0;
  int get steps => j['steps'] as int? ?? 4;
  List<(String, String)> get messages => [
    for (final m in j['messages'] as List? ?? const [])
      ((m as Json)['role'] as String, m['text'] as String),
  ];
}

class PlanData {
  PlanData(this.j);
  final Json j;
  Json get constraints => (j['constraints'] as Json?) ?? const {};
  List<PlanCourse> get courses => [
    for (final c in j['courses'] as List? ?? const []) PlanCourse(c as Json),
  ];
  Json get summary => (j['summary'] as Json?) ?? const {};
  String get explanation => j['explanation'] as String? ?? '';
  bool get planned => j['planned_at'] != null;
  int get behind => j['behind'] as int? ?? 0;
  List<PlanSlot> get slots => [
    for (final s in j['slots'] as List? ?? const []) PlanSlot(s as Json),
  ];
  ChatState get chat => ChatState((j['chat'] as Json?) ?? const {});
  List<String> get warnings => [
    for (final w in summary['warnings'] as List? ?? const []) w as String,
  ];

  /// 简单排法会误期、优化排法让它们按时学完的课
  List<String> get rescued => [
    for (final w in summary['rescued'] as List? ?? const []) w as String,
  ];
}

String ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

const weekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime weekStart(DateTime d) => dateOnly(d).subtract(Duration(days: d.weekday - 1));

Future<String?>? _tz;

/// 设备时区的 IANA 名称（如 Asia/Shanghai）；取不到时返回 null，后端用保存的时区
Future<String?> deviceTimezone() => _tz ??= FlutterTimezone.getLocalTimezone()
    .then<String?>((t) => t.identifier)
    .catchError((Object _) => null);

class PlanApi {
  PlanApi(this._c);
  final ApiClient _c;

  /// 带上设备时区：排课按用户所在地理解「晚上 8 点」
  Future<PlanData> load(DateTime from, {int days = 7}) async => PlanData(
    await _c.get<Json>(
      '/plan',
      query: {'from': ymd(from), 'days': days, 'tz': ?await deviceTimezone()},
    ),
  );

  Future<PlanData> updateConstraints(Json patch, {bool replan = true}) async =>
      PlanData(await _c.put<Json>('/plan/constraints', {'patch': patch, 'replan': replan}));

  Future<PlanData> replan() async => PlanData(await _c.post<Json>('/plan/replan'));

  Future<PlanData> clear() async => PlanData(await _c.delete<Json>('/plan/slots'));

  Future<PlanSlot> updateSlot(int id, {DateTime? start, int? minutes, String? status}) async =>
      PlanSlot(
        await _c.patch<Json>('/plan/slots/$id', {
          if (start != null) 'start': start.toUtc().toIso8601String(),
          'minutes': ?minutes,
          'status': ?status,
        }),
      );

  Future<String> icsPath({bool reset = false}) async =>
      (await _c.get<Json>('/plan/ics-link', query: {if (reset) 'reset': true}))['path'] as String;

  Future<ChatState> chatStart() async => ChatState(await _c.post<Json>('/plan/chat/start'));
  Future<ChatState> chatSend(String text) async =>
      ChatState(await _c.post<Json>('/plan/chat', {'text': text}));
  Future<PlanData> chatFinish() async => PlanData(await _c.post<Json>('/plan/chat/finish'));
  Future<ChatState> chatCancel() async => ChatState(await _c.post<Json>('/plan/chat/cancel'));
}

final planApiProvider = Provider((ref) => PlanApi(ref.watch(apiClientProvider)));

/// 计划变了（AI 排课、改设置）时加一，计划页听到后重新加载
class PlanVersion extends Notifier<int> {
  @override
  int build() => 0;
  void bump() {
    state++;
  }
}

final planVersionProvider = NotifierProvider<PlanVersion, int>(PlanVersion.new);

/// 今天的计划（首页卡片用）
final todayPlanProvider = FutureProvider.autoDispose<PlanData>((ref) {
  ref.watch(planVersionProvider);
  return ref.watch(planApiProvider).load(dateOnly(DateTime.now()), days: 1);
});
