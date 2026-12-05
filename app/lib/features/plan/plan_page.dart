import 'dart:math' as math;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_fab.dart';
import '../../core/api_client.dart';
import '../../core/config.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../auth/session.dart';
import '../courses/courses_page.dart';
import '../engagement/focus_controller.dart';
import 'plan_api.dart';

/// 计划页：周视图（轻柔手账风时间网格，长按拖动调整、点日期进日程）/ 日视图（立体时间轴卡片，一键学习与打卡），
/// 支持课程图例筛选、AI 排课、排课设置、番茄专注、订阅到系统日历。
class PlanPage extends ConsumerStatefulWidget {
  const PlanPage({super.key});

  @override
  ConsumerState<PlanPage> createState() => _PlanPageState();
}

/// 莫兰迪学院风柔和 8 色课表色板：清晰区分课程的同时整体清雅耐看，告别刺眼浓蓝
const _palette = [
  Color(0xFF527BE6), // 柔雾靛蓝
  Color(0xFF1E9E89), // 鼠尾草青绿
  Color(0xFFE57A44), // 暖杏陶橙
  Color(0xFF8466E4), // 紫藤薰衣草
  Color(0xFFD95C8E), // 浅莓玫瑰
  Color(0xFF4E9F57), // 浅苔草绿
  Color(0xFFD99126), // 蜂蜜琥珀
  Color(0xFF6B7294), // 烟灰青紫
];

const _courseIcons = [
  Icons.menu_book_rounded,
  Icons.functions_rounded,
  Icons.science_outlined,
  Icons.code_rounded,
  Icons.translate_rounded,
  Icons.lightbulb_outline_rounded,
  Icons.architecture_rounded,
  Icons.psychology_outlined,
];

Color courseColor(int courseId) => _palette[courseId % _palette.length];
IconData courseIcon(int courseId) => _courseIcons[courseId % _courseIcons.length];

