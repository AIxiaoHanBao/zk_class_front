import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/markdown.dart';
import '../auth/session.dart';
import '../engagement/ai_tasks_page.dart';
import 'courses_page.dart';
import 'kg_view.dart';

/// AI 个人笔记（课时）和侧重点总结（课程）。后端在 worker 里生成，这里轮询状态。
class AiReport {
  AiReport(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get status => j['status'] as String;
  String get error => j['error'] as String? ?? '';
  String get content => j['content_md'] as String? ?? '';
  Json get stats => (j['stats'] as Json?) ?? const {};
  int? get noteId => j['note_id'] as int?;
  bool get busy => status == 'pending' || status == 'processing';
  bool get ready => status == 'ready';
}

class AiReportsApi {
  AiReportsApi(this._c);
  final ApiClient _c;

  String _note(int cid, int iid) => '/courses/$cid/items/$iid/ai-note';

  Future<AiReport?> lessonNote(int cid, int iid) async {
    final j = await _c.get<Json?>(_note(cid, iid));
    return j == null ? null : AiReport(j);
  }

  Future<AiReport> startLessonNote(int cid, int iid) async =>
      AiReport(await _c.post<Json>(_note(cid, iid), {}));

  Future<AiReport?> focus(int cid) async {
    final j = await _c.get<Json?>('/courses/$cid/focus');
    return j == null ? null : AiReport(j);
  }

  Future<AiReport> startFocus(int cid) async =>
      AiReport(await _c.post<Json>('/courses/$cid/focus', {}));
}

final aiReportsApiProvider = Provider((ref) => AiReportsApi(ref.watch(apiClientProvider)));

/// 开始生成；没打开「允许 AI 分析」时问用户要不要打开，打开后重试一次。
Future<AiReport?> startWithConsent(
  BuildContext context,
  WidgetRef ref,
  Future<AiReport> Function() start,
) async {
  try {
    final res = await withAiConsent(
      context,
      ref,
      start,
      reason: 'AI 需要读取你在这门课里的标记、笔记和学习进度才能生成。',
    );
    if (res != null) ref.read(aiTasksVersionProvider.notifier).bump();
    return res;
  } on ApiException catch (e) {
    if (e.code == 4095) return null; // 已经在生成，接着轮询
    rethrow;
  }
}

/// 调用需要「允许 AI 分析」的接口；后端返回 4034 时问用户要不要打开，打开后重试一次。用户拒绝返回 null。
Future<T?> withAiConsent<T>(
  BuildContext context,
  WidgetRef ref,
  Future<T> Function() call, {
  required String reason,
}) async {
  try {
    return await call();
  } on ApiException catch (e) {
    if (e.code != 4034 || !context.mounted) rethrow;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('允许 AI 分析？'),
        content: Text('$reason可以随时在「我的」里关闭。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('允许并继续')),
        ],
      ),
    );
    if (yes != true) return null;
    await ref.read(sessionProvider.notifier).updatePrivacy(allowAiAnalysis: true);
    return await call();
  }
}

/// 轮询直到生成完成；返回最终结果（失败时也返回，由调用方显示原因）。
Future<AiReport?> pollReport(Future<AiReport?> Function() get, bool Function() alive) async {
  while (alive()) {
    final r = await get();
    if (r == null || !r.busy) return r;
    await Future<void>.delayed(const Duration(seconds: 3));
  }
  return null;
}

