import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_fab.dart';
import '../../core/api_client.dart';
import '../auth/session.dart';
import '../courses/course_forms.dart' show promptText;
import '../courses/courses_api.dart';
import '../courses/courses_page.dart' show CourseCard, showError;
import '../courses/models.dart';
import 'assignment_page.dart';
import 'class_report_tab.dart';
import 'classes_api.dart';

class ClassDetailPage extends ConsumerWidget {
  const ClassDetailPage({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(classProvider(id))
        .when(
          loading: () => Scaffold(
            appBar: AppBar(),
            body: const Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Scaffold(
            appBar: AppBar(),
            body: Center(child: Text(e is ApiException ? e.message : '$e')),
          ),
          data: (c) => _ClassView(info: c),
        );
  }
}

class _ClassView extends ConsumerWidget {
  const _ClassView({required this.info});
  final ClassInfo info;

  ApiClient _api(WidgetRef ref) => ref.read(apiClientProvider);

  Future<void> _patch(BuildContext context, WidgetRef ref, Json body) async {
    try {
      await _api(ref).patch<Json>('/classes/${info.id}', body);
      ref.invalidate(classProvider(info.id));
      ref.invalidate(myClassesProvider);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _menu(BuildContext context, WidgetRef ref, String v) async {
    switch (v) {
      case 'announce':
        final t = await promptText(
          context,
          title: '群公告',
          initial: info.announcement,
          multiline: true,
          required: false,
        );
        if (t != null && context.mounted) {
          await _patch(context, ref, {'announcement': t});
        }
      case 'reset':
        try {
          await _api(ref).post<Json>('/classes/${info.id}/invite-code/reset');
          ref.invalidate(classProvider(info.id));
        } catch (e) {
          if (context.mounted) showError(context, e);
        }
      case 'toggle_join':
        await _patch(context, ref, {'join_open': !info.joinOpen});
      case 'toggle_approval':
        await _patch(context, ref, {'need_approval': !info.needApproval});
      case 'archive':
        await _patch(context, ref, {'archived': !info.archived});
      case 'leave' || 'delete':
        final leave = v == 'leave';
        final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(leave ? '退出班级' : '删除班级'),
            content: Text(leave ? '退出后看不到班级课程、群聊和作业。' : '班级、群聊记录和作业都会删除，不能恢复。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(leave ? '退出' : '删除'),
              ),
            ],
          ),
        );
        if (yes != true) return;
        try {
          if (leave) {
            await _api(ref).post<Json>('/classes/${info.id}/leave');
          } else {
            await _api(ref).delete<void>('/classes/${info.id}');
          }
          ref.invalidate(myClassesProvider);
          if (context.mounted) context.pop();
        } catch (e) {
          if (context.mounted) showError(context, e);
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return DefaultTabController(
      length: info.isTeacher ? 5 : 3,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(info.name, overflow: TextOverflow.ellipsis),
              Text(
                [
                  if (!info.isTeacher && info.teacherName != null)
                    info.teacherName!,
                  '${info.studentCount} 名学生',
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ),
          actions: [
            if (info.isTeacher && info.inviteCode != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ActionChip(
                  avatar: const Icon(Icons.key_rounded, size: 16),
                  label: Text(
                    '邀请码 ${info.inviteCode}${info.joinOpen ? '' : '（已关闭）'}',
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: info.inviteCode!));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('邀请码已复制，发给学生就能加入')),
                    );
                  },
                ),
              ),
            PopupMenuButton<String>(
              onSelected: (v) => _menu(context, ref, v),
              itemBuilder: (_) => [
                if (info.isTeacher) ...[
                  const PopupMenuItem(value: 'announce', child: Text('编辑群公告')),
                  const PopupMenuItem(value: 'reset', child: Text('重置邀请码')),
                  PopupMenuItem(
                    value: 'toggle_join',
                    child: Text(info.joinOpen ? '关闭加入' : '开放加入'),
                  ),
                  PopupMenuItem(
                    value: 'toggle_approval',
                    child: Text(info.needApproval ? '加入不需要审核' : '加入需要审核'),
                  ),
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(info.archived ? '取消归档' : '归档班级'),
                  ),
                  const PopupMenuItem(value: 'delete', child: Text('删除班级')),
                ] else
                  const PopupMenuItem(value: 'leave', child: Text('退出班级')),
              ],
            ),
          ],
          bottom: TabBar(
            tabs: [
              const Tab(text: '群聊'),
              const Tab(text: '作业'),
              const Tab(text: '课程'),
              if (info.isTeacher) const Tab(text: '学情'),
              if (info.isTeacher) const Tab(text: '成员'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ChatTab(info: info),
            _AssignmentsTab(info: info),
            _CoursesTab(info: info),
            if (info.isTeacher) ClassReportTab(info: info),
            if (info.isTeacher) _MembersTab(info: info),
          ],
        ),
      ),
    );
  }
}

