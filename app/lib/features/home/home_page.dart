import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_fab.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../auth/session.dart';
import '../courses/courses_api.dart';
import '../courses/courses_page.dart';
import '../courses/models.dart';
import '../engagement/ai_tasks_page.dart';
import '../engagement/engagement_api.dart';
import '../engagement/focus_controller.dart';
import '../engagement/notifications_page.dart';
import '../engagement/reco_card.dart';
import '../me/schools.dart';
import '../plan/plan_api.dart';
import '../plan/plan_page.dart' show courseColor;
import '../review/review_api.dart';
import '../review/today_card.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 6) return '夜深了';
    if (h < 12) return '早上好';
    if (h < 14) return '中午好';
    if (h < 18) return '下午好';
    return '晚上好';
  }

  String _todayLabel() {
    final now = DateTime.now();
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    return '${now.month}月${now.day}日 · 周${weekdays[now.weekday - 1]}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    if (me == null) return const SizedBox.shrink();
    final q = me.quota;
    final total = q.granted + q.bonus;
    final todayPlan = ref.watch(todayPlanProvider).value;
    final focus = ref.watch(focusProvider);
    final planSlots = (todayPlan?.slots ?? const <PlanSlot>[]).where((s) => s.status != 'skipped').toList();
    final planDone = planSlots.where((s) => s.status == 'done').length;

    final canPlan = me.hasPerm('app:plan:view');
    final canPlanEdit = me.hasPerm('app:plan:edit');
    final canKb = me.menus.any((m) => m.path == '/kb');
    final canNote = me.hasPerm('app:note:edit');

    final quickActions = <_QuickAction>[
      if (canPlan)
        _QuickAction(
          icon: focus.isRunning ? Icons.local_fire_department_rounded : Icons.timer_outlined,
          label: focus.isStarted ? focus.formattedRemaining : '番茄专注',
          badge: focus.isRunning ? '计时中' : (focus.isPaused ? '已暂停' : null),
          color: AppColors.coral,
          onTap: () => context.push('/plan/focus'),
        ),
      if (canPlanEdit)
        _QuickAction(
          icon: Icons.auto_awesome_rounded,
          label: 'AI 排课',
          color: AppColors.cyanDeep,
          onTap: () => context.push('/plan/chat'),
        ),
      _QuickAction(
        icon: Icons.style_rounded,
        label: '复习闪卡',
        color: AppColors.indigo,
        onTap: () => context.push('/home/review'),
      ),
      if (canKb)
        _QuickAction(
          icon: Icons.psychology_rounded,
          label: 'AI 问答',
          color: AppColors.success,
          onTap: () => context.go('/kb'),
        )
      else if (canNote)
        _QuickAction(
          icon: Icons.edit_note_rounded,
          label: '快速笔记',
          color: AppColors.warning,
          onTap: () => context.push('/notes/new'),
        ),
    ];

    final todayPlanCard = SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            icon: Icons.today_rounded,
            iconColor: AppColors.indigo,
            title: '今日计划',
            subtitle: planSlots.isEmpty ? null : '已完成 $planDone / ${planSlots.length} 段学习',
            trailing: canPlan
                ? TextButton.icon(
                    onPressed: () => context.go('/plan'),
                    icon: const Text('课表'),
                    label: const Icon(Icons.chevron_right_rounded, size: 18),
                  )
                : null,
          ),
          const SizedBox(height: 14),
          const _TodayPlan(),
        ],
      ),
    );

    final continueCard = SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            icon: Icons.play_circle_filled_rounded,
            iconColor: AppColors.mark,
            title: '继续学习',
            trailing: TextButton.icon(
              onPressed: () => context.go('/courses'),
              icon: const Text('全部课程'),
              label: const Icon(Icons.chevron_right_rounded, size: 18),
            ),
          ),
          const SizedBox(height: 12),
          const _ContinueLearning(),
        ],
      ),
    );

    final quotaCard = _AiQuotaCard(quota: q, total: total, planName: me.planName);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(myCoursesProvider);
            ref.invalidate(todayPlanProvider);
            ref.invalidate(unreadProvider);
            ref.invalidate(recommendationsProvider);
            ref.invalidate(cardStatsProvider);
            ref.read(aiTasksVersionProvider.notifier).bump();
            await ref.read(sessionProvider.notifier).reload();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
            children: [
              PageContent(
                maxWidth: 1080,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 顶部清透晨曦迎宾卡（柔和高质感渐变 + 今日进度环 + 番茄状态联动）
                    _HeroBanner(
                      greeting: '${_greeting()}，${me.displayName}',
                      dateLabel: _todayLabel(),
                      me: me,
                      planSummary: planSlots.isEmpty
                          ? (todayPlan?.planned == true ? '今日空闲' : '待排课')
                          : '$planDone / ${planSlots.length} 段',
                      planProgress: planSlots.isEmpty ? null : (planDone / planSlots.length).clamp(0.0, 1.0),
                      quotaRemaining: q.remaining,
                      quotaLabel: q.school ?? me.planName,
                      focus: focus,
                    ),
                    const SizedBox(height: 14),
                    // 高频快捷入口栏
                    if (quickActions.isNotEmpty) ...[
                      _QuickActionRow(actions: quickActions),
                      const SizedBox(height: 14),
                    ],
                    // 实时 AI 任务进度/失败重发提示条（有运行中或失败/超时任务时自动出现）
                    const AiTasksHomeStrip(),
                    // 拖延提醒 / AI 鼓励条
                    const _ReminderStrip(),
                    // 响应式主体：宽屏双栏，手机单栏
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth >= 820) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 11,
                                child: Column(
                                  children: [
                                    todayPlanCard,
                                    const SizedBox(height: 14),
                                    continueCard,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                flex: 9,
                                child: Column(
                                  children: [
                                    const TodayReviewCard(),
                                    const RecommendationsCard(),
                                    quotaCard,
                                  ],
                                ),
                              ),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            todayPlanCard,
                            const SizedBox(height: 14),
                            const TodayReviewCard(),
                            continueCard,
                            const SizedBox(height: 14),
                            const RecommendationsCard(),
                            quotaCard,
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      // 快速笔记：先进收件箱，之后再归到课程里
      floatingActionButton: canNote
          ? AppFab(
              onPressed: () {
                hapticTap();
                context.push('/notes/new');
              },
              icon: const Icon(Icons.edit_rounded),
              label: '快速笔记',
            )
          : null,
    );
  }
}

