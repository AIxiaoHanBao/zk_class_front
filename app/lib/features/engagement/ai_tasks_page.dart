import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../courses/courses_page.dart' show showError;

// ---------------- 数据模型与接口 ----------------

class UserAiTaskCounts {
  const UserAiTaskCounts({
    this.active = 0,
    this.stuck = 0,
    this.failed = 0,
    this.ready = 0,
    this.attention = 0,
    this.total = 0,
  });

  factory UserAiTaskCounts.fromJson(Json? j) {
    if (j == null) return const UserAiTaskCounts();
    return UserAiTaskCounts(
      active: (j['active'] as num?)?.toInt() ?? 0,
      stuck: (j['stuck'] as num?)?.toInt() ?? 0,
      failed: (j['failed'] as num?)?.toInt() ?? 0,
      ready: (j['ready'] as num?)?.toInt() ?? 0,
      attention: (j['attention'] as num?)?.toInt() ?? 0,
      total: (j['total'] as num?)?.toInt() ?? 0,
    );
  }

  final int active;
  final int stuck;
  final int failed;
  final int ready;
  final int attention;
  final int total;

  /// 正常处理中（不含超时卡住）的任务数
  int get runningNormal => (active - stuck).clamp(0, active);
}

class UserAiTask {
  UserAiTask(this.j);
  final Json j;

  String get kind => j['kind'] as String? ?? '';
  String get kindName => j['kind_name'] as String? ?? kind;
  String get sub => j['sub'] as String? ?? '';
  int get id => (j['id'] as num).toInt();
  String get status => j['status'] as String? ?? '';
  bool get stuck => j['stuck'] as bool? ?? false;
  bool get canRetry => j['can_retry'] as bool? ?? false;
  String get retryHint => j['retry_hint'] as String? ?? '';
  String get error => j['error'] as String? ?? '';
  String get title => j['title'] as String? ?? '';
  String? get route => j['route'] as String?;
  String? get resultRoute => j['result_route'] as String?;
  DateTime get createdAt => DateTime.parse(j['created_at'] as String).toLocal();
  DateTime get updatedAt => DateTime.parse(j['updated_at'] as String).toLocal();

  String get key => '$kind:$id';
  bool get isReady => status == 'ready';
  bool get isFailed => status == 'failed';
  bool get isPending => status == 'pending';
  bool get isProcessing => status == 'processing';
  bool get isBusy => isPending || isProcessing;
}

class UserAiTasksPageData {
  const UserAiTasksPageData({
    required this.counts,
    required this.items,
    required this.total,
  });

  factory UserAiTasksPageData.fromJson(Json j) => UserAiTasksPageData(
        counts: UserAiTaskCounts.fromJson(j['counts'] as Json?),
        items: [for (final e in (j['items'] as List? ?? const [])) UserAiTask(e as Json)],
        total: (j['total'] as num?)?.toInt() ?? 0,
      );

  final UserAiTaskCounts counts;
  final List<UserAiTask> items;
  final int total;
}

class AiTasksApi {
  AiTasksApi(this._c);
  final ApiClient _c;

  Future<UserAiTasksPageData> list({String? status, String? kind, int page = 1, int size = 30}) async {
    final j = await _c.get<Json>(
      '/ai/tasks',
      query: {
        'status': ?status,
        'kind': ?kind,
        'page': page,
        'size': size,
      },
    );
    return UserAiTasksPageData.fromJson(j);
  }

  Future<void> retry(String kind, int id) async {
    await _c.post<Json>('/ai/tasks/retry', {'kind': kind, 'id': id});
  }
}

final aiTasksApiProvider = Provider((ref) => AiTasksApi(ref.watch(apiClientProvider)));

/// 任意页面新发起 AI 任务或重试后 +1，让首页和任务中心立刻刷新
class AiTasksVersion extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final aiTasksVersionProvider = NotifierProvider<AiTasksVersion, int>(AiTasksVersion.new);

/// 轻量实时任务摘要流：有正在运行的任务时每 5 秒轮询一次，空闲时每 45 秒检查一次
final aiTasksLiveProvider = StreamProvider.autoDispose<UserAiTasksPageData>((ref) async* {
  ref.watch(aiTasksVersionProvider);
  final api = ref.watch(aiTasksApiProvider);
  var alive = true;
  ref.onDispose(() => alive = false);
  while (alive) {
    var fast = false;
    try {
      final data = await api.list(size: 20);
      if (!alive) break;
      yield data;
      fast = data.counts.active > 0;
    } catch (_) {
      // 网络波动时稍后重试，不打断用户当前界面
    }
    await Future<void>.delayed(Duration(seconds: fast ? 5 : 45));
  }
});