// ---------------- 群聊 ----------------

class ChatTab extends ConsumerStatefulWidget {
  const ChatTab({super.key, required this.info});
  final ClassInfo info;

  @override
  ConsumerState<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends ConsumerState<ChatTab>
    with AutomaticKeepAliveClientMixin {
  final _msgs = <ChatMsg>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  ChatSocket? _socket;
  bool _online = false;
  bool _loadingOlder = false;
  bool _noMore = false;
  bool _sending = false;
  late String _announcement = widget.info.announcement;

  @override
  bool get wantKeepAlive => true;

  ApiClient get _api => ref.read(apiClientProvider);
  String get _base => '/classes/${widget.info.id}';

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _socket = ChatSocket(
      _api,
      () => ref.read(tokenStorageProvider).access,
      widget.info.id,
      _onEvent,
    )..connect();
  }

  @override
  void dispose() {
    _socket?.close();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onEvent(Json ev) {
    if (!mounted) return;
    switch (ev['type']) {
      case 'connected':
        setState(() => _online = true);
        _loadHistory(merge: true); // 断线期间的消息补上
      case 'disconnected':
        setState(() => _online = false);
      case 'message':
        _add([ChatMsg(ev['message'] as Json)]);
      case 'announcement':
        setState(() => _announcement = ev['announcement'] as String? ?? '');
    }
  }

  void _add(List<ChatMsg> list) {
    final ids = {for (final m in _msgs) m.id};
    final fresh = list.where((m) => !ids.contains(m.id)).toList();
    if (fresh.isEmpty) return;
    final atBottom =
        !_scroll.hasClients ||
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 80;
    setState(
      () => _msgs
        ..addAll(fresh)
        ..sort((a, b) => a.id.compareTo(b.id)),
    );
    if (atBottom) _toBottom();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _loadHistory({bool merge = false}) async {
    try {
      final list = await _api.get<List<dynamic>>(
        '$_base/messages',
        query: {'limit': 50},
      );
      _add([for (final m in list) ChatMsg(m as Json)]);
      if (!merge) _toBottom();
    } catch (e, st) {
      debugPrint('加载群聊历史失败：$e\n$st');
    }
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || _noMore || _msgs.isEmpty) return;
    setState(() => _loadingOlder = true);
    try {
      final list = await _api.get<List<dynamic>>(
        '$_base/messages',
        query: {'limit': 50, 'before_id': _msgs.first.id},
      );
      final older = [for (final m in list) ChatMsg(m as Json)];
      setState(() {
        _noMore = older.length < 50;
        _msgs.insertAll(0, older);
      });
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  Future<void> _send({int? fileId}) async {
    final text = _input.text.trim();
    if (text.isEmpty && fileId == null) return;
    setState(() => _sending = true);
    try {
      final m = await _api.post<Json>('$_base/messages', {
        'kind': fileId == null ? 'text' : 'file',
        'content': fileId == null ? text : '',
        'file_id': ?fileId,
      });
      if (fileId == null) _input.clear();
      _add([ChatMsg(m)]); // 推送也会到，按 id 去重
      _toBottom();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: uploadExtensions,
    );
    if (files.isEmpty) return;
    setState(() => _sending = true);
    try {
      final id = await ref.read(coursesApiProvider).upload(files.first);
      await _send(fileId: id);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final me = ref.watch(sessionProvider).value;
    final scheme = Theme.of(context).colorScheme;
    final readOnly = widget.info.archived || widget.info.muted;
    return Column(
      children: [
        if (_announcement.isNotEmpty)
          Container(
            width: double.infinity,
            color: scheme.primaryContainer.withValues(alpha: 0.5),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              '📢 $_announcement',
              style: TextStyle(color: scheme.onPrimaryContainer),
            ),
          ),
        if (!_online)
          Container(
            width: double.infinity,
            color: scheme.errorContainer.withValues(alpha: 0.5),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              '正在连接…新消息可能会晚一点到',
              style: TextStyle(fontSize: 12, color: scheme.onErrorContainer),
            ),
          ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.pixels <= 40) _loadOlder();
              return false;
            },
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(12),
              itemCount: _msgs.length,
              itemBuilder: (_, i) =>
                  _Bubble(msg: _msgs[i], mine: _msgs[i].userId == me?.id),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: readOnly
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      widget.info.muted ? '你已被老师禁言' : '班级已归档，只能查看',
                      style: TextStyle(color: scheme.outline),
                    ),
                  )
                : Row(
                    children: [
                      IconButton(
                        tooltip: '发送图片或文件',
                        icon: const Icon(Icons.attach_file_rounded),
                        onPressed: _sending ? null : _attach,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _input,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: '说点什么…',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filled(
                        icon: const Icon(Icons.send_rounded),
                        onPressed: _sending ? null : _send,
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.msg, required this.mine});
  final ChatMsg msg;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = msg.createdAt;
    final time =
        '${t.month}-${t.day} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (msg.kind == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Text(
            '${msg.content} · $time',
            style: TextStyle(fontSize: 12, color: scheme.outline),
          ),
        ),
      );
    }
    final f = msg.file;
    Widget body;
    if (msg.kind == 'image' && f != null) {
      body = GestureDetector(
        onTap: () =>
            launchUrl(Uri.parse(f.url), mode: LaunchMode.externalApplication),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220, maxHeight: 220),
            child: Image.network(
              f.url,
              errorBuilder: (_, _, _) => Container(
                width: 140,
                height: 96,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                alignment: Alignment.center,
                child: const Icon(Icons.broken_image_outlined, size: 28),
              ),
            ),
          ),
        ),
      );
    } else if (f != null) {
      body = InkWell(
        onTap: () =>
            launchUrl(Uri.parse(f.url), mode: LaunchMode.externalApplication),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.insert_drive_file_outlined, size: 20),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${f.filename}  ${formatBytes(f.size)}',
                style: const TextStyle(decoration: TextDecoration.underline),
              ),
            ),
          ],
        ),
      );
    } else {
      body = SelectableText(msg.content);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(
            mine ? time : '${msg.userName}  $time',
            style: TextStyle(fontSize: 11, color: scheme.outline),
          ),
          const SizedBox(height: 2),
          Container(
            constraints: const BoxConstraints(maxWidth: 520),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: mine
                  ? scheme.primary.withValues(alpha: 0.14)
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: body,
          ),
        ],
      ),
    );
  }
}