/// 学习页右上角的「AI 笔记」按钮：已有就打开，没有就生成（可重新生成）。
class AiNoteButton extends ConsumerWidget {
  const AiNoteButton({super.key, required this.courseId, required this.itemId});
  final int courseId;
  final int itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    if (!(me?.hasPerm('app:note:edit') ?? false)) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'AI 笔记',
      icon: const Icon(Icons.auto_awesome_outlined),
      onPressed: () => _open(context, ref),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final api = ref.read(aiReportsApiProvider);
    try {
      final last = await api.lessonNote(courseId, itemId);
      if (!context.mounted) return;
      if (last != null && last.ready && last.noteId != null) {
        final again = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('AI 笔记'),
            content: const Text('已经生成过这个课时的 AI 笔记。重新生成会覆盖上一版（扣 5 点）。'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('重新生成')),
              FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('查看')),
            ],
          ),
        );
        if (again == null || !context.mounted) return;
        if (!again) {
          context.push('/notes/${last.noteId}');
          return;
        }
      } else if (last == null || !last.busy) {
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('生成 AI 笔记'),
            content: Text(
              '${last?.status == 'failed' ? '上次生成失败：${last!.error}\n\n' : ''}'
              'AI 会读这个课时的内容（视频字幕 / 教案文字），结合你打的标记和笔记，整理成一篇带时间点链接的笔记。'
              '扣 5 点，失败自动退回。',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('生成')),
            ],
          ),
        );
        if (go != true || !context.mounted) return;
      }
      if (last == null || !last.busy) {
        await startWithConsent(context, ref, () => api.startLessonNote(courseId, itemId));
      }
      if (!context.mounted) return;
      final done = await showDialog<AiReport?>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ProgressDialog(poll: () => api.lessonNote(courseId, itemId)),
      );
      if (!context.mounted || done == null) return;
      if (done.ready && done.noteId != null) {
        context.push('/notes/${done.noteId}');
      } else if (done.status == 'failed') {
        showError(context, '生成失败：${done.error}');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class ProgressDialog extends StatefulWidget {
  const ProgressDialog({super.key, required this.poll, this.hint});
  final Future<AiReport?> Function() poll;

  /// 关掉后去哪里看结果
  final String? hint;

  @override
  State<ProgressDialog> createState() => ProgressDialogState();
}

class ProgressDialogState extends State<ProgressDialog> {
  bool _alive = true;
  final _sw = Stopwatch()..start();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    pollReport(widget.poll, () => _alive)
        .then((r) {
          if (mounted && _alive) Navigator.pop(context, r);
        })
        .catchError((Object e) {
          if (mounted && _alive) {
            Navigator.pop(context, AiReport({'id': 0, 'status': 'failed', 'error': '$e'}));
          }
        });
  }

  @override
  void dispose() {
    _alive = false;
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('AI 正在整理'),
    content: Row(
      children: [
        const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            '已用 ${_sw.elapsed.inSeconds} 秒。长视频可能要几分钟，可以先切到后台，'
            '随时在「AI 任务中心」查看是否完成或重新发送。'
            '${widget.hint != null ? '\n${widget.hint}' : ''}',
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () {
          Navigator.pop(context);
          context.push('/home/ai-tasks');
        },
        child: const Text('查看任务中心'),
      ),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('后台生成')),
    ],
  );
}

// ---------------- 学习分析：侧重点总结 + 知识图谱 ----------------

/// 课程的学习分析页：「侧重点」和「知识图谱」两个标签。
class FocusPage extends StatelessWidget {
  const FocusPage({super.key, required this.courseId, this.graph = false});
  final int courseId;
  final bool graph; // 直接打开知识图谱

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    initialIndex: graph ? 1 : 0,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('学习分析'),
        bottom: const TabBar(
          tabs: [
            Tab(text: '侧重点'),
            Tab(text: '知识图谱'),
          ],
        ),
      ),
      body: TabBarView(
        physics: const NeverScrollableScrollPhysics(), // 图谱要拖动，不能和左右滑动切换标签抢手势
        children: [
          _FocusTab(courseId: courseId),
          KgView(courseId: courseId),
        ],
      ),
    ),
  );
}

/// 侧重点总结：学习数据统计 + AI 写的总结。
class _FocusTab extends ConsumerStatefulWidget {
  const _FocusTab({required this.courseId});
  final int courseId;

  @override
  ConsumerState<_FocusTab> createState() => _FocusTabState();
}