// ---------------- 首页实时任务状态条与顶部徽标入口 ----------------

/// 首页右上角紧凑入口按钮（带进行中/失败小红点徽标）
class AiTasksHeaderButton extends ConsumerWidget {
  const AiTasksHeaderButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(aiTasksLiveProvider).value?.counts ?? const UserAiTaskCounts();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasAttention = counts.attention > 0;
    final hasActive = counts.active > 0;
    final badgeCount = hasAttention ? counts.attention : counts.active;
    final badgeColor = hasAttention ? AppColors.coral : AppColors.aiColorOf(context);

    return Material(
      color: isDark ? Colors.white.withValues(alpha: 0.10) : Colors.white.withValues(alpha: 0.88),
      shape: CircleBorder(
        side: BorderSide(
          color: (hasAttention || hasActive)
              ? badgeColor.withValues(alpha: 0.45)
              : AppColors.borderOf(context),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: 'AI 任务进度',
        onPressed: () async {
          hapticSelect();
          await context.push('/home/ai-tasks');
          ref.read(aiTasksVersionProvider.notifier).bump();
        },
        icon: Badge(
          isLabelVisible: badgeCount > 0,
          backgroundColor: badgeColor,
          textColor: Colors.white,
          label: Text(
            badgeCount > 99 ? '99+' : '$badgeCount',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          child: Icon(
            Icons.auto_awesome_rounded,
            size: 20,
            color: hasAttention
                ? AppColors.coral
                : (hasActive ? AppColors.aiColorOf(context) : (isDark ? Colors.white : AppColors.navy)),
          ),
        ),
      ),
    );
  }
}

/// 首页中部实时 AI 任务提示条：有处理中或失败/超时任务时自动出现，一眼知道是否需要重发
class AiTasksHomeStrip extends ConsumerWidget {
  const AiTasksHomeStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(aiTasksLiveProvider).value;
    if (data == null) return const SizedBox.shrink();
    final c = data.counts;
    if (c.active == 0 && c.attention == 0) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final hasAttention = c.attention > 0;
    final accent = hasAttention ? AppColors.coral : AppColors.aiColorOf(context);
    final latest = data.items.where((t) => hasAttention ? t.canRetry : t.isBusy).firstOrNull;

