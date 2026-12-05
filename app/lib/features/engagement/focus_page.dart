import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../plan/plan_api.dart';
import 'focus_controller.dart';

/// 专注 / 番茄钟（§2.8）：全局持久化倒计时，切换任意页面持续计时不中断，时长自动记录。
class FocusPage extends ConsumerStatefulWidget {
  const FocusPage({
    super.key,
    this.minutes,
    this.courseId,
    this.itemId,
    this.slotId,
    this.title,
  });

  /// 路由显式指定时长（例如从提醒「只学 10 分钟」或计划卡片进入）；未指定时保留全局上次时长或默认 25 分钟
  final int? minutes;
  final int? courseId;
  final int? itemId;
  final int? slotId;
  final String? title;

  @override
  ConsumerState<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends ConsumerState<FocusPage> {
  late final PlanApi _plan = ref.read(planApiProvider);

  bool get _hasExplicitTarget =>
      widget.courseId != null || widget.itemId != null || widget.slotId != null || (widget.title?.isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = ref.read(focusProvider.notifier);
      final cur = ref.read(focusProvider);
      // 当前没有正在进行的专注时，按入口参数初始化目标与时长
      if (!cur.isStarted && (!cur.isFinished || _hasExplicitTarget || widget.minutes != null)) {
        ctrl.prepare(
          minutes: widget.minutes ?? (cur.targetMinutes > 0 ? cur.targetMinutes : 25),
          courseId: widget.courseId,
          itemId: widget.itemId,
          slotId: widget.slotId,
          title: widget.title,
        );
      }
    });
  }

  Future<void> _stop(FocusState s) async {
    final elapsedMin = (s.elapsedSec / 60).floor();
    final ok = await confirmAction(
      context,
      title: '提前结束本次专注？',
      message: elapsedMin > 0
          ? '已累计专注 $elapsedMin 分钟，系统会按实际专注时长自动记录。'
          : '结束并重置当前计时器，之后可随时重新开启。',
      confirmLabel: '结束专注',
      cancelLabel: '继续专注',
    );
    if (!ok || !mounted) return;
    ref.read(focusProvider.notifier).stopAndReset();
  }

  Future<void> _markSlotDone(int slotId) async {
    try {
      await _plan.updateSlot(slotId, status: 'done');
      ref.read(planVersionProvider.notifier).bump();
      ref.read(focusProvider.notifier).dismissFinished();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已标记该段学习计划完成')));
        if (context.canPop()) context.pop();
      }
    } catch (_) {
      if (mounted && context.canPop()) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final focus = ref.watch(focusProvider);
    final ctrl = ref.read(focusProvider.notifier);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final accent = focus.isFinished
        ? AppColors.success
        : (focus.isRunning ? AppColors.coral : (focus.isPaused ? AppColors.warning : AppColors.indigo));
    final showSwitchHint = focus.isStarted &&
        _hasExplicitTarget &&
        (widget.slotId != focus.slotId || (widget.title != null && widget.title != focus.title));

    return Scaffold(
      appBar: AppBar(
        title: const Text('番茄专注'),
        actions: [
          if (focus.isStarted)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  hapticSelect();
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
                icon: const Icon(Icons.picture_in_picture_alt_rounded, size: 17),
                label: const Text('切页继续计时', style: TextStyle(fontSize: 13)),
              ),
            ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.32),
            radius: 1.1,
            colors: [
              accent.withValues(alpha: isDark ? 0.14 : 0.08),
              theme.scaffoldBackgroundColor,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showSwitchHint) ...[
                      SoftCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        radius: 14,
                        shadow: false,
                        color: AppColors.warning.withValues(alpha: isDark ? 0.16 : 0.09),
                        borderColor: AppColors.warning.withValues(alpha: 0.3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '正在进行「${focus.title ?? '番茄专注'}」，是否改为专注「${widget.title ?? '新任务'}」？',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                hapticTap();
                                ctrl.prepare(
                                  minutes: widget.minutes ?? 25,
                                  courseId: widget.courseId,
                                  itemId: widget.itemId,
                                  slotId: widget.slotId,
                                  title: widget.title,
                                  force: true,
                                );
                              },
                              child: const Text('切换'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    StatusPill(
                      focus.isFinished
                          ? '专注达成'
                          : (focus.isRunning
                              ? '心流计时中 · 切页不中断'
                              : (focus.isPaused ? '已暂停 · 随时继续' : '准备进入专注')),
                      color: accent,
                      icon: focus.isFinished
                          ? Icons.verified_rounded
                          : (focus.isRunning
                              ? Icons.local_fire_department_rounded
                              : (focus.isPaused ? Icons.pause_circle_outline_rounded : Icons.spa_outlined)),
                    ),
                    const SizedBox(height: 12),
                    if (focus.title != null && focus.title!.isNotEmpty) ...[
                      Text(
                        focus.title!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      focus.isFinished
                          ? '已完成 ${focus.targetMinutes} 分钟高质量专注，继续保持好节奏！'
                          : (focus.isStarted
                              ? '计时会在应用内全局持久化，切换去查笔记、看视频也会在顶部实时显示'
                              : '选一个舒适的专注时长，开启一段不受打扰的学习时光'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: cs.outline, height: 1.5),
                    ),
                    const SizedBox(height: 28),
                    // 柔光番茄表盘
                    SizedBox(
                      width: 262,
                      height: 262,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 230,
                            height: 230,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: cs.surface,
                              boxShadow: AppColors.softShadow(context, tint: accent),
                            ),
                          ),
                          CustomPaint(
                            size: const Size(262, 262),
                            painter: _FocusRingPainter(
                              progress: focus.isFinished ? 1.0 : focus.progress,
                              trackColor: AppColors.borderOf(context),
                              colors: focus.isFinished
                                  ? const [AppColors.success, Color(0xFF4ADE80)]
                                  : focus.isRunning
                                      ? const [AppColors.coral, Color(0xFFF59E6C), AppColors.mark]
                                      : const [AppColors.indigo, AppColors.sky, AppColors.cyan],
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            child: focus.isFinished
                                ? const Column(
                                    key: ValueKey('done'),
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.check_rounded, size: 74, color: AppColors.success),
                                      Text(
                                        '专注达成',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.success,
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    key: const ValueKey('clock'),
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        focus.formattedRemaining,
                                        style: theme.textTheme.displayMedium?.copyWith(
                                          fontSize: 48,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.5,
                                          color: isDark ? Colors.white : AppColors.navy,
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        focus.isStarted
                                            ? '已专注 ${(focus.elapsedSec / 60).floor()} / ${focus.targetMinutes} 分钟'
                                            : '目标 ${focus.targetMinutes} 分钟',
                                        style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    if (!focus.isStarted && !focus.isFinished)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          for (final m in const [10, 25, 45, 60])
                            ChoiceChip(
                              label: Text('$m 分钟'),
                              selected: focus.targetMinutes == m,
                              showCheckmark: false,
                              onSelected: (_) {
                                hapticSelect();
                                ctrl.setMinutes(m);
                              },
                            ),
                        ],
                      ),
                    const SizedBox(height: 22),
                    if (focus.isFinished) ...[
                      if (focus.slotId != null)
                        SizedBox(
                          width: 240,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.success,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _markSlotDone(focus.slotId!),
                            icon: const Icon(Icons.task_alt_rounded),
                            label: const Text('标记这段计划完成'),
                          ),
                        ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: 240,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            hapticSelect();
                            ctrl.restartSame();
                          },
                          icon: const Icon(Icons.replay_rounded, size: 18),
                          label: const Text('再来一轮专注'),
                        ),
                      ),
                    ] else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (focus.isStarted) ...[
                            OutlinedButton.icon(
                              onPressed: () => _stop(focus),
                              icon: const Icon(Icons.stop_rounded, size: 20),
                              label: const Text('结束'),
                            ),
                            const SizedBox(width: 12),
                          ],
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(158, 50),
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                            ),
                            onPressed: ctrl.togglePlayPause,
                            icon: Icon(
                              focus.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              size: 22,
                            ),
                            label: Text(
                              focus.isRunning ? '暂停' : (focus.isStarted ? '继续专注' : '开始专注'),
                            ),
                          ),
                        ],
                      ),
                    if (focus.hasLesson) ...[
                      const SizedBox(height: 18),
                      TextButton.icon(
                        onPressed: () => context.push(
                          '/courses/${focus.courseId}/items/${focus.itemId}',
                        ),
                        icon: const Icon(Icons.play_circle_outline_rounded),
                        label: Text(focus.isStarted ? '去对应课时学习（计时继续）' : '直接打开对应课时学习'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter({
    required this.progress,
    required this.trackColor,
    required this.colors,
  });

  final double progress;
  final Color trackColor;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    const stroke = 11.0;
    final radius = (size.shortestSide - stroke) / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    final sweep = math.max(0.02, progress) * math.pi * 2;
    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [...colors, colors.first],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);

    // 进度端点头光点
    final tipAngle = -math.pi / 2 + sweep;
    final tip = Offset(center.dx + math.cos(tipAngle) * radius, center.dy + math.sin(tipAngle) * radius);
    canvas.drawCircle(tip, 7.5, Paint()..color = colors.last.withValues(alpha: 0.35));
    canvas.drawCircle(tip, 4.2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_FocusRingPainter old) =>
      old.progress != progress || old.trackColor != trackColor || old.colors != colors;
}
