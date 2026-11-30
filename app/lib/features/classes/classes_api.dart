import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

class ClassInfo {
  ClassInfo(this.j);
  final Json j;

  int get id => j['id'] as int;
  String get name => j['name'] as String;
  String get description => j['description'] as String? ?? '';
  String get announcement => j['announcement'] as String? ?? '';
  bool get archived => j['archived'] as bool? ?? false;
  int get studentCount => j['student_count'] as int? ?? 0;
  String? get teacherName => j['teacher_name'] as String?;
  bool get isTeacher => j['my_role'] == 'teacher';
  bool get pending => j['my_status'] == 'pending';
  bool get muted => j['muted'] as bool? ?? false;
  String? get inviteCode => j['invite_code'] as String?;
  bool get joinOpen => j['join_open'] as bool? ?? true;
  bool get needApproval => j['need_approval'] as bool? ?? false;
}

class ChatFile {
  ChatFile(this.j);
  final Json j;
  String get filename => j['filename'] as String;
  String get url => j['url'] as String;
  String get mime => j['mime'] as String;
  int get size => j['size'] as int;
}

class ChatMsg {
  ChatMsg(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get kind => j['kind'] as String; // text / image / file / system
  String get content => j['content'] as String? ?? '';
  int? get userId => (j['user'] as Json?)?['id'] as int?;
  String get userName => (j['user'] as Json?)?['name'] as String? ?? '';
  ChatFile? get file => j['file'] == null ? null : ChatFile(j['file'] as Json);
  DateTime get createdAt => _date(j['created_at'])!;
}

class Member {
  Member(this.j);
  final Json j;
  int get userId => j['user_id'] as int;
  String get name => j['name'] as String;
  String? get username => j['username'] as String?;
  bool get isTeacher => j['role'] == 'teacher';
  bool get pending => j['status'] == 'pending';
  bool get muted => j['muted'] as bool? ?? false;
}

class Submission {
  Submission(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get content => j['content_md'] as String? ?? '';
  DateTime? get submittedAt => _date(j['submitted_at']);
  bool get late => j['late'] as bool? ?? false;
  int? get score => j['score'] as int?;
  String get feedback => j['feedback'] as String? ?? '';
  List<ChatFile> get files => [
    for (final f in j['files'] as List? ?? const []) ChatFile(f as Json),
  ];
}

class Assignment {
  Assignment(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get title => j['title'] as String;
  String get content => j['content_md'] as String? ?? '';
  DateTime? get dueAt => _date(j['due_at']);
  bool get allowLate => j['allow_late'] as bool? ?? false;
  int get maxScore => j['max_score'] as int? ?? 100;
  String get state => j['state'] as String; // open / late_ok / closed
  Submission? get mine =>
      j['mine'] == null ? null : Submission(j['mine'] as Json);
  int get submitted => j['submitted'] as int? ?? 0;
  int get graded => j['graded'] as int? ?? 0;
  int get students => j['students'] as int? ?? 0;
  List<ChatFile> get files => [
    for (final f in j['files'] as List? ?? const []) ChatFile(f as Json),
  ];
}

final myClassesProvider = FutureProvider.autoDispose<List<ClassInfo>>((
  ref,
) async {
  final list = await ref
      .watch(apiClientProvider)
      .get<List<dynamic>>('/classes');
  return [for (final c in list) ClassInfo(c as Json)];
});

final classProvider = FutureProvider.autoDispose.family<ClassInfo, int>((
  ref,
  id,
) async {
  return ClassInfo(
    await ref.watch(apiClientProvider).get<Json>('/classes/$id'),
  );
});

final membersProvider = FutureProvider.autoDispose.family<List<Member>, int>((
  ref,
  id,
) async {
  final list = await ref
      .watch(apiClientProvider)
      .get<List<dynamic>>('/classes/$id/members');
  return [for (final m in list) Member(m as Json)];
});

final assignmentsProvider = FutureProvider.autoDispose
    .family<List<Assignment>, int>((ref, id) async {
      final list = await ref
          .watch(apiClientProvider)
          .get<List<dynamic>>('/classes/$id/assignments');
      return [for (final a in list) Assignment(a as Json)];
    });

final assignmentProvider = FutureProvider.autoDispose
    .family<Assignment, (int, int)>((ref, k) async {
      return Assignment(
        await ref
            .watch(apiClientProvider)
            .get<Json>('/classes/${k.$1}/assignments/${k.$2}'),
      );
    });

/// 群聊实时连接：只收推送（发消息走 POST）。断线自动重连，30 秒一次心跳。
class ChatSocket {
  ChatSocket(this._api, this._tokens, this.classId, this.onEvent);

  final ApiClient _api;
  final Future<String?> Function() _tokens;
  final int classId;
  final void Function(Json event) onEvent;

  WebSocketChannel? _ch;
  Timer? _ping;
  Timer? _retry;
  bool _closed = false;
  int _attempt = 0;

  Future<void> connect() async {
    if (_closed) return;
    // 先调一次接口：access token 过期时会自动刷新，再拿新 token 连
    try {
      await _api.get<Json>('/classes/$classId');
    } catch (_) {}
    final token = await _tokens();
    if (token == null || _closed) return;
    final base = Uri.parse(AppConfig.apiBase);
    final uri = base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '${base.path}/classes/$classId/ws',
      queryParameters: {'token': token},
    );
    try {
      final ch = WebSocketChannel.connect(uri);
      await ch.ready;
      _ch = ch;
      _attempt = 0;
      _ping = Timer.periodic(
        const Duration(seconds: 30),
        (_) => ch.sink.add('ping'),
      );
      ch.stream.listen(
        (data) {
          final ev = jsonDecode(data as String) as Json;
          if (ev['type'] != 'pong') onEvent(ev);
        },
        onDone: _scheduleRetry,
        onError: (_) => _scheduleRetry(),
        cancelOnError: true,
      );
      onEvent({'type': 'connected'});
    } catch (e) {
      debugPrint('群聊连接失败：$e');
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _ping?.cancel();
    _ch = null;
    if (_closed) return;
    onEvent({'type': 'disconnected'});
    _attempt++;
    _retry?.cancel();
    _retry = Timer(
      Duration(seconds: (2 << _attempt.clamp(0, 4)).clamp(2, 30)),
      connect,
    );
  }

  void close() {
    _closed = true;
    _ping?.cancel();
    _retry?.cancel();
    _ch?.sink.close();
  }
}
