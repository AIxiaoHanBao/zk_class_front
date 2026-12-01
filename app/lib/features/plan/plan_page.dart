import 'dart:math' as math;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';
import '../auth/session.dart';
import '../courses/courses_page.dart';
import 'plan_api.dart';

/// 计划页：周视图（时间网格，长按拖动调整）/ 日视图（列表），AI 排课、排课设置、订阅到日历。
class PlanPage extends ConsumerStatefulWidget {
  const PlanPage({super.key});

  @override
  ConsumerState<PlanPage> createState() => _PlanPageState();
}

const _palette = [
  Color(0xFF3D7BF7),
  Color(0xFF16A6A0),
  Color(0xFFF08C2E),
  Color(0xFF8B5CF6),
  Color(0xFFE5578A),
  Color(0xFF4CAF7A),
  Color(0xFFB8860B),
  Color(0xFF607D8B),
];

Color courseColor(int courseId) => _palette[courseId % _palette.length];

class _PlanPageState extends ConsumerState<PlanPage> {
  late final PlanApi _api = ref.read(planApiProvider);
  DateTime _week = weekStart(DateTime.now());
  DateTime _day = dateOnly(DateTime.now());
  bool _weekView = true;
  PlanData? _data;
  Object? _err;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await _api.load(_week);
      if (mounted) {
        setState(() {
          _data = d;
          _err = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _err = e);
    }
  }