class _HeroBanner extends ConsumerWidget {
  const _HeroBanner({
    required this.greeting,
    required this.dateLabel,
    required this.me,
    required this.planSummary,
    required this.planProgress,
    required this.quotaRemaining,
    required this.quotaLabel,
    required this.focus,
  });

  final String greeting;
  final String dateLabel;
  final Me me;
  final String planSummary;
  final double? planProgress;
  final int quotaRemaining;
  final String quotaLabel;
  final FocusState focus;

  (IconData, Color, String) _moodAccent() {
    final h = DateTime.now().hour;
    if (h < 6) return (Icons.nights_stay_rounded, AppColors.indigo, '静谧夜读');
    if (h < 12) return (Icons.wb_sunny_rounded, AppColors.warning, '晨间时光');
    if (h < 18) return (Icons.wb_cloudy_rounded, AppColors.cyanDeep, '午后笃行');
    return (Icons.auto_awesome_rounded, AppColors.indigo, '晚间复盘');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final (moodIcon, moodColor, moodText) = _moodAccent();
    final ink = isDark ? Colors.white : AppColors.navy;
    final subInk = isDark ? Colors.white.withValues(alpha: 0.72) : cs.outline;

    return Container(
      decoration: BoxDecoration(
        gradient: isDark ? AppColors.heroDarkGradient : AppColors.heroGradient,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? AppColors.borderDark
              : Color.alphaBlend(moodColor.withValues(alpha: 0.14), AppColors.borderLight),
        ),
        boxShadow: AppColors.softShadow(context, tint: moodColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 柔和暖曦与清荷弥散光斑（取代大面积浓蓝块，画面更通透富有层次）
          Positioned(
            right: -36,
            top: -46,
            child: IgnorePointer(
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      moodColor.withValues(alpha: isDark ? 0.22 : 0.15),
                      moodColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: -40,
            bottom: -64,
            child: IgnorePointer(
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.cyan.withValues(alpha: isDark ? 0.16 : 0.13),
                      AppColors.cyan.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 54,
            bottom: -54,
            child: IgnorePointer(
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.coral.withValues(alpha: isDark ? 0.14 : 0.10),
                      AppColors.coral.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: moodColor.withValues(alpha: isDark ? 0.22 : 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(moodIcon, size: 12.5, color: moodColor),
                                    const SizedBox(width: 4),
                                    Text(
                                      moodText,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: moodColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  dateLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: subInk,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            greeting,
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              color: ink,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (me.tenants.isNotEmpty)
                            Material(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.white.withValues(alpha: 0.85),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                                side: BorderSide(color: AppColors.borderOf(context)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => showSchoolSwitcher(context, ref),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        me.tenant == null ? Icons.person_outline_rounded : Icons.school_rounded,
                                        size: 14,
                                        color: cs.primary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        me.tenant?.name ?? '个人空间',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: ink,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: subInk),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          else
                            Text(
                              planProgress == 1.0 ? '今日学习目标已全部达成，给自己点个赞' : '保持轻盈节奏，每天进步一点点',
                              style: TextStyle(fontSize: 12.5, color: subInk),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (planProgress != null) ...[
                      _MiniDailyRing(
                        progress: planProgress!,
                        onTap: me.hasPerm('app:plan:view') ? () => context.go('/plan') : null,
                      ),
                      const SizedBox(width: 6),
                    ],
                    const AiTasksHeaderButton(),
                    const SizedBox(width: 6),
                    const _Bell(),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _HeroStatChip(
                        icon: Icons.check_circle_outline_rounded,
                        accent: planProgress == 1.0 ? AppColors.success : AppColors.indigo,
                        label: '今日计划',
                        value: planSummary,
                        onTap: me.hasPerm('app:plan:view') ? () => context.go('/plan') : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: focus.isStarted
                          ? _HeroStatChip(
                              icon: focus.isRunning ? Icons.local_fire_department_rounded : Icons.pause_rounded,
                              accent: focus.isRunning ? AppColors.coral : AppColors.warning,
                              label: focus.isRunning ? '番茄专注中' : '专注已暂停',
                              value: focus.formattedRemaining,
                              onTap: () => context.push('/plan/focus'),
                            )
                          : _HeroStatChip(
                              icon: Icons.auto_awesome_rounded,
                              accent: AppColors.aiColorOf(context),
                              label: quotaLabel,
                              value: '$quotaRemaining 点',
                              onTap: () => context.push('/me/member'),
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

class _MiniDailyRing extends StatelessWidget {
  const _MiniDailyRing({required this.progress, this.onTap});

  final double progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = progress >= 1.0 ? AppColors.success : AppColors.indigo;
    final pct = (progress * 100).round();
    return Tooltip(
      message: '今日计划完成率 $pct%',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap == null
            ? null
            : () {
                hapticSelect();
                onTap!();
              },
        child: SizedBox(
          width: 42,
          height: 42,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: progress,
                strokeWidth: 3.5,
                color: color,
                backgroundColor: color.withValues(alpha: 0.14),
                strokeCap: StrokeCap.round,
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroStatChip extends StatelessWidget {
  const _HeroStatChip({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: isDark
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.white.withValues(alpha: 0.84),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accent.withValues(alpha: isDark ? 0.28 : 0.18)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                hapticSelect();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 16, color: accent),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: cs.outline),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : AppColors.navy,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null) Icon(Icons.chevron_right_rounded, size: 16, color: cs.outline),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAction {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.badge,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final String? badge;
}

class _QuickActionRow extends StatelessWidget {
  const _QuickActionRow({required this.actions});
  final List<_QuickAction> actions;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        for (int i = 0; i < actions.length; i++) ...[
          Expanded(
            child: SoftCard(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
              radius: 16,
              color: Color.alphaBlend(
                actions[i].color.withValues(alpha: isDark ? 0.14 : 0.05),
                Theme.of(context).colorScheme.surface,
              ),
              borderColor: actions[i].color.withValues(alpha: isDark ? 0.30 : 0.18),
              onTap: actions[i].onTap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconBadge(icon: actions[i].icon, color: actions[i].color, boxSize: 38, size: 19, radius: 12),
                      if (actions[i].badge != null)
                        Positioned(
                          right: -4,
                          top: -3,
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: actions[i].color,
                              shape: BoxShape.circle,
                              border: Border.all(color: Theme.of(context).colorScheme.surface, width: 1.5),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    actions[i].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: actions[i].badge != null ? actions[i].color : null,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (i + 1 < actions.length) const SizedBox(width: 10),
        ],
      ],
    );
  }
}

class _AiQuotaCard extends StatelessWidget {
  const _AiQuotaCard({required this.quota, required this.total, required this.planName});

  final AiQuota quota;
  final int total;
  final String planName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final aiColor = AppColors.aiColorOf(context);
    final ratio = total == 0 ? 0.0 : (quota.used / total).clamp(0.0, 1.0);
    return SoftCard(
      gradient: AppColors.aiTintGradient(isDark),
      borderColor: aiColor.withValues(alpha: isDark ? 0.35 : 0.25),
      onTap: () => context.push('/me/member'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            icon: Icons.auto_awesome_rounded,
            iconColor: aiColor,
            title: quota.school != null ? '学校 AI 点数' : '本月 AI 点数',
            trailing: StatusPill(quota.school ?? planName, color: cs.primary),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${quota.remaining}',
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : AppColors.navy,
                ),
              ),
              const SizedBox(width: 6),
              Text('点可用', style: theme.textTheme.bodySmall?.copyWith(color: cs.outline)),
              const Spacer(),
              Text(
                '已用 ${quota.used} / $total',
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, color: cs.primary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              color: aiColor,
              backgroundColor: aiColor.withValues(alpha: 0.16),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            quota.school != null ? '在学校空间内使用 AI 将扣减学校共享点数池' : '周期 ${quota.period} · 点击查看会员权益与兑换',
            style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
          ),
        ],
      ),
    );
  }
}

/// 右上角消息铃铛（未读数每分钟刷新）
class _Bell extends ConsumerWidget {
  const _Bell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadProvider).value?.$1 ?? 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? Colors.white.withValues(alpha: 0.10) : Colors.white.withValues(alpha: 0.88),
      shape: CircleBorder(side: BorderSide(color: AppColors.borderOf(context))),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: '消息通知',
        onPressed: () async {
          hapticSelect();
          await context.push('/home/notifications');
          ref.invalidate(unreadProvider);
        },
        icon: Badge(
          isLabelVisible: unread > 0,
          backgroundColor: AppColors.coral,
          textColor: Colors.white,
          label: Text(unread > 99 ? '99+' : '$unread', style: const TextStyle(fontWeight: FontWeight.w700)),
          child: Icon(
            Icons.notifications_none_rounded,
            color: isDark ? Colors.white : AppColors.navy,
          ),
        ),
      ),
    );
  }
}

/// 拖延提醒条：最新一条没读的提醒 / 鼓励，可以直接开始学习
class _ReminderStrip extends ConsumerWidget {
  const _ReminderStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(unreadProvider).value?.$2;
    if (n == null) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final encourage = n.kind == 'encourage';
    final accent = encourage ? AppColors.indigo : AppColors.warning;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        color: accent.withValues(alpha: isDark ? 0.16 : 0.08),
        borderColor: accent.withValues(alpha: isDark ? 0.38 : 0.28),
        shadow: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(
                  icon: encourage ? Icons.favorite_rounded : Icons.alarm_rounded,
                  color: accent,
                  boxSize: 32,
                  size: 17,
                  radius: 10,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    n.title,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                ),
                IconButton(
                  tooltip: '知道了',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, size: 18, color: Theme.of(context).colorScheme.outline),
                  onPressed: () async {
                    await ref.read(engagementApiProvider).markRead([n.id]);
                    ref.invalidate(unreadProvider);
                  },
                ),
              ],
            ),
            if (n.body.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 42, top: 4, right: 8),
                child: Text(
                  n.body,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(64, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                onPressed: () => openNotification(context, ref, n),
                icon: Icon(n.focusMinutes != null ? Icons.timer_outlined : Icons.play_arrow_rounded, size: 18),
                label: Text(n.focusMinutes != null ? '开始专注 ${n.focusMinutes} 分钟' : '立即去学习'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 今天的学习安排：还没过去的排前面，最多 4 段
class _TodayPlan extends ConsumerWidget {
  const _TodayPlan();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final me = ref.watch(sessionProvider).value;
    if (!(me?.hasPerm('app:plan:view') ?? false)) {
      return Text('暂无使用学习计划的权限', style: TextStyle(color: cs.outline));
    }
    final async = ref.watch(todayPlanProvider);
    final d = async.value;
    if (d == null) {
      return async.hasError
          ? Text('计划加载失败，下拉刷新重试', style: TextStyle(color: cs.outline))
          : const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(minHeight: 4),
            );
    }
    final slots = d.slots.where((s) => s.status != 'skipped').toList();
    if (slots.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.softSurfaceOf(context),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            IconBadge(
              icon: d.planned ? Icons.spa_outlined : Icons.auto_awesome_rounded,
              color: d.planned ? AppColors.success : cs.primary,
              boxSize: 40,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                d.planned ? '今天没有安排，好好休息或自由复习吧' : '还没有学习计划，让 AI 按你的空闲时间一键排课',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.45),
              ),
            ),
            if (!d.planned && (me?.hasPerm('app:plan:edit') ?? false)) ...[
              const SizedBox(width: 8),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(56, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => context.push('/plan/chat'),
                child: const Text('去排课', style: TextStyle(fontSize: 13)),
              ),
            ],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < slots.take(4).length; i++) ...[
          _PlanSlotRow(slot: slots[i]),
          if (i + 1 < slots.take(4).length) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _PlanSlotRow extends StatelessWidget {
  const _PlanSlotRow({required this.slot});
  final PlanSlot slot;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final done = slot.status == 'done';
    final color = courseColor(slot.courseId);
    return Material(
      color: AppColors.softSurfaceOf(context).withValues(alpha: done ? 0.55 : 0.9),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: slot.itemId == null
            ? null
            : () {
                hapticSelect();
                context.push('/courses/${slot.courseId}/items/${slot.itemId}');
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 36,
                decoration: BoxDecoration(
                  color: done ? cs.outline.withValues(alpha: 0.4) : color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slot.lessonTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        decoration: done ? TextDecoration.lineThrough : null,
                        color: done ? cs.outline : null,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 12.5, color: cs.outline),
                        const SizedBox(width: 4),
                        Text(
                          '${hm(slot.start)}-${hm(slot.end)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: done ? cs.outline : color,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            slot.courseTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: cs.outline),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (done)
                const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 22)
              else ...[
                Tooltip(
                  message: '开启番茄专注',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      hapticTap();
                      final q = <String, String>{
                        'minutes': '${slot.minutes.clamp(5, 90)}',
                        'course': '${slot.courseId}',
                        if (slot.itemId != null) 'item': '${slot.itemId}',
                        'slot': '${slot.id}',
                        'title': '${slot.courseTitle} · ${slot.lessonTitle}',
                      };
                      context.push(Uri(path: '/plan/focus', queryParameters: q).toString());
                    },
                    child: const IconBadge(
                      icon: Icons.timer_outlined,
                      color: AppColors.coral,
                      boxSize: 32,
                      size: 16,
                      radius: 10,
                    ),
                  ),
                ),
                if (slot.itemId != null) ...[
                  const SizedBox(width: 6),
                  IconBadge(
                    icon: Icons.play_arrow_rounded,
                    color: color,
                    boxSize: 32,
                    size: 18,
                    radius: 10,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 最近学习、还没学完的课程（最多 3 门）
class _ContinueLearning extends ConsumerWidget {
  const _ContinueLearning();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final async = ref.watch(myCoursesProvider);
    final list = (async.value ?? const <Course>[])
        .where((c) => c.mine != null && c.mine!.status != BoardStatus.done && c.mine!.status != BoardStatus.archived)
        .take(3)
        .toList();
    if (async.isLoading && list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(minHeight: 4),
      );
    }
    if (list.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.softSurfaceOf(context),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const IconBadge(icon: Icons.auto_stories_outlined, color: AppColors.mark, boxSize: 40, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '还没有在学的课程，去课程广场逛逛或创建一门专属课程吧',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.45),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(56, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => context.go('/courses'),
              child: const Text('去看看', style: TextStyle(fontSize: 13)),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (int i = 0; i < list.length; i++) ...[
          _ContinueCourseRow(course: list[i]),
          if (i + 1 < list.length) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ContinueCourseRow extends StatelessWidget {
  const _ContinueCourseRow({required this.course});
  final Course course;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pct = (course.mine!.progress * 100).round();
    return Material(
      color: AppColors.softSurfaceOf(context).withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          hapticSelect();
          context.push('/courses/${course.id}');
        },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              CourseCover(course: course, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(value: course.mine!.progress, minHeight: 5),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$pct%',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: cs.outline),
            ],
          ),
        ),
      ),
    );
  }
}