    final title = hasAttention
        ? '${c.attention} 项 AI 任务失败或超时，建议重新发送'
        : '${c.active} 项 AI 任务正在后台处理中';
    final sub = latest != null
        ? '${latest.kindName} · ${latest.title.isEmpty ? latest.retryHint : latest.title}'
        : (hasAttention ? '点击查看具体失败原因并一键重发' : '处理完成后自动更新，无需重复点击生成');

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
        radius: 16,
        shadow: false,
        color: Color.alphaBlend(accent.withValues(alpha: isDark ? 0.16 : 0.07), cs.surface),
        borderColor: accent.withValues(alpha: isDark ? 0.36 : 0.25),
        onTap: () async {
          await context.push('/home/ai-tasks');
          ref.read(aiTasksVersionProvider.notifier).bump();
        },
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.24 : 0.13),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: hasAttention
                  ? Icon(Icons.error_outline_rounded, size: 19, color: accent)
                  : SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: accent),
                    ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: cs.outline),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            StatusPill(
              hasAttention ? '去处理' : '看进度',
              color: accent,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- AI 任务中心完整页面 ----------------

/// 用户侧 AI 任务中心：集中查看自己发起的所有 AI 笔记、闪卡、图谱、总结、字幕、分章节、知识库入库与媒体处理状态，
/// 明确提示是否需要重新发送，支持一键重发与一键直达结果页。
class AiTasksPage extends ConsumerStatefulWidget {
  const AiTasksPage({super.key, this.initialFilter});

  /// 可选初始筛选：null(全部) / active(处理中) / attention(需处理) / ready(已完成)
  final String? initialFilter;

  @override
  ConsumerState<AiTasksPage> createState() => _AiTasksPageState();
}

class _AiTasksPageState extends ConsumerState<AiTasksPage> {
  late final AiTasksApi _api = ref.read(aiTasksApiProvider);
  late String? _statusFilter = widget.initialFilter;
  UserAiTasksPageData? _data;
  Object? _err;
  bool _loading = true;
  final Set<String> _retrying = {};
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _schedulePoll(UserAiTasksPageData d) {
    _pollTimer?.cancel();
    if (d.counts.active > 0) {
      _pollTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) _load(silent: true);
      });
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = _data == null);
    try {
      final d = await _api.list(status: _statusFilter, size: 50);
      if (!mounted) return;
      setState(() {
        _data = d;
        _err = null;
        _loading = false;
      });
      _schedulePoll(d);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = e;
        _loading = false;
      });
    }
  }

  Future<void> _retry(UserAiTask task) async {
    hapticTap();
    setState(() => _retrying.add(task.key));
    try {
      await _api.retry(task.kind, task.id);
      ref.read(aiTasksVersionProvider.notifier).bump();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已重新发送「${task.kindName}」，正在排队处理')),
        );
      }
      await _load(silent: true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _retrying.remove(task.key));
    }
  }

  void _selectFilter(String? status) {
    if (_statusFilter == status) return;
    hapticSelect();
    setState(() {
      _statusFilter = status;
      _loading = true;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final d = _data;
    final counts = d?.counts ?? const UserAiTaskCounts();

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 任务中心'),
        actions: [
          IconButton(
            tooltip: '刷新状态',
            onPressed: () {
              hapticSelect();
              _load();
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
          children: [
            PageContent(
              maxWidth: 880,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 顶部筛选与状态总览胶囊条
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterPill(
                          label: '全部',
                          count: counts.total,
                          color: AppColors.indigo,
                          selected: _statusFilter == null,
                          onTap: () => _selectFilter(null),
                        ),
                        _FilterPill(
                          label: '处理中',
                          count: counts.active,
                          color: AppColors.aiColorOf(context),
                          selected: _statusFilter == 'active',
                          onTap: () => _selectFilter('active'),
                        ),
                        _FilterPill(
                          label: '失败/超时',
                          count: counts.attention,
                          color: AppColors.coral,
                          selected: _statusFilter == 'attention',
                          onTap: () => _selectFilter('attention'),
                        ),
                        _FilterPill(
                          label: '已完成',
                          count: counts.ready,
                          color: AppColors.success,
                          selected: _statusFilter == 'ready',
                          onTap: () => _selectFilter('ready'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // 顶部行动指引说明条
                  if (d != null && (counts.active > 0 || counts.attention > 0)) ...[
                    SoftCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      radius: 16,
                      shadow: false,
                      color: (counts.attention > 0 ? AppColors.coral : AppColors.aiColorOf(context))
                          .withValues(alpha: isDark ? 0.14 : 0.07),
                      borderColor: (counts.attention > 0 ? AppColors.coral : AppColors.aiColorOf(context))
                          .withValues(alpha: 0.26),
                      child: Row(
                        children: [
                          Icon(
                            counts.attention > 0 ? Icons.tips_and_updates_outlined : Icons.sync_rounded,
                            size: 18,
                            color: counts.attention > 0 ? AppColors.coral : AppColors.aiColorOf(context),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              counts.attention > 0
                                  ? '有 ${counts.attention} 项任务执行失败或长时间未响应，点击下方「重新发送」即可重试（失败任务的点数已退回）。'
                                  : '当前有 ${counts.active} 项任务正在后台运行，本页每 4 秒自动刷新进度，暂无需重复发送。',
                              style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_loading && d == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 72),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_err != null && d == null)
                    ErrorStateView(
                      message: _err is ApiException ? (_err as ApiException).message : '$_err',
                      onRetry: _load,
                    )
                  else if (d == null || d.items.isEmpty)
                    EmptyStateView(
                      icon: _statusFilter == 'attention'
                          ? Icons.check_circle_outline_rounded
                          : Icons.auto_awesome_outlined,
                      color: _statusFilter == 'attention' ? AppColors.success : AppColors.indigo,
                      title: switch (_statusFilter) {
                        'active' => '当前没有正在处理的 AI 任务',
                        'attention' => '没有失败或超时的任务',
                        'ready' => '还没有已完成的 AI 任务',
                        _ => '还没有发起过 AI 任务',
                      },
                      message: switch (_statusFilter) {
                        'attention' => '所有已发起的任务都在正常运行或已顺利完成',
                        _ => '当你生成 AI 笔记、复习闪卡、知识图谱、视频字幕或上传文档/知识库资料时，进度和结果都会汇总在这里',
                      },
                    )
                  else ...[
                    for (int i = 0; i < d.items.length; i++) ...[
                      _TaskCard(
                        task: d.items[i],
                        retrying: _retrying.contains(d.items[i].key),
                        onRetry: () => _retry(d.items[i]),
                        onOpenResult: d.items[i].resultRoute == null
                            ? null
                            : () {
                                hapticSelect();
                                context.push(d.items[i].resultRoute!);
                              },
                        onOpenSource: d.items[i].route == null
                            ? null
                            : () {
                                hapticSelect();
                                context.push(d.items[i].route!);
                              },
                      ),
                      if (i + 1 < d.items.length) const SizedBox(height: 10),
                    ],
                    if (d.total > d.items.length)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(
                          '仅展示最近 ${d.items.length} 条记录（共 ${d.total} 条）',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: cs.outline),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? color.withValues(alpha: isDark ? 0.26 : 0.13) : cs.surface,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? color.withValues(alpha: 0.48) : AppColors.borderOf(context),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? color : cs.onSurfaceVariant,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: selected ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.retrying,
    required this.onRetry,
    this.onOpenResult,
    this.onOpenSource,
  });

  final UserAiTask task;
  final bool retrying;
  final VoidCallback onRetry;
  final VoidCallback? onOpenResult;
  final VoidCallback? onOpenSource;

  (IconData, Color) _kindVisual(BuildContext context) {
    if (task.kind == 'report') {
      return switch (task.sub) {
        'lesson_note' => (Icons.auto_awesome_rounded, AppColors.indigo),
        'cards' => (Icons.style_rounded, AppColors.coral),
        'graph' => (Icons.hub_outlined, AppColors.aiColorOf(context)),
        _ => (Icons.insights_rounded, AppColors.blue),
      };
    }
    return switch (task.kind) {
      'subtitle' => (Icons.closed_caption_rounded, AppColors.aiColorOf(context)),
      'outline' => (Icons.format_list_numbered_rounded, AppColors.indigo),
      'kb' => (Icons.library_books_outlined, AppColors.success),
      'video' => (Icons.movie_outlined, AppColors.warning),
      'document' => (Icons.description_outlined, AppColors.blue),
      _ => (Icons.memory_rounded, AppColors.indigo),
    };
  }

  String _relativeTime(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inSeconds < 45) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    return '${t.month}-${t.day} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final (icon, kindColor) = _kindVisual(context);

    final (statusLabel, statusColor, statusIcon) = task.isReady
        ? ('已完成', AppColors.success, Icons.check_circle_rounded)
        : task.isFailed
            ? ('处理失败', AppColors.danger, Icons.error_outline_rounded)
            : task.stuck
                ? ('疑似超时', AppColors.warning, Icons.hourglass_bottom_rounded)
                : task.isProcessing
                    ? ('处理中', AppColors.aiColorOf(context), Icons.sync_rounded)
                    : ('排队中', AppColors.indigo, Icons.schedule_rounded);

    return SoftCard(
      padding: const EdgeInsets.all(15),
      radius: 18,
      borderColor: task.canRetry
          ? statusColor.withValues(alpha: isDark ? 0.42 : 0.30)
          : AppColors.borderOf(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(icon: icon, color: kindColor, boxSize: 38, size: 19, radius: 12),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          task.kindName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: kindColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '· ${_relativeTime(task.updatedAt)}',
                          style: TextStyle(fontSize: 11.5, color: cs.outline),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      task.title.isEmpty ? '任务 #${task.id}' : task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14.5,
                        color: isDark ? Colors.white : AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (task.isBusy && !task.stuck)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: isDark ? 0.22 : 0.11),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: statusColor),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        statusLabel,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: statusColor),
                      ),
                    ],
                  ),
                )
              else
                StatusPill(statusLabel, color: statusColor, icon: statusIcon),
            ],
          ),
          // 明确告诉用户当前是否需要重发 + 失败原因
          if (task.retryHint.isNotEmpty || task.error.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: task.canRetry
                    ? statusColor.withValues(alpha: isDark ? 0.14 : 0.07)
                    : AppColors.softSurfaceOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (task.error.isNotEmpty) ...[
                    Text(
                      '失败原因：${task.error}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    task.retryHint,
                    style: TextStyle(
                      fontSize: 12,
                      color: task.canRetry ? cs.onSurfaceVariant : cs.outline,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (task.canRetry || (task.isReady && onOpenResult != null) || (!task.isReady && onOpenSource != null)) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (task.canRetry)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.coral,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(88, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: retrying ? null : onRetry,
                    icon: retrying
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.replay_rounded, size: 17),
                    label: Text(retrying ? '正在重发…' : '重新发送', style: const TextStyle(fontSize: 13)),
                  ),
                if (task.isReady && onOpenResult != null)
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.success.withValues(alpha: isDark ? 0.24 : 0.12),
                      foregroundColor: isDark ? Colors.white : AppColors.success,
                      minimumSize: const Size(88, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: onOpenResult,
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('查看结果', style: TextStyle(fontSize: 13)),
                  )
                else if (!task.isReady && onOpenSource != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(80, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: onOpenSource,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    label: const Text('打开原页面', style: TextStyle(fontSize: 12.5)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