  Future<void> _run(Future<Object?> Function() f, {String? done}) async {
    setState(() => _busy = true);
    try {
      await f();
      ref.read(planVersionProvider.notifier).bump(); // 首页「今日计划」也跟着刷新
      await _load();
      if (done != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _shiftWeek(int n) {
    setState(() {
      _week = _week.add(Duration(days: 7 * n));
      _day = n == 0 ? dateOnly(DateTime.now()) : _week;
      if (n == 0) _week = weekStart(DateTime.now());
    });
    _load();
  }

  Future<void> _openChat() async {
    await context.push('/plan/chat');
  }

  Future<void> _openSettings() async {
    await context.push('/plan/settings');
  }

  Future<void> _move(PlanSlot s, DateTime start, {int? minutes}) => _run(
    () => _api.updateSlot(s.id, start: start, minutes: minutes),
    done: '已调整，其余安排已重新平衡',
  );

  Future<void> _subscribe() async {
    try {
      var path = await _api.icsPath();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) {
            final url = AppConfig.apiBase + path;
            return AlertDialog(
              title: const Text('订阅到系统日历'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '把这个地址添加到手机或电脑的日历（iPhone：设置 → 日历 → 账户 → 添加已订阅的日历；'
                    'Google 日历：其他日历 → 通过网址添加）。重新排课后日历会自动更新，每段学习前 10 分钟提醒。',
                  ),
                  const SizedBox(height: 12),
                  SelectableText(url, style: Theme.of(ctx).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Text(
                    '有这个地址的人都能看到你的计划；泄露了可以重置。',
                    style: TextStyle(color: Theme.of(ctx).colorScheme.outline, fontSize: 12),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    path = await _api.icsPath(reset: true);
                    setLocal(() {});
                  },
                  child: const Text('重置地址'),
                ),
                TextButton(
                  onPressed: () =>
                      launchUrl(Uri.parse(url.replaceFirst(RegExp(r'^https?'), 'webcal'))),
                  child: const Text('用日历打开'),
                ),
                FilledButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: url));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('已复制订阅地址')));
                  },
                  child: const Text('复制'),
                ),
              ],
            );
          },
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _showSlot(PlanSlot s, bool canEdit) {
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.courseTitle,
                style: TextStyle(color: courseColor(s.courseId), fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(s.lessonTitle, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                '${s.start.month}月${s.start.day}日 周${weekdayNames[s.start.weekday - 1]} '
                '${hm(s.start)} - ${hm(s.end)} · ${s.minutes} 分钟${s.locked ? ' · 手动调整过' : ''}',
              ),
              const SizedBox(height: 4),
              _StatusChip(status: s.status),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (s.itemId != null)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        context
                            .push('/courses/${s.courseId}/items/${s.itemId}')
                            .then((_) => _load());
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('去学习'),
                    ),
                  if (canEdit) ...[
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final d = await showDatePicker(
                          context: context,
                          initialDate: s.start,
                          firstDate: dateOnly(DateTime.now()),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (d == null || !mounted) return;
                        final t = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.fromDateTime(s.start),
                        );
                        if (t == null) return;
                        await _move(s, DateTime(d.year, d.month, d.day, t.hour, t.minute));
                      },
                      icon: const Icon(Icons.schedule_rounded),
                      label: const Text('改时间'),
                    ),
                    PopupMenuButton<int>(
                      tooltip: '改时长',
                      onSelected: (m) {
                        Navigator.pop(ctx);
                        _move(s, s.start, minutes: m);
                      },
                      itemBuilder: (_) => [
                        for (final m in const [15, 30, 45, 60, 90, 120])
                          CheckedPopupMenuItem(
                            value: m,
                            checked: m == s.minutes,
                            child: Text('$m 分钟'),
                          ),
                      ],
                      child: const Chip(
                        avatar: Icon(Icons.timelapse_rounded, size: 18),
                        label: Text('改时长'),
                      ),
                    ),
                    if (s.status == 'planned' || s.status == 'missed') ...[
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _run(() => _api.updateSlot(s.id, status: 'done'));
                        },
                        child: const Text('标记完成'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _run(() => _api.updateSlot(s.id, status: 'skipped'));
                        },
                        child: const Text('跳过'),
                      ),
                    ] else
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _run(() => _api.updateSlot(s.id, status: 'planned'));
                        },
                        child: const Text('恢复'),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(planVersionProvider, (_, _) => _load()); // AI 排课 / 改设置之后刷新
    final me = ref.watch(sessionProvider).value;
    final canEdit = me?.hasPerm('app:plan:edit') ?? false;
    final theme = Theme.of(context);
    final d = _data;

    Widget body;
    if (d == null) {
      body = _err != null
          ? Center(child: Text(_err is ApiException ? (_err as ApiException).message : '$_err'))
          : const Center(child: CircularProgressIndicator());
    } else if (!d.planned && d.slots.isEmpty) {
      body = _EmptyPlan(data: d, canEdit: canEdit, onChat: _openChat, onSettings: _openSettings);
    } else {
      final weekEnd = _week.add(const Duration(days: 6));
      body = Column(
        children: [
          if (d.behind > 0 && canEdit)
            Card(
              color: theme.colorScheme.tertiaryContainer,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: ListTile(
                leading: const Icon(Icons.running_with_errors_rounded),
                title: Text('最近 7 天有 ${d.behind} 段计划没完成'),
                subtitle: const Text('重新排课会把没学完的内容安排到后面'),
                trailing: TextButton(
                  onPressed: _busy ? null : () => _run(_api.replan, done: '已重新排课'),
                  child: const Text('重新排课'),
                ),
              ),
            ),
          if (d.explanation.isNotEmpty || d.warnings.isNotEmpty) _Explanation(data: d),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: '上一周',
                  onPressed: () => _shiftWeek(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text(
                  '${_week.month}月${_week.day}日 - ${weekEnd.month}月${weekEnd.day}日',
                  style: theme.textTheme.titleSmall,
                ),
                IconButton(
                  tooltip: '下一周',
                  onPressed: () => _shiftWeek(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                TextButton(onPressed: () => _shiftWeek(0), child: const Text('今天')),
                const Spacer(),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: const [
                    ButtonSegment(value: true, label: Text('周')),
                    ButtonSegment(value: false, label: Text('日')),
                  ],
                  selected: {_weekView},
                  onSelectionChanged: (v) => setState(() => _weekView = v.first),
                ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _weekView
                ? WeekGrid(
                    week: _week,
                    slots: d.slots,
                    constraints: d.constraints,
                    canDrag: canEdit,
                    onTap: (s) => _showSlot(s, canEdit),
                    onMove: _move,
                  )
                : _DayList(
                    week: _week,
                    day: _day,
                    slots: d.slots,
                    onDay: (x) => setState(() => _day = x),
                    onTap: (s) => _showSlot(s, canEdit),
                  ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('计划'),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: '排课设置',
              icon: const Icon(Icons.tune_rounded),
              onPressed: _openSettings,
            ),
          IconButton(
            tooltip: '专注 / 番茄钟',
            icon: const Icon(Icons.timer_outlined),
            onPressed: () => context.push('/plan/focus'),
          ),
          IconButton(
            tooltip: '订阅到系统日历',
            icon: const Icon(Icons.event_available_rounded),
            onPressed: _subscribe,
          ),
          if (canEdit && d != null && d.planned)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'replan') {
                  await _run(_api.replan, done: '已重新排课');
                } else if (v == 'clear') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('清空计划？'),
                      content: const Text('会删除今天之后还没完成的安排（包括手动调整过的），已经过去的记录保留。'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('清空'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) await _run(_api.clear);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'replan', child: Text('重新排课')),
                PopupMenuItem(value: 'clear', child: Text('清空计划')),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(onRefresh: _load, child: body),
      floatingActionButton: canEdit && d != null && (d.planned || d.slots.isNotEmpty)
          ? FloatingActionButton.extended(
              onPressed: _openChat,
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(d.chat.active ? '继续 AI 排课' : 'AI 排课'),
            )
          : null,
    );
  }
}

class _EmptyPlan extends StatelessWidget {
  const _EmptyPlan({
    required this.data,
    required this.canEdit,
    required this.onChat,
    required this.onSettings,
  });
  final PlanData data;
  final bool canEdit;
  final VoidCallback onChat;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final courses = data.courses.where((c) => c.lessonsLeft > 0).toList();
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 24),
        Icon(Icons.event_note_rounded, size: 56, color: theme.colorScheme.primary),
        const SizedBox(height: 16),
        Text('还没有学习计划', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          courses.isEmpty
              ? '先去「课程」新建或加入课程，再回来排课。'
              : 'AI 会先问你什么时候有空、有没有考试周或出差、节假日学不学、哪门课优先，'
                    '然后把 ${courses.length} 门课（约 ${(courses.fold<int>(0, (a, c) => a + c.minutesLeft) / 60).toStringAsFixed(1)} 小时）排进你的空闲时间。',
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.colorScheme.outline),
        ),
        const SizedBox(height: 24),
        if (canEdit && courses.isNotEmpty) ...[
          FilledButton.icon(
            onPressed: onChat,
            icon: const Icon(Icons.auto_awesome_rounded),
            label: Text(data.chat.active ? '继续 AI 排课' : 'AI 排课（3 点）'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onSettings,
            icon: const Icon(Icons.tune_rounded),
            label: const Text('自己设置后排课（不扣点）'),
          ),
        ],
      ],
    );
  }
}