class _PlanPageState extends ConsumerState<PlanPage> {
  late final PlanApi _api = ref.read(planApiProvider);
  DateTime _week = weekStart(DateTime.now());
  DateTime _day = dateOnly(DateTime.now());
  bool _weekView = true;
  int? _filterCourseId; // 点击课程图例可筛选高亮单门课程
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
    hapticSelect();
    setState(() {
      _week = n == 0 ? weekStart(DateTime.now()) : _week.add(Duration(days: 7 * n));
      _day = n == 0 ? dateOnly(DateTime.now()) : _week;
    });
    _load();
  }

  Future<void> _openChat() async {
    hapticTap();
    await context.push('/plan/chat');
  }

  Future<void> _openSettings() async {
    hapticSelect();
    await context.push('/plan/settings');
  }

  Future<void> _openFocusForSlot(PlanSlot s) async {
    hapticTap();
    final q = <String, String>{
      'minutes': '${s.minutes.clamp(5, 90)}',
      'course': '${s.courseId}',
      if (s.itemId != null) 'item': '${s.itemId}',
      'slot': '${s.id}',
      'title': '${s.courseTitle} · ${s.lessonTitle}',
    };
    await context.push(Uri(path: '/plan/focus', queryParameters: q).toString());
    await _load();
  }

  Future<void> _move(PlanSlot s, DateTime start, {int? minutes}) => _run(
        () => _api.updateSlot(s.id, start: start, minutes: minutes),
        done: '已调整时间，其余安排已自动重新平衡',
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
            final cs = Theme.of(ctx).colorScheme;
            return AlertDialog(
              title: const Text('订阅到系统日历'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '将此地址添加到手机或电脑日历（iPhone：设置 → 日历 → 账户 → 添加已订阅的日历；'
                    'Google 日历：通过网址添加）。重新排课后日历自动同步，每段学习前 10 分钟提醒。',
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.softSurfaceOf(ctx),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.borderOf(ctx)),
                    ),
                    child: SelectableText(url, style: Theme.of(ctx).textTheme.bodySmall),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '持有此链接的人可查看课表；如不慎泄露可随时重置地址。',
                    style: TextStyle(color: cs.outline, fontSize: 12),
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
                  onPressed: () => launchUrl(Uri.parse(url.replaceFirst(RegExp(r'^https?'), 'webcal'))),
                  child: const Text('用日历打开'),
                ),
                FilledButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: url));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已复制日历订阅地址')),
                    );
                  },
                  child: const Text('复制链接'),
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
    hapticSelect();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = courseColor(s.courseId);
    final actionable = s.status == 'planned' || s.status == 'missed';

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 顶部课程标识 + 状态胶囊
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.courseTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                  ),
                  if (s.locked) ...[
                    StatusPill('已锁定', color: cs.outline, icon: Icons.lock_outline_rounded),
                    const SizedBox(width: 6),
                  ],
                  _StatusPill(status: s.status),
                ],
              ),
              const SizedBox(height: 8),
              Text(s.lessonTitle, style: theme.textTheme.titleLarge),
              const SizedBox(height: 12),
              // 时间与时长信息条
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: AppColors.softSurfaceOf(ctx),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_rounded, size: 16, color: color),
                    const SizedBox(width: 8),
                    Text(
                      '${s.start.month}月${s.start.day}日 周${weekdayNames[s.start.weekday - 1]}',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                    const SizedBox(width: 10),
                    Icon(Icons.schedule_rounded, size: 16, color: cs.outline),
                    const SizedBox(width: 5),
                    Text(
                      '${hm(s.start)} – ${hm(s.end)}',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                    const Spacer(),
                    StatusPill('${s.minutes} 分钟', color: color),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 主行动按钮：直接去学习 / 番茄专注
              Row(
                children: [
                  if (s.itemId != null)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          context.push('/courses/${s.courseId}/items/${s.itemId}').then((_) => _load());
                        },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('去学习'),
                      ),
                    ),
                  if (s.itemId != null && actionable) const SizedBox(width: 10),
                  if (actionable)
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openFocusForSlot(s);
                        },
                        icon: const Icon(Icons.timer_outlined, size: 19),
                        label: const Text('番茄专注'),
                      ),
                    ),
                ],
              ),
              if (canEdit) ...[
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 10),
                Text('快速调整时长', style: theme.textTheme.labelMedium?.copyWith(color: cs.outline)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final m in const [15, 30, 45, 60, 90, 120])
                      ChoiceChip(
                        label: Text('$m 分钟'),
                        selected: m == s.minutes,
                        showCheckmark: false,
                        onSelected: (sel) {
                          if (!sel || m == s.minutes) return;
                          Navigator.pop(ctx);
                          _move(s, s.start, minutes: m);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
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
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: const Text('改时间'),
                    ),
                    if (actionable) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.success,
                          side: BorderSide(color: AppColors.success.withValues(alpha: 0.4)),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _run(() => _api.updateSlot(s.id, status: 'done'), done: '已标记为完成');
                        },
                        icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                        label: const Text('标记完成'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _run(() => _api.updateSlot(s.id, status: 'skipped'), done: '已跳过这段安排');
                        },
                        icon: const Icon(Icons.fast_forward_rounded, size: 18),
                        label: const Text('跳过'),
                      ),
                    ] else
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _run(() => _api.updateSlot(s.id, status: 'planned'), done: '已恢复为待学习');
                        },
                        icon: const Icon(Icons.restore_rounded, size: 18),
                        label: const Text('恢复待学'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClear() async {
    final ok = await confirmAction(
      context,
      title: '清空后续计划？',
      message: '将删除今天之后尚未完成的安排（含手动调整过的时间段），已经完成和过去的记录会保留。',
      confirmLabel: '确认清空',
      destructive: true,
    );
    if (ok) await _run(_api.clear, done: '已清空后续安排');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(planVersionProvider, (_, _) => _load()); // AI 排课 / 改设置之后刷新
    final me = ref.watch(sessionProvider).value;
    final canEdit = me?.hasPerm('app:plan:edit') ?? false;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final d = _data;

    Widget body;
    if (d == null) {
      body = _err != null
          ? ErrorStateView(
              message: _err is ApiException ? (_err as ApiException).message : '$_err',
              onRetry: _load,
            )
          : const Center(child: CircularProgressIndicator());
    } else if (!d.planned && d.slots.isEmpty) {
      body = _EmptyPlan(data: d, canEdit: canEdit, onChat: _openChat, onSettings: _openSettings);
    } else {
      final weekEnd = _week.add(const Duration(days: 6));
      final isThisWeek = _week == weekStart(DateTime.now());
      final allActiveSlots = d.slots.where((s) => s.status != 'skipped').toList();
      final totalMins = allActiveSlots.fold<int>(0, (a, s) => a + s.minutes);
      final doneCount = allActiveSlots.where((s) => s.status == 'done').length;

      // 提取本周出现的课程用于图例与快捷筛选
      final courseMap = <int, String>{};
      for (final s in d.slots) {
        courseMap.putIfAbsent(s.courseId, () => s.courseTitle);
      }
      if (_filterCourseId != null && !courseMap.containsKey(_filterCourseId)) {
        _filterCourseId = null;
      }
      final visibleSlots = _filterCourseId == null
          ? d.slots
          : d.slots.where((s) => s.courseId == _filterCourseId).toList();

      final isDark = theme.brightness == Brightness.dark;
      final weekProgress = allActiveSlots.isEmpty ? 0.0 : (doneCount / allActiveSlots.length).clamp(0.0, 1.0);
      final compactRange = wide
          ? '${_week.month}月${_week.day}日 – ${weekEnd.month}月${weekEnd.day}日'
          : '${_week.month}/${_week.day} – ${weekEnd.month}/${weekEnd.day}';

      body = PageContent(
        maxWidth: 1180,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
        child: Column(
          children: [
            // 顶部控制栏卡片：窄屏单行不堆积 + 柔和周节奏进度条 + 课程图例筛选
            SoftCard(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              radius: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // 紧凑周步进器
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.softSurfaceOf(context),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: '上一周',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                                    onPressed: () => _shiftWeek(-1),
                                    icon: const Icon(Icons.chevron_left_rounded, size: 19),
                                  ),
                                  Flexible(
                                    child: Text(
                                      compactRange,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontSize: wide ? 13.5 : 12.5,
                                        color: isDark ? Colors.white : AppColors.navy,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '下一周',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                                    onPressed: () => _shiftWeek(1),
                                    icon: const Icon(Icons.chevron_right_rounded, size: 19),
                                  ),
                                ],
                              ),
                            ),
                            if (!isThisWeek) ...[
                              const SizedBox(width: 6),
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => _shiftWeek(0),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: AppColors.coral.withValues(alpha: isDark ? 0.22 : 0.11),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    '本周',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.coral,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // 精致单行视图切换胶囊（手机窄屏绝不堆积/换行）
                      _ViewSwitchPill(
                        weekView: _weekView,
                        onChanged: (v) {
                          hapticSelect();
                          setState(() => _weekView = v);
                        },
                      ),
                    ],
                  ),
                  // 本周节奏摘要与轻盈进度条
                  if (allActiveSlots.isNotEmpty) ...[
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Icon(
                          doneCount == allActiveSlots.length
                              ? Icons.emoji_events_rounded
                              : Icons.auto_graph_rounded,
                          size: 14,
                          color: doneCount == allActiveSlots.length ? AppColors.success : AppColors.indigo,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '本周 ${allActiveSlots.length} 段 · ${(totalMins / 60).toStringAsFixed(1)}h',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: weekProgress,
                              minHeight: 5,
                              color: doneCount == allActiveSlots.length ? AppColors.success : AppColors.indigo,
                              backgroundColor: AppColors.indigo.withValues(alpha: isDark ? 0.16 : 0.10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill(
                          '$doneCount/${allActiveSlots.length}',
                          color: doneCount == allActiveSlots.length ? AppColors.success : AppColors.indigo,
                        ),
                      ],
                    ),
                  ],
                  if (courseMap.length > 1) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _CourseLegendChip(
                            label: '全部课程',
                            color: AppColors.indigo,
                            selected: _filterCourseId == null,
                            onTap: () => setState(() => _filterCourseId = null),
                          ),
                          for (final e in courseMap.entries)
                            _CourseLegendChip(
                              label: e.value,
                              color: courseColor(e.key),
                              icon: courseIcon(e.key),
                              selected: _filterCourseId == e.key,
                              onTap: () => setState(
                                () => _filterCourseId = _filterCourseId == e.key ? null : e.key,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (d.behind > 0 && canEdit) ...[
              const SizedBox(height: 8),
              SoftCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                radius: 16,
                shadow: false,
                color: AppColors.warning.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.16 : 0.10,
                ),
                borderColor: AppColors.warning.withValues(alpha: 0.30),
                child: Row(
                  children: [
                    const IconBadge(
                      icon: Icons.running_with_errors_rounded,
                      color: AppColors.warning,
                      boxSize: 34,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '近 7 天有 ${d.behind} 段计划尚未完成',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          Text(
                            '一键重新平衡，将未完成课时顺延安排',
                            style: TextStyle(fontSize: 12, color: cs.outline),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: _busy ? null : () => _run(_api.replan, done: '已重新排课'),
                      child: const Text('重新排课', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ],
            if (d.explanation.isNotEmpty || d.warnings.isNotEmpty) ...[
              const SizedBox(height: 8),
              _Explanation(data: d),
            ],
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: LinearProgressIndicator(minHeight: 3),
              ),
            const SizedBox(height: 8),
            // 课表主体区
            Expanded(
              child: _weekView
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SoftCard(
                        padding: const EdgeInsets.fromLTRB(4, 10, 6, 4),
                        radius: 20,
                        child: WeekGrid(
                          week: _week,
                          slots: visibleSlots,
                          constraints: d.constraints,
                          canDrag: canEdit,
                          onTap: (s) => _showSlot(s, canEdit),
                          onMove: _move,
                          onSelectDay: (picked) {
                            hapticSelect();
                            setState(() {
                              _day = picked;
                              _weekView = false;
                            });
                          },
                        ),
                      ),
                    )
                  : _DayList(
                      week: _week,
                      day: _day,
                      slots: visibleSlots,
                      canEdit: canEdit,
                      onDay: (x) {
                        hapticSelect();
                        setState(() => _day = x);
                      },
                      onTap: (s) => _showSlot(s, canEdit),
                      onStudy: (s) => context.push('/courses/${s.courseId}/items/${s.itemId}').then((_) => _load()),
                      onFocus: _openFocusForSlot,
                      onMarkDone: (s) => _run(() => _api.updateSlot(s.id, status: 'done'), done: '已完成「${s.lessonTitle}」'),
                    ),
            ),
          ],
        ),
      );
    }

    final focus = ref.watch(focusProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('学习计划'),
        actions: [
          if (wide) ...[
            TextButton.icon(
              icon: Icon(
                focus.isRunning ? Icons.local_fire_department_rounded : Icons.timer_outlined,
                size: 18,
                color: focus.isStarted ? AppColors.coral : null,
              ),
              label: Text(
                focus.isStarted ? focus.formattedRemaining : '专注',
                style: TextStyle(color: focus.isStarted ? AppColors.coral : null),
              ),
              onPressed: () => context.push('/plan/focus'),
            ),
            if (canEdit)
              TextButton.icon(
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('排课设置'),
                onPressed: _openSettings,
              ),
            TextButton.icon(
              icon: const Icon(Icons.event_available_rounded, size: 18),
              label: const Text('订阅日历'),
              onPressed: _subscribe,
            ),
            if (canEdit && d != null && d.planned)
              PopupMenuButton<String>(
                tooltip: '更多操作',
                onSelected: (v) async {
                  if (v == 'replan') {
                    await _run(_api.replan, done: '已重新排课');
                  } else if (v == 'clear') {
                    await _confirmClear();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'replan', child: Text('重新排课')),
                  PopupMenuItem(
                    value: 'clear',
                    child: Text('清空后续计划', style: TextStyle(color: cs.error)),
                  ),
                ],
              ),
          ] else ...[
            // 手机端右上角精简为「专注入口 + 更多分组菜单」，清爽不拥挤
            if (focus.isStarted)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: ActionChip(
                  avatar: Icon(
                    focus.isRunning ? Icons.local_fire_department_rounded : Icons.pause_rounded,
                    size: 15,
                    color: AppColors.coral,
                  ),
                  label: Text(
                    focus.formattedRemaining,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.coral,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  backgroundColor: AppColors.coral.withValues(alpha: 0.10),
                  side: BorderSide(color: AppColors.coral.withValues(alpha: 0.30)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => context.push('/plan/focus'),
                ),
              )
            else
              IconButton(
                tooltip: '番茄专注',
                icon: const Icon(Icons.timer_outlined),
                onPressed: () => context.push('/plan/focus'),
              ),
            PopupMenuButton<String>(
              tooltip: '排课与日历选项',
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (v) async {
                switch (v) {
                  case 'settings':
                    await _openSettings();
                  case 'subscribe':
                    await _subscribe();
                  case 'replan':
                    await _run(_api.replan, done: '已重新排课');
                  case 'clear':
                    await _confirmClear();
                }
              },
              itemBuilder: (_) => [
                if (canEdit)
                  const PopupMenuItem(
                    value: 'settings',
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, size: 18),
                        SizedBox(width: 10),
                        Text('排课设置'),
                      ],
                    ),
                  ),
                const PopupMenuItem(
                  value: 'subscribe',
                  child: Row(
                    children: [
                      Icon(Icons.event_available_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('订阅到系统日历'),
                    ],
                  ),
                ),
                if (canEdit && d != null && d.planned) ...[
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'replan',
                    child: Row(
                      children: [
                        Icon(Icons.auto_fix_high_rounded, size: 18),
                        SizedBox(width: 10),
                        Text('一键重新排课'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'clear',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 18, color: cs.error),
                        const SizedBox(width: 10),
                        Text('清空后续计划', style: TextStyle(color: cs.error)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(onRefresh: _load, child: body),
      floatingActionButton: canEdit && d != null && (d.planned || d.slots.isNotEmpty)
          ? AppFab(
              onPressed: _openChat,
              icon: const Icon(Icons.auto_awesome_rounded),
              label: d.chat.active ? '继续 AI 排课' : 'AI 排课',
            )
          : null,
    );
  }
}

/// 精致紧凑的周/日视图切换胶囊（单行防挤压，窄屏绝不堆积）
class _ViewSwitchPill extends StatelessWidget {
  const _ViewSwitchPill({required this.weekView, required this.onChanged});

  final bool weekView;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final bg = AppColors.softSurfaceOf(context);
    final activeBg = isDark ? AppColors.nightSurface : Colors.white;
    const activeColor = AppColors.indigo;

    Widget tab(bool isWeek, IconData icon, String text) {
      final selected = weekView == isWeek;
      return GestureDetector(
        onTap: () {
          if (!selected) onChanged(isWeek);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: activeColor.withValues(alpha: isDark ? 0.20 : 0.10),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: selected ? activeColor : cs.outline),
              const SizedBox(width: 4),
              Text(
                text,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? activeColor : cs.outline,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      height: 34,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tab(true, Icons.grid_view_rounded, '周表'),
          tab(false, Icons.view_day_outlined, '日程'),
        ],
      ),
    );
  }
}

class _CourseLegendChip extends StatelessWidget {
  const _CourseLegendChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: selected ? color.withValues(alpha: isDark ? 0.25 : 0.12) : AppColors.softSurfaceOf(context),
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            hapticSelect();
            onTap();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? color.withValues(alpha: 0.45) : AppColors.borderOf(context),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Icon(icon, size: 12.5, color: color)
                else
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                const SizedBox(width: 5),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 118),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? color : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
    final courses = data.courses.where((c) => c.lessonsLeft > 0).toList();
    final hours = (courses.fold<int>(0, (a, c) => a + c.minutesLeft) / 60).toStringAsFixed(1);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        EmptyStateView(
          icon: Icons.event_note_rounded,
          color: AppColors.blue,
          title: '定制你的智能学习课表',
          message: courses.isEmpty
              ? '先去「课程」新建或加入课程，再回来让 AI 为你安排节奏合理的学习计划。'
              : 'AI 会先了解你的空闲时段、特殊时期、节假日偏好与课程优先级，把 ${courses.length} 门待学课程（约 $hours 小时）精准排进日程表。',
          action: canEdit && courses.isNotEmpty
              ? SizedBox(
                  width: 240,
                  child: FilledButton.icon(
                    onPressed: onChat,
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: Text(data.chat.active ? '继续 AI 排课对话' : '开始 AI 排课（3 点）'),
                  ),
                )
              : null,
          secondaryAction: canEdit && courses.isNotEmpty
              ? SizedBox(
                  width: 240,
                  child: OutlinedButton.icon(
                    onPressed: onSettings,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('手动设置并排课（免费）'),
                  ),
                )
              : null,
        ),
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
    final cs = theme.colorScheme;
    final d = widget.data;
    final warn = d.warnings;
    final hasWarn = warn.isNotEmpty;
    final accent = hasWarn ? cs.error : AppColors.aiColorOf(context);
    final isDark = theme.brightness == Brightness.dark;

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      radius: 16,
      shadow: false,
      color: hasWarn ? cs.error.withValues(alpha: isDark ? 0.14 : 0.06) : null,
      gradient: hasWarn ? null : AppColors.aiTintGradient(isDark),
      borderColor: accent.withValues(alpha: 0.28),
      onTap: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: hasWarn ? Icons.warning_amber_rounded : Icons.auto_awesome_rounded,
                color: accent,
                boxSize: 28,
                size: 16,
                radius: 8,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  hasWarn ? '有 ${warn.length} 门课可能赶不上截止日期，点击查看建议' : 'AI 排课说明与节奏建议',
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5),
                ),
              ),
              Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: cs.outline),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.only(top: 10, left: 38, right: 6, bottom: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (d.explanation.isNotEmpty)
                          Text(d.explanation, style: theme.textTheme.bodySmall?.copyWith(height: 1.55)),
                        if (d.rescued.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '· 已自动通盘优化先后顺序，让 ${d.rescued.map((t) => '「$t」').join('、')} 能够按时学完',
                              style: TextStyle(color: cs.primary, fontSize: 12.5, height: 1.45),
                            ),
                          ),
                        for (final w in warn)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('· $w', style: TextStyle(color: cs.error, fontSize: 12.5, height: 1.45)),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (label, color, icon) = switch (status) {
      'done' => ('已完成', AppColors.success, Icons.check_circle_rounded),
      'skipped' => ('已跳过', cs.outline, Icons.fast_forward_rounded),
      'missed' => ('未完成', cs.error, Icons.error_outline_rounded),
      _ => ('待学习', AppColors.indigo, Icons.schedule_rounded),
    };
    return StatusPill(label, color: color, icon: icon);
  }
}

/// 周视图：轻柔手账风 7 列时间网格。
/// 保留 34px 时间轴与 52px/小时拖动精度基准，增强时段氛围底色、彩色课程圆点日头、水彩渐层色块与点日进日程。
@visibleForTesting
class WeekGrid extends StatefulWidget {
  const WeekGrid({
    super.key,
    required this.week,
    required this.slots,
    required this.constraints,
    required this.canDrag,
    required this.onTap,
    required this.onMove,
    this.onSelectDay,
  });
  final DateTime week;
  final List<PlanSlot> slots;
  final Json constraints;
  final bool canDrag;
  final void Function(PlanSlot) onTap;
  final Future<void> Function(PlanSlot, DateTime) onMove;
  final void Function(DateTime)? onSelectDay;

  @override
  State<WeekGrid> createState() => WeekGridState();
}

class WeekGridState extends State<WeekGrid> {
  static const _axis = 34.0;
  static const _pph = 52.0; // 每小时像素高度（与单测对齐）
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

  /// 时段柔和氛围底色（晨间暖白 / 午后清透 / 晚间淡紫），让课表更有手账层次感
  List<Widget> _atmosphereBands(int h0, int h1, bool isDark) {
    final bands = <(int, int, Color)>[
      (6, 12, isDark ? const Color(0xFF221F1A) : const Color(0xFFFFFAF2)), // 晨光暖 ivory
      (12, 18, isDark ? const Color(0xFF142129) : const Color(0xFFF5FBF9)), // 午后薄荷雾
      (18, 24, isDark ? const Color(0xFF1A1B2E) : const Color(0xFFF7F5FD)), // 晚间柔薰衣草
    ];
    final out = <Widget>[];
    for (final (s, e, color) in bands) {
      final a = math.max(h0, s);
      final b = math.min(h1, e);
      if (a >= b) continue;
      out.add(
        Positioned(
          left: _axis,
          right: 0,
          top: (a - h0) * _pph,
          height: (b - a) * _pph,
          child: IgnorePointer(
            child: Container(color: color.withValues(alpha: isDark ? 0.36 : 0.72)),
          ),
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final borderCol = AppColors.borderOf(context);
    final (h0, h1) = _hourRange();
    final today = dateOnly(DateTime.now());

    return LayoutBuilder(
      builder: (context, box) {
        final cw = (box.maxWidth - _axis) / 7;
        final header = Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(
            children: [
              SizedBox(
                width: _axis,
                child: Center(
                  child: Icon(Icons.wb_twilight_rounded, size: 14, color: cs.outline.withValues(alpha: 0.65)),
                ),
              ),
              for (var i = 0; i < 7; i++)
                SizedBox(
                  width: cw,
                  child: Builder(
                    builder: (_) {
                      final day = widget.week.add(Duration(days: i));
                      final isToday = day == today;
                      final daySlots = widget.slots
                          .where((s) => s.status != 'skipped' && dateOnly(s.start) == day)
                          .toList();
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: widget.onSelectDay == null ? null : () => widget.onSelectDay!(day),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                isToday ? '今天' : '周${weekdayNames[i]}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10.5,
                                  color: isToday ? AppColors.coral : cs.outline,
                                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                width: 27,
                                height: 27,
                                alignment: Alignment.center,
                                decoration: isToday
                                    ? BoxDecoration(
                                        color: AppColors.coral.withValues(alpha: isDark ? 0.28 : 0.14),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.coral.withValues(alpha: 0.55),
                                          width: 1.2,
                                        ),
                                      )
                                    : null,
                                child: Text(
                                  '${day.day}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: isToday ? FontWeight.w700 : FontWeight.w600,
                                    color: isToday ? AppColors.coral : cs.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              // 多彩课程圆点阵列：一眼看出每天排了几门课、哪些颜色
                              SizedBox(
                                height: 6,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final s in daySlots.take(4))
                                      Container(
                                        width: 5,
                                        height: 5,
                                        margin: const EdgeInsets.symmetric(horizontal: 1),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: s.status == 'done'
                                              ? AppColors.success
                                              : courseColor(s.courseId),
                                        ),
                                      ),
                                  ],
                                ),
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
        );

        final height = (h1 - h0) * _pph;
        final blocks = <Widget>[];
        PlanSlot? draggingSlot;
        DateTime? dragPreviewTarget;

        for (final s in widget.slots) {
          final col = dateOnly(s.start).difference(widget.week).inDays;
          if (col < 0 || col > 6) continue;
          final top = ((s.start.hour - h0) * 60 + s.start.minute) / 60 * _pph;
          final h = math.max(22.0, s.minutes / 60 * _pph - 3);
          final dragging = _dragId == s.id;
          final movable = widget.canDrag && (s.status == 'planned' || s.status == 'missed');
          final color = courseColor(s.courseId);
          final icon = courseIcon(s.courseId);
          final done = s.status == 'done';
          final skipped = s.status == 'skipped';
          final missed = s.status == 'missed';
          final faded = done || skipped;

          if (dragging) {
            draggingSlot = s;
            final days = (_drag.dx / cw).round();
            final mins = ((_drag.dy / _pph * 60) / 15).round() * 15;
            dragPreviewTarget = s.start.add(Duration(days: days, minutes: mins));
          }

          final tintTop = color.withValues(alpha: faded ? (isDark ? 0.14 : 0.08) : (isDark ? 0.28 : 0.15));
          final tintBottom = color.withValues(alpha: faded ? (isDark ? 0.09 : 0.04) : (isDark ? 0.18 : 0.07));
          final textCol = faded
              ? cs.onSurface.withValues(alpha: 0.52)
              : (isDark ? Colors.white : Color.lerp(color, const Color(0xFF151C2C), 0.42)!);
          final showTime = h >= 36 && cw >= 52;
          final showCourse = h >= 52 && cw >= 74;

          blocks.add(
            Positioned(
              left: _axis + col * cw + 2,
              top: top + 1.5,
              width: cw - 4,
              height: h,
              child: Transform.translate(
                offset: dragging ? _drag : Offset.zero,
                child: Tooltip(
                  message: '${s.courseTitle} · ${s.lessonTitle}\n${hm(s.start)}–${hm(s.end)} (${s.minutes}分钟)',
                  waitDuration: const Duration(milliseconds: 350),
                  child: GestureDetector(
                    onTap: () => widget.onTap(s),
                    onLongPressStart: movable
                        ? (_) {
                            hapticTap();
                            setState(() => _dragId = s.id);
                          }
                        : null,
                    onLongPressMoveUpdate: movable ? (d) => setState(() => _drag = d.offsetFromOrigin) : null,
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
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      decoration: BoxDecoration(
                        gradient: dragging
                            ? null
                            : LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [tintTop, tintBottom],
                              ),
                        color: dragging ? color.withValues(alpha: 0.92) : null,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: missed
                              ? AppColors.coral
                              : (dragging ? color : color.withValues(alpha: faded ? 0.22 : 0.36)),
                          width: missed ? 1.5 : 1,
                        ),
                        boxShadow: dragging
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.35),
                                  blurRadius: 12,
                                  offset: const Offset(0, 5),
                                ),
                              ]
                            : [
                                BoxShadow(
                                  color: color.withValues(alpha: isDark ? 0.10 : 0.06),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1.5),
                                ),
                              ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 左侧柔和课程丝带条
                          Container(
                            width: 3.5,
                            decoration: BoxDecoration(
                              color: missed
                                  ? AppColors.coral
                                  : (done ? AppColors.success : (faded ? color.withValues(alpha: 0.4) : color)),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2.5),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (cw >= 58 && !done && !s.locked) ...[
                                        Padding(
                                          padding: const EdgeInsets.only(top: 1, right: 2.5),
                                          child: Icon(
                                            icon,
                                            size: 10.5,
                                            color: dragging ? Colors.white : color,
                                          ),
                                        ),
                                      ],
                                      Expanded(
                                        child: Text(
                                          s.lessonTitle,
                                          maxLines: showTime ? math.max(1, ((h - 15) / 13).floor()) : 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: cw >= 86 ? 11 : 10,
                                            fontWeight: FontWeight.w600,
                                            height: 1.2,
                                            color: dragging ? Colors.white : textCol,
                                            decoration: skipped ? TextDecoration.lineThrough : null,
                                          ),
                                        ),
                                      ),
                                      if (done && cw >= 42)
                                        Icon(
                                          Icons.check_circle_rounded,
                                          size: 11,
                                          color: dragging ? Colors.white : AppColors.success,
                                        )
                                      else if (s.locked && cw >= 44)
                                        Icon(
                                          Icons.lock_rounded,
                                          size: 10,
                                          color: dragging ? Colors.white70 : textCol.withValues(alpha: 0.7),
                                        ),
                                    ],
                                  ),
                                  if (showTime)
                                    Text(
                                      '${hm(s.start)}–${hm(s.end)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 9.2,
                                        height: 1.25,
                                        color: dragging
                                            ? Colors.white.withValues(alpha: 0.88)
                                            : textCol.withValues(alpha: 0.72),
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  if (showCourse)
                                    Text(
                                      s.courseTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 9.2,
                                        height: 1.2,
                                        color: dragging
                                            ? Colors.white.withValues(alpha: 0.82)
                                            : textCol.withValues(alpha: 0.62),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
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

        final now = DateTime.now();
        final nowCol = today.difference(widget.week).inDays;
        final nowTop = ((now.hour - h0) * 60 + now.minute) / 60 * _pph;

        return Column(
          children: [
            header,
            Divider(height: 1, color: borderCol),
            Expanded(
              child: Stack(
                children: [
                  SingleChildScrollView(
                    controller: _scroll,
                    physics: _dragId != null ? const NeverScrollableScrollPhysics() : null,
                    child: SizedBox(
                      height: height + 10,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // 晨/午/晚柔和氛围时段色带
                          ..._atmosphereBands(h0, h1, isDark),
                          // 今日竖向暖曦微高亮列底（柔和暖桃而非冷蓝）
                          if (nowCol >= 0 && nowCol <= 6)
                            Positioned(
                              left: _axis + nowCol * cw,
                              top: 0,
                              width: cw,
                              height: height,
                              child: Container(
                                color: AppColors.coral.withValues(alpha: isDark ? 0.08 : 0.045),
                              ),
                            ),
                          // 7 列竖向细分隔线
                          for (var i = 0; i < 7; i++)
                            Positioned(
                              left: _axis + i * cw,
                              top: 0,
                              height: height,
                              child: Container(
                                width: 1,
                                color: borderCol.withValues(alpha: isDark ? 0.42 : 0.55),
                              ),
                            ),
                          // 整点与半点细横线 + 时间轴刻度
                          for (var h = h0; h <= h1; h++) ...[
                            Positioned(
                              left: _axis,
                              right: 0,
                              top: (h - h0) * _pph,
                              child: Container(
                                height: 1,
                                color: borderCol.withValues(alpha: isDark ? 0.42 : 0.62),
                              ),
                            ),
                            if (h < h1)
                              Positioned(
                                left: _axis,
                                right: 0,
                                top: (h - h0) * _pph + _pph / 2,
                                child: Container(
                                  height: 1,
                                  color: borderCol.withValues(alpha: isDark ? 0.16 : 0.25),
                                ),
                              ),
                            Positioned(
                              left: 0,
                              width: _axis - 3,
                              top: (h - h0) * _pph - 6,
                              child: Text(
                                '${h.toString().padLeft(2, '0')}:00',
                                maxLines: 1,
                                softWrap: false,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w500,
                                  color: cs.outline,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                          // 当前时间线 + 珊瑚红光点标记
                          if (nowCol >= 0 && nowCol <= 6 && nowTop >= 0 && nowTop <= height)
                            Positioned(
                              left: _axis + nowCol * cw - 3.5,
                              width: cw + 3.5,
                              top: nowTop - 3.5,
                              child: Row(
                                children: [
                                  Container(
                                    width: 7.5,
                                    height: 7.5,
                                    decoration: BoxDecoration(
                                      color: AppColors.coral,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.coral.withValues(alpha: 0.45),
                                          blurRadius: 5,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(child: Container(height: 1.8, color: AppColors.coral)),
                                ],
                              ),
                            ),
                          ...blocks,
                        ],
                      ),
                    ),
                  ),
                  // 拖动时的实时目标时间预览浮标
                  if (draggingSlot != null && dragPreviewTarget != null)
                    Positioned(
                      top: 8,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.navy,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: AppColors.softShadow(context),
                            ),
                            child: Text(
                              '松手移至：${dragPreviewTarget.month}月${dragPreviewTarget.day}日 '
                              '周${weekdayNames[dragPreviewTarget.weekday - 1]} ${hm(dragPreviewTarget)}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (widget.canDrag)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.touch_app_outlined, size: 13, color: cs.outline),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        widget.onSelectDay != null
                            ? '点日期看日程 · 点色块学习 · 长按拖动调课'
                            : '轻点色块查看或开始学习 · 长按拖动调整时间',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(color: cs.outline),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 日视图：多彩手账 7 天节奏选择条 + 激励进度卡 + 立体时间轴日程卡片
class _DayList extends StatelessWidget {
  const _DayList({
    required this.week,
    required this.day,
    required this.slots,
    required this.canEdit,
    required this.onDay,
    required this.onTap,
    required this.onStudy,
    required this.onFocus,
    required this.onMarkDone,
  });

  final DateTime week;
  final DateTime day;
  final List<PlanSlot> slots;
  final bool canEdit;
  final void Function(DateTime) onDay;
  final void Function(PlanSlot) onTap;
  final void Function(PlanSlot) onStudy;
  final void Function(PlanSlot) onFocus;
  final void Function(PlanSlot) onMarkDone;

  String _dayCheer(int totalCount, int doneCount) {
    if (totalCount == 0) return '今天没有排课，自在休息或随手刷几张闪卡吧';
    if (doneCount == totalCount) return '今日计划已全部达成，成就感满满！';
    if (doneCount == 0) return '今天有 $totalCount 段学习安排，从第一段开始进入状态';
    return '已完成 $doneCount 段，还差 ${totalCount - doneCount} 段就清空今日任务啦';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final today = dateOnly(DateTime.now());
    final sel = (day.isBefore(week) || day.isAfter(week.add(const Duration(days: 6)))) ? week : day;
    final list = slots.where((s) => dateOnly(s.start) == sel).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final active = list.where((s) => s.status != 'skipped').toList();
    final total = active.fold<int>(0, (a, s) => a + s.minutes);
    final done = active.where((s) => s.status == 'done').length;
    final dayPct = active.isEmpty ? 0.0 : (done / active.length).clamp(0.0, 1.0);

    return Column(
      children: [
        // 7 天柔和多彩胶囊选择条（去掉厚重纯蓝块）
        SoftCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          radius: 18,
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final d = week.add(Duration(days: i));
                      final daySlots = slots.where((s) => s.status != 'skipped' && dateOnly(s.start) == d).toList();
                      final on = d == sel;
                      final isToday = d == today;
                      final accent = isToday ? AppColors.coral : AppColors.indigo;
                      return GestureDetector(
                        onTap: () => onDay(d),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          decoration: BoxDecoration(
                            color: on
                                ? accent.withValues(alpha: isDark ? 0.26 : 0.13)
                                : (isToday ? AppColors.coral.withValues(alpha: isDark ? 0.10 : 0.05) : null),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: on
                                  ? accent.withValues(alpha: 0.45)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                isToday ? '今天' : '周${weekdayNames[i]}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: on || isToday ? FontWeight.w700 : FontWeight.w500,
                                  color: on || isToday ? accent : cs.outline,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${d.day}',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: on
                                      ? accent
                                      : (isToday ? AppColors.coral : cs.onSurface),
                                ),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 6,
                                child: daySlots.isEmpty
                                    ? Center(
                                        child: Container(
                                          width: 10,
                                          height: 2,
                                          decoration: BoxDecoration(
                                            color: cs.outline.withValues(alpha: 0.25),
                                            borderRadius: BorderRadius.circular(2),
                                          ),
                                        ),
                                      )
                                    : Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          for (final s in daySlots.take(3))
                                            Container(
                                              width: 5,
                                              height: 5,
                                              margin: const EdgeInsets.symmetric(horizontal: 1),
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: s.status == 'done'
                                                    ? AppColors.success
                                                    : courseColor(s.courseId),
                                              ),
                                            ),
                                        ],
                                      ),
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
        const SizedBox(height: 10),
        Expanded(
          child: list.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    EmptyStateView(
                      icon: Icons.spa_outlined,
                      color: AppColors.success,
                      topPadding: 44,
                      title: '这一天没有排课',
                      message: '可以轻松休息一下，或者去「今日复习」刷几张闪卡巩固记忆',
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 96),
                  children: [
                    // 趣味进度横幅卡
                    SoftCard(
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                      radius: 16,
                      shadow: false,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: done == active.length && active.isNotEmpty
                            ? (isDark
                                ? [const Color(0xFF142A24), const Color(0xFF13252C)]
                                : [const Color(0xFFF0FBF6), const Color(0xFFF3FAF8)])
                            : (isDark
                                ? [const Color(0xFF1A2236), const Color(0xFF1D243B)]
                                : [const Color(0xFFFFFBF7), const Color(0xFFF5F4FF)]),
                      ),
                      borderColor: (done == active.length ? AppColors.success : AppColors.indigo)
                          .withValues(alpha: isDark ? 0.30 : 0.20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                done == active.length
                                    ? Icons.celebration_rounded
                                    : Icons.wb_sunny_outlined,
                                size: 17,
                                color: done == active.length ? AppColors.success : AppColors.coral,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  _dayCheer(active.length, done),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.white : AppColors.navy,
                                  ),
                                ),
                              ),
                              StatusPill(
                                '$total 分钟',
                                color: done == active.length ? AppColors.success : AppColors.indigo,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: dayPct,
                              minHeight: 5,
                              color: done == active.length ? AppColors.success : AppColors.coral,
                              backgroundColor: (done == active.length ? AppColors.success : AppColors.coral)
                                  .withValues(alpha: isDark ? 0.18 : 0.12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (int i = 0; i < list.length; i++)
                      _DaySlotCard(
                        slot: list[i],
                        canEdit: canEdit,
                        isLast: i == list.length - 1,
                        onTap: () => onTap(list[i]),
                        onStudy: list[i].itemId != null ? () => onStudy(list[i]) : null,
                        onFocus: () => onFocus(list[i]),
                        onMarkDone: () => onMarkDone(list[i]),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _DaySlotCard extends StatelessWidget {
  const _DaySlotCard({
    required this.slot,
    required this.canEdit,
    required this.isLast,
    required this.onTap,
    required this.onStudy,
    required this.onFocus,
    required this.onMarkDone,
  });

  final PlanSlot slot;
  final bool canEdit;
  final bool isLast;
  final VoidCallback onTap;
  final VoidCallback? onStudy;
  final VoidCallback onFocus;
  final VoidCallback onMarkDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final color = courseColor(slot.courseId);
    final icon = courseIcon(slot.courseId);
    final actionable = slot.status == 'planned' || slot.status == 'missed';
    final skipped = slot.status == 'skipped';
    final done = slot.status == 'done';
    final now = DateTime.now();
    final isHappeningNow = !done && !skipped && now.isAfter(slot.start) && now.isBefore(slot.end);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 左侧立体视觉时间轴（起止时刻 + 彩色课程节点 + 连接线）
          SizedBox(
            width: 58,
            child: Column(
              children: [
                Text(
                  hm(slot.start),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: done || skipped ? cs.outline : (isHappeningNow ? AppColors.coral : color),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  hm(slot.end),
                  style: TextStyle(
                    fontSize: 11,
                    color: cs.outline,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done
                        ? AppColors.success
                        : (isHappeningNow
                            ? AppColors.coral
                            : color.withValues(alpha: isDark ? 0.30 : 0.18)),
                    border: Border.all(
                      color: done ? AppColors.success : (isHappeningNow ? AppColors.coral : color),
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: done
                      ? const Icon(Icons.check_rounded, size: 9, color: Colors.white)
                      : null,
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: isDark ? 0.22 : 0.16),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          // 右侧水彩柔色课程卡片
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                padding: const EdgeInsets.all(14),
                radius: 18,
                color: Color.alphaBlend(
                  color.withValues(alpha: done || skipped ? 0.03 : (isDark ? 0.12 : 0.055)),
                  cs.surface,
                ),
                borderColor: isHappeningNow
                    ? AppColors.coral.withValues(alpha: 0.55)
                    : (slot.status == 'missed'
                        ? cs.error.withValues(alpha: 0.45)
                        : color.withValues(alpha: isDark ? 0.26 : 0.18)),
                onTap: onTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: isDark ? 0.24 : 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 12.5, color: color),
                              const SizedBox(width: 4),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 130),
                                child: Text(
                                  slot.courseTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${slot.minutes}分',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cs.outline),
                        ),
                        const Spacer(),
                        if (isHappeningNow)
                          const StatusPill('正在进行', color: AppColors.coral, icon: Icons.bolt_rounded)
                        else
                          _StatusPill(status: slot.status),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      slot.lessonTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15.5,
                        decoration: skipped || done ? TextDecoration.lineThrough : null,
                        color: skipped || done ? cs.outline : (isDark ? Colors.white : AppColors.navy),
                      ),
                    ),
                    if (slot.locked) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 12, color: cs.outline),
                          const SizedBox(width: 4),
                          Text('已锁定该时间段', style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5, color: cs.outline)),
                        ],
                      ),
                    ],
                    if (actionable) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (onStudy != null)
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: color.withValues(alpha: isDark ? 0.28 : 0.14),
                                foregroundColor: isDark ? Colors.white : color,
                                minimumSize: const Size(64, 34),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: onStudy,
                              icon: const Icon(Icons.play_arrow_rounded, size: 17),
                              label: const Text('去学习', style: TextStyle(fontSize: 12.5)),
                            ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.coral,
                              side: BorderSide(color: AppColors.coral.withValues(alpha: 0.35)),
                              minimumSize: const Size(64, 34),
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: onFocus,
                            icon: const Icon(Icons.timer_outlined, size: 15),
                            label: const Text('番茄专注', style: TextStyle(fontSize: 12.5)),
                          ),
                          if (canEdit)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(64, 34),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                foregroundColor: AppColors.success,
                                side: BorderSide(color: AppColors.success.withValues(alpha: 0.4)),
                              ),
                              onPressed: onMarkDone,
                              icon: const Icon(Icons.check_rounded, size: 16),
                              label: const Text('打卡完成', style: TextStyle(fontSize: 12.5)),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