// ---------------- 作业 ----------------

class _AssignmentsTab extends ConsumerWidget {
  const _AssignmentsTab({required this.info});
  final ClassInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(assignmentsProvider(info.id));
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: info.isTeacher
          ? AppFab(
              onPressed: () async {
                if (await showAssignmentForm(context, ref, info.id)) {
                  ref.invalidate(assignmentsProvider(info.id));
                }
              },
              icon: const Icon(Icons.assignment_add),
              label: '布置作业',
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(assignmentsProvider(info.id).future),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (list) => list.isEmpty
              ? ListView(
                  children: [
                    const SizedBox(height: 100),
                    Center(
                      child: Text(
                        info.isTeacher ? '还没有布置作业' : '暂时没有作业',
                        style: TextStyle(color: scheme.outline),
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                  children: [
                    for (final a in list)
                      Card(
                        child: ListTile(
                          leading: Icon(
                            Icons.assignment_outlined,
                            color: scheme.primary,
                          ),
                          title: Text(a.title),
                          subtitle: Text(
                            [
                              a.dueAt == null
                                  ? '不限时间'
                                  : '截止 ${dueText(a.dueAt!)}',
                              if (info.isTeacher)
                                '已交 ${a.submitted}/${a.students} · 已批 ${a.graded}',
                            ].join(' · '),
                          ),
                          trailing: info.isTeacher
                              ? const Icon(Icons.chevron_right_rounded)
                              : _StatusChip(a: a),
                          onTap: () async {
                            await context.push(
                              '/classes/${info.id}/assignments/${a.id}',
                            );
                            ref.invalidate(assignmentsProvider(info.id));
                          },
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

String dueText(DateTime d) =>
    '${d.month}月${d.day}日 ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.a});
  final Assignment a;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = a.mine;
    final (text, color) = s?.score != null
        ? ('${s!.score} 分', const Color(0xFF2E9D6A))
        : s != null
        ? (s.late ? '已迟交' : '已提交', scheme.primary)
        : a.state == 'closed'
        ? ('已截止', scheme.error)
        : a.state == 'late_ok'
        ? ('可补交', scheme.error)
        : ('未提交', scheme.outline);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 12)),
    );
  }
}

// ---------------- 课程 ----------------

final _classCoursesProvider = FutureProvider.autoDispose
    .family<List<Course>, int>((ref, id) async {
      final list = await ref
          .watch(apiClientProvider)
          .get<List<dynamic>>('/classes/$id/courses');
      return [for (final c in list) Course.fromJson(c as Json)];
    });

class _CoursesTab extends ConsumerWidget {
  const _CoursesTab({required this.info});
  final ClassInfo info;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    // 可以布置：自己的课程 + 课程广场里的课程
    final api = ref.read(apiClientProvider);
    final mine = [
      for (final c in await api.get<List<dynamic>>('/courses/mine'))
        Course.fromJson(c as Json),
    ].where((c) => !c.isSystem).toList();
    final plaza = [
      for (final c
          in (await api.get<Json>(
                '/courses/plaza',
                query: {'size': 50},
              ))['items']
              as List)
        Course.fromJson(c as Json),
    ];
    if (!context.mounted) return;
    final picked = await showModalBottomSheet<Course>(
      context: context,
      showDragHandle: true,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.7,
        child: ListView(
          children: [
            const ListTile(
              title: Text(
                '我的课程',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (mine.isEmpty)
              const ListTile(dense: true, title: Text('还没有自建课程')),
            for (final c in mine)
              ListTile(
                title: Text(c.title),
                subtitle: Text('${c.lessonCount} 个课时'),
                onTap: () => Navigator.pop(ctx, c),
              ),
            const ListTile(
              title: Text(
                '课程广场',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            for (final c in plaza)
              ListTile(
                title: Text(c.title),
                subtitle: Text('${c.lessonCount} 个课时 · ${c.category}'),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    try {
      await api.post<Json>('/classes/${info.id}/courses', {
        'course_id': picked.id,
      });
      ref.invalidate(_classCoursesProvider(info.id));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_classCoursesProvider(info.id));
    return Scaffold(
      floatingActionButton: info.isTeacher
          ? AppFab(
              onPressed: () => _add(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: '布置课程',
            )
          : null,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) => list.isEmpty
            ? Center(
                child: Text(info.isTeacher ? '把课程布置给班级，学生就能直接学' : '老师还没有布置课程'),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                children: [
                  for (final c in list)
                    Stack(
                      children: [
                        CourseCard(course: c),
                        if (info.isTeacher)
                          Positioned(
                            right: 4,
                            bottom: 4,
                            child: IconButton(
                              tooltip: '从班级移除',
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                size: 20,
                              ),
                              onPressed: () async {
                                await ref
                                    .read(apiClientProvider)
                                    .delete<void>(
                                      '/classes/${info.id}/courses/${c.id}',
                                    );
                                ref.invalidate(_classCoursesProvider(info.id));
                              },
                            ),
                          ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }
}

// ---------------- 成员（老师）----------------

class _MembersTab extends ConsumerWidget {
  const _MembersTab({required this.info});
  final ClassInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(membersProvider(info.id));
    final api = ref.read(apiClientProvider);
    final scheme = Theme.of(context).colorScheme;
    Future<void> act(Future<void> Function() f) async {
      try {
        await f();
        ref.invalidate(membersProvider(info.id));
        ref.invalidate(classProvider(info.id));
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (list) => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final m in list)
            ListTile(
              leading: CircleAvatar(child: Text(m.name.characters.first)),
              title: Text(m.isTeacher ? '${m.name}（老师）' : m.name),
              subtitle: Text(
                [
                  if (m.username != null) '@${m.username}',
                  if (m.pending) '等待审核',
                  if (m.muted) '已禁言',
                ].join(' · '),
              ),
              trailing: m.isTeacher
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (m.pending)
                          FilledButton.tonal(
                            onPressed: () => act(
                              () => api.patch<Json>(
                                '/classes/${info.id}/members/${m.userId}',
                                {'approve': true},
                              ),
                            ),
                            child: const Text('通过'),
                          ),
                        PopupMenuButton<String>(
                          onSelected: (v) => act(() async {
                            if (v == 'mute') {
                              await api.patch<Json>(
                                '/classes/${info.id}/members/${m.userId}',
                                {'muted': !m.muted},
                              );
                            } else {
                              await api.delete<void>(
                                '/classes/${info.id}/members/${m.userId}',
                              );
                            }
                          }),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'mute',
                              child: Text(m.muted ? '解除禁言' : '禁言'),
                            ),
                            PopupMenuItem(
                              value: 'remove',
                              child: Text(
                                '移出班级',
                                style: TextStyle(color: scheme.error),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}