class _Explanation extends StatefulWidget {
  const _Explanation({required this.data});
  final PlanData data;

  @override
  State<_Explanation> createState() => _ExplanationState();
}

class _ExplanationState extends State<_Explanation> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = widget.data;
    final warn = d.warnings;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    warn.isEmpty ? Icons.auto_awesome_rounded : Icons.warning_amber_rounded,
                    size: 18,
                    color: warn.isEmpty ? theme.colorScheme.primary : theme.colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      warn.isEmpty ? '计划说明' : '有 ${warn.length} 门课可能赶不上',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                ],
              ),
              if (_open) ...[
                const SizedBox(height: 6),
                if (d.explanation.isNotEmpty) Text(d.explanation),
                for (final w in warn)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('· $w', style: TextStyle(color: theme.colorScheme.error)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (label, color) = switch (status) {
      'done' => ('已完成', const Color(0xFF4CAF7A)),
      'skipped' => ('已跳过', cs.outline),
      'missed' => ('没完成', cs.error),
      _ => ('待学习', cs.primary),
    };
    return Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w600),
    );
  }
}

/// 周视图：7 列时间网格。长按色块拖动，松手后按 15 分钟对齐保存。
@visibleForTesting
class WeekGrid extends StatefulWidget {
  const WeekGrid({
    required this.week,
    required this.slots,
    required this.constraints,
    required this.canDrag,
    required this.onTap,
    required this.onMove,
  });
  final DateTime week;
  final List<PlanSlot> slots;
  final Json constraints;
  final bool canDrag;
  final void Function(PlanSlot) onTap;
  final Future<void> Function(PlanSlot, DateTime) onMove;