class _FocusTabState extends ConsumerState<_FocusTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true; // 切到图谱再切回来不重新加载、不中断轮询

  AiReport? _r;
  bool _loading = true;
  Object? _err;
  bool _alive = true;

  late final AiReportsApi _api = ref.read(aiReportsApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _alive = false;
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await _api.focus(widget.courseId);
      if (!mounted) return;
      setState(() {
        _r = r;
        _loading = false;
      });
      if (r != null && r.busy) _follow();
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _follow() async {
    final r = await pollReport(() => _api.focus(widget.courseId), () => _alive);
    if (mounted && r != null) setState(() => _r = r);
  }

  Future<void> _generate() async {
    try {
      final r = await startWithConsent(context, ref, () => _api.startFocus(widget.courseId));
      if (!mounted) return;
      if (r != null) setState(() => _r = r);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final r = _r;
    final busy = r?.busy ?? false;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_err != null) {
      body = Center(child: Text(_err is ApiException ? (_err as ApiException).message : '$_err'));
    } else if (r == null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.insights_outlined, size: 48, color: theme.colorScheme.outline),
              const SizedBox(height: 12),
              const Text(
                '根据你在这门课里的标记、疑问、笔记和进度，AI 帮你总结关注点、疑问集中的地方和接下来的学习建议。',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _generate,
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('生成总结（5 点）'),
              ),
            ],
          ),
        ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!busy)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _generate,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('重新生成'),
              ),
            ),
          if (busy)
            const Card(
              child: ListTile(
                leading: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                title: Text('AI 正在生成…'),
                subtitle: Text('一般十几秒到一分钟'),
              ),
            ),
          if (r.status == 'failed')
            Card(
              color: theme.colorScheme.errorContainer,
              child: ListTile(title: const Text('生成失败'), subtitle: Text(r.error)),
            ),
          if (r.stats.isNotEmpty) _FocusStats(stats: r.stats),
          if (r.ready && r.content.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AppMarkdown(data: r.content),
              ),
            ),
          ],
        ],
      );
    }
    return body;
  }
}

class _FocusStats extends StatelessWidget {
  const _FocusStats({required this.stats});
  final Json stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = (stats['totals'] as Json?) ?? const {};
    final lessons = [for (final l in stats['lessons'] as List? ?? const []) l as Json];
    int n(Json j, String k) => j[k] as int? ?? 0;
    final top = [...lessons]..sort((a, b) => _score(b).compareTo(_score(a)));
    final hot = top.where((l) => _score(l) > 0).take(8).toList();
    final maxScore = hot.isEmpty ? 1 : _score(hot.first);

    Widget tile(String label, int v, IconData icon) => Expanded(
      child: Column(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(height: 4),
          Text('$v', style: theme.textTheme.titleLarge),
          Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
        ],
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                tile('已学完', n(t, 'done'), Icons.check_circle_outline),
                tile('重点', n(t, 'key'), Icons.star_outline_rounded),
                tile('疑问', n(t, 'question'), Icons.help_outline_rounded),
                tile('待复习', n(t, 'review'), Icons.replay_rounded),
                tile('笔记', n(t, 'notes'), Icons.sticky_note_2_outlined),
                tile('回看', n(t, 'rewatch'), Icons.fast_rewind_rounded),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '共 ${n(t, 'lessons')} 个课时',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
            ),
            if (hot.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('关注最多的课时', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              for (final l in hot)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(l['title'] as String, overflow: TextOverflow.ellipsis),
                          ),
                          Text(
                            [
                              if (n(l, 'key') > 0) '重点 ${n(l, 'key')}',
                              if (n(l, 'question') > 0) '疑问 ${n(l, 'question')}',
                              if (n(l, 'review') > 0) '复习 ${n(l, 'review')}',
                              if (n(l, 'notes') > 0) '笔记 ${n(l, 'notes')}',
                              if (n(l, 'rewatch') > 0) '回看 ${n(l, 'rewatch')}',
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: _score(l) / maxScore,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(3),
                        color: n(l, 'question') + n(l, 'rewatch') > 0
                            ? theme.colorScheme.tertiary
                            : theme.colorScheme.primary,
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  static int _score(Json l) =>
      (l['key'] as int? ?? 0) +
      (l['question'] as int? ?? 0) * 2 +
      (l['review'] as int? ?? 0) +
      (l['notes'] as int? ?? 0) +
      (l['rewatch'] as int? ?? 0);
}