  @override
  State<WeekGrid> createState() => WeekGridState();
}

class WeekGridState extends State<WeekGrid> {
  static const _axis = 34.0;
  static const _pph = 52.0; // 每小时多高
  int? _dragId;
  Offset _drag = Offset.zero;
  final _scroll = ScrollController();
  DateTime? _scrolledFor; // 每切换一周，滚到这周第一段安排附近

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  (int, int) _hourRange() {
    var lo = 24, hi = 0;
    for (final k in ['weekday', 'weekend']) {
      for (final w in ((widget.constraints[k] as Json?)?['windows'] as List?) ?? const []) {
        lo = math.min(lo, int.parse((w as List)[0].toString().substring(0, 2)));
        final e = w[1].toString();
        hi = math.max(hi, int.parse(e.substring(0, 2)) + (e.endsWith(':00') ? 0 : 1));
      }
    }
    for (final s in widget.slots) {
      lo = math.min(lo, s.start.hour);
      hi = math.max(hi, s.end.hour + (s.end.minute > 0 ? 1 : 0));
    }
    if (lo >= hi) return (8, 22);
    return (math.max(0, lo - 1), math.min(24, hi + 1));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (h0, h1) = _hourRange();
    final today = dateOnly(DateTime.now());
    return LayoutBuilder(
      builder: (context, box) {
        final cw = (box.maxWidth - _axis) / 7;
        final header = Row(
          children: [
            const SizedBox(width: _axis),
            for (var i = 0; i < 7; i++)
              SizedBox(
                width: cw,
                child: Builder(
                  builder: (_) {
                    final day = widget.week.add(Duration(days: i));
                    final isToday = day == today;
                    return Column(
                      children: [
                        Text(
                          '周${weekdayNames[i]}',
                          style: theme.textTheme.labelSmall?.copyWith(color: cs.outline),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: isToday
                              ? BoxDecoration(
                                  color: cs.primary,
                                  borderRadius: BorderRadius.circular(10),
                                )
                              : null,
                          child: Text(
                            '${day.day}',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: isToday ? cs.onPrimary : null,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        );
        final height = (h1 - h0) * _pph;
        final blocks = <Widget>[];
        for (final s in widget.slots) {
          final col = dateOnly(s.start).difference(widget.week).inDays;
          if (col < 0 || col > 6) continue;
          final top = ((s.start.hour - h0) * 60 + s.start.minute) / 60 * _pph;
          final h = math.max(16.0, s.minutes / 60 * _pph - 2);
          final dragging = _dragId == s.id;
          final movable = widget.canDrag && (s.status == 'planned' || s.status == 'missed');
          final color = courseColor(s.courseId);
          final faded = s.status == 'done' || s.status == 'skipped';
          blocks.add(
            Positioned(
              left: _axis + col * cw + 1,
              top: top + 1,
              width: cw - 2,
              height: h,
              child: Transform.translate(
                offset: dragging ? _drag : Offset.zero,
                child: GestureDetector(
                  onTap: () => widget.onTap(s),
                  onLongPressStart: movable ? (_) => setState(() => _dragId = s.id) : null,
                  onLongPressMoveUpdate: movable
                      ? (d) => setState(() => _drag = d.offsetFromOrigin)
                      : null,
                  onLongPressEnd: movable
                      ? (_) {
                          final days = (_drag.dx / cw).round();
                          final mins = ((_drag.dy / _pph * 60) / 15).round() * 15;
                          setState(() {
                            _dragId = null;
                            _drag = Offset.zero;
                          });
                          if (days != 0 || mins != 0) {
                            widget.onMove(s, s.start.add(Duration(days: days, minutes: mins)));
                          }
                        }
                      : null,
                  child: Material(
                    elevation: dragging ? 6 : 0,
                    borderRadius: BorderRadius.circular(6),
                    color: faded ? color.withValues(alpha: 0.25) : color.withValues(alpha: 0.9),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                      decoration: s.status == 'missed'
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: cs.error, width: 2),
                            )
                          : null,
                      child: Text(
                        s.lessonTitle,
                        maxLines: math.max(1, (h / 13).floor()),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.2,
                          color: faded ? cs.onSurface : Colors.white,
                          decoration: s.status == 'skipped' ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        if (_scrolledFor != widget.week) {
          _scrolledFor = widget.week;
          final inWeek = widget.slots.where((s) {
            final c = dateOnly(s.start).difference(widget.week).inDays;
            return c >= 0 && c <= 6;
          });
          if (inWeek.isNotEmpty) {
            final first = inWeek.map((s) => s.start.hour * 60 + s.start.minute).reduce(math.min);
            final y = math.max(0.0, (first - h0 * 60 - 30) / 60 * _pph);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_scroll.hasClients) _scroll.jumpTo(math.min(y, _scroll.position.maxScrollExtent));
            });
          }
        }
        // 「现在」的红线
        final now = DateTime.now();
        final nowCol = today.difference(widget.week).inDays;
        final nowTop = ((now.hour - h0) * 60 + now.minute) / 60 * _pph;
        return Column(
          children: [
            header,
            const Divider(height: 8),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                physics: _dragId != null ? const NeverScrollableScrollPhysics() : null,
                child: SizedBox(
                  height: height + 8,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var h = h0; h <= h1; h++) ...[
                        Positioned(
                          left: _axis,
                          right: 0,
                          top: (h - h0) * _pph,
                          child: Divider(
                            height: 1,
                            color: cs.outlineVariant.withValues(alpha: 0.5),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          width: _axis - 4,
                          top: (h - h0) * _pph - 7,
                          child: Text(
                            '$h:00',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 10, color: cs.outline),
                          ),
                        ),
                      ],
                      if (nowCol >= 0 && nowCol <= 6 && nowTop >= 0 && nowTop <= height)
                        Positioned(
                          left: _axis + nowCol * cw,
                          width: cw,
                          top: nowTop,
                          child: Container(height: 2, color: cs.error),
                        ),
                      ...blocks,
                    ],
                  ),
                ),
              ),
            ),
            if (widget.canDrag)
              Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  '点色块查看，长按拖动调整时间',
                  style: theme.textTheme.labelSmall?.copyWith(color: cs.outline),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 日视图：选一天，列出当天的安排
class _DayList extends StatelessWidget {
  const _DayList({
    required this.week,
    required this.day,
    required this.slots,
    required this.onDay,
    required this.onTap,
  });
  final DateTime week;
  final DateTime day;
  final List<PlanSlot> slots;
  final void Function(DateTime) onDay;
  final void Function(PlanSlot) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sel = (day.isBefore(week) || day.isAfter(week.add(const Duration(days: 6)))) ? week : day;
    final list = slots.where((s) => dateOnly(s.start) == sel).toList();
    final total = list.where((s) => s.status != 'skipped').fold<int>(0, (a, s) => a + s.minutes);
    return Column(
      children: [
        SizedBox(
          height: 64,
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final d = week.add(Duration(days: i));
                      final n = slots.where((s) => dateOnly(s.start) == d).length;
                      final on = d == sel;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onDay(d),
                        child: Container(
                          margin: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: on ? cs.primaryContainer : null,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('周${weekdayNames[i]}', style: theme.textTheme.labelSmall),
                              Text('${d.day}', style: theme.textTheme.titleSmall),
                              Text(
                                n == 0 ? ' ' : '$n 段',
                                style: TextStyle(fontSize: 10, color: cs.outline),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Text('这天没有安排', style: TextStyle(color: cs.outline)),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text(
                        '共 ${list.length} 段，约 $total 分钟',
                        style: TextStyle(color: cs.outline),
                      ),
                    ),
                    for (final s in list)
                      Card(
                        child: ListTile(
                          onTap: () => onTap(s),
                          leading: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(hm(s.start), style: theme.textTheme.titleSmall),
                              Text(hm(s.end), style: TextStyle(fontSize: 11, color: cs.outline)),
                            ],
                          ),
                          title: Text(
                            s.lessonTitle,
                            style: TextStyle(
                              decoration: s.status == 'skipped' ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          subtitle: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: courseColor(s.courseId),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${s.courseTitle} · ${s.minutes} 分钟',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          trailing: _StatusChip(status: s.status),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
