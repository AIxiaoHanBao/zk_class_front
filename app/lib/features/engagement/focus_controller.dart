import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import 'engagement_api.dart';

enum FocusPhase { idle, running, paused, finished }

class FocusState {
  const FocusState({
    this.phase = FocusPhase.idle,
    this.targetMinutes = 25,
    this.remainingSec = 25 * 60,
    this.endAtMs,
    this.finishedAtMs,
    this.courseId,
    this.itemId,
    this.slotId,
    this.title,
  });

  final FocusPhase phase;
  final int targetMinutes;
  final int remainingSec;
  final int? endAtMs;
  final int? finishedAtMs;
  final int? courseId;
  final int? itemId;
  final int? slotId;
  final String? title;

  int get totalSec => targetMinutes * 60;
  int get elapsedSec => (totalSec - remainingSec).clamp(0, totalSec);
  double get progress => totalSec == 0 ? 0.0 : (elapsedSec / totalSec).clamp(0.0, 1.0);
  bool get isRunning => phase == FocusPhase.running;
  bool get isPaused => phase == FocusPhase.paused;
  bool get isFinished => phase == FocusPhase.finished;
  bool get isStarted => phase == FocusPhase.running || phase == FocusPhase.paused;
  bool get isActive => phase != FocusPhase.idle;
  bool get hasLesson => courseId != null && itemId != null;

  String get formattedRemaining {
    final sec = remainingSec.clamp(0, 99 * 60 + 59);
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  FocusState copyWith({
    FocusPhase? phase,
    int? targetMinutes,
    int? remainingSec,
    int? endAtMs,
    bool clearEndAt = false,
    int? finishedAtMs,
    bool clearFinishedAt = false,
    int? courseId,
    bool clearCourse = false,
    int? itemId,
    bool clearItem = false,
    int? slotId,
    bool clearSlot = false,
    String? title,
    bool clearTitle = false,
  }) {
    return FocusState(
      phase: phase ?? this.phase,
      targetMinutes: targetMinutes ?? this.targetMinutes,
      remainingSec: remainingSec ?? this.remainingSec,
      endAtMs: clearEndAt ? null : (endAtMs ?? this.endAtMs),
      finishedAtMs: clearFinishedAt ? null : (finishedAtMs ?? this.finishedAtMs),
      courseId: clearCourse ? null : (courseId ?? this.courseId),
      itemId: clearItem ? null : (itemId ?? this.itemId),
      slotId: clearSlot ? null : (slotId ?? this.slotId),
      title: clearTitle ? null : (title ?? this.title),
    );
  }

  Map<String, Object?> toJson() => {
        'phase': phase.name,
        'targetMinutes': targetMinutes,
        'remainingSec': remainingSec,
        'endAtMs': endAtMs,
        'finishedAtMs': finishedAtMs,
        'courseId': courseId,
        'itemId': itemId,
        'slotId': slotId,
        'title': title,
      };

  static FocusState? fromJson(Map<String, Object?> j) {
    final phaseName = j['phase'] as String?;
    final phase = FocusPhase.values.where((p) => p.name == phaseName).firstOrNull;
    if (phase == null) return null;
    final mins = ((j['targetMinutes'] as num?)?.toInt() ?? 25).clamp(5, 90);
    final rem = ((j['remainingSec'] as num?)?.toInt() ?? mins * 60).clamp(0, mins * 60);
    return FocusState(
      phase: phase,
      targetMinutes: mins,
      remainingSec: rem,
      endAtMs: (j['endAtMs'] as num?)?.toInt(),
      finishedAtMs: (j['finishedAtMs'] as num?)?.toInt(),
      courseId: (j['courseId'] as num?)?.toInt(),
      itemId: (j['itemId'] as num?)?.toInt(),
      slotId: (j['slotId'] as num?)?.toInt(),
      title: j['title'] as String?,
    );
  }
}

/// 全局持久化的番茄专注控制器：
/// - 挂载在 App 级 Riverpod Provider，切换任何页面（首页/课程/视频/笔记/计划）都不中断计时；
/// - 基于系统真实时钟 `endAtMs` 推算剩余时间并持久化到 `SharedPreferences`，退后台或重启 App 也不丢进度；
/// - 自动通过 `StudySession` / `EventReporter` 上报真实专注时长与完成事件。
class FocusController extends Notifier<FocusState> {
  static const _prefKey = 'zhixu.focus.state.v1';

  Timer? _ticker;
  StudySession? _session;
  bool _userTouched = false;
  bool _disposed = false;

  @override
  FocusState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _ticker?.cancel();
      _ticker = null;
      _session?.end();
      _session = null;
    });
    Future.microtask(_restore);
    return const FocusState();
  }

  EventReporter? _tryReporter() {
    try {
      return ref.read(eventReporterProvider);
    } catch (_) {
      return null;
    }
  }

  Future<void> _restore() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_prefKey);
      if (raw == null || _userTouched || _disposed) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final saved = FocusState.fromJson(Map<String, Object?>.from(decoded));
      if (saved == null || saved.phase == FocusPhase.idle) return;

      final now = DateTime.now().millisecondsSinceEpoch;
      if (saved.phase == FocusPhase.running && saved.endAtMs != null) {
        final left = ((saved.endAtMs! - now) / 1000).ceil();
        if (left > 0) {
          state = saved.copyWith(remainingSec: left.clamp(1, saved.totalSec));
          _beginSessionAndTicker();
        } else {
          state = saved.copyWith(
            phase: FocusPhase.finished,
            remainingSec: 0,
            clearEndAt: true,
            finishedAtMs: saved.endAtMs,
          );
          _reportFocusDone(saved);
          unawaited(_persist());
        }
      } else if (saved.phase == FocusPhase.paused && saved.remainingSec > 0) {
        state = saved;
      } else if (saved.phase == FocusPhase.finished) {
        // 超过 2 小时的已完成提示自动清理，避免残留旧横幅
        final ageMs = now - (saved.finishedAtMs ?? 0);
        if (ageMs < const Duration(hours: 2).inMilliseconds) {
          state = saved;
        } else {
          await sp.remove(_prefKey);
        }
      }
    } catch (_) {
      // 忽略损坏的本地缓存
    }
  }

  Future<void> _persist() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (state.phase == FocusPhase.idle) {
        await sp.remove(_prefKey);
      } else {
        await sp.setString(_prefKey, jsonEncode(state.toJson()));
      }
    } catch (_) {}
  }

  /// 进入专注页时按路由参数准备上下文；若当前已有进行中/暂停的专注，默认保留不打断。
  void prepare({
    int? minutes,
    int? courseId,
    int? itemId,
    int? slotId,
    String? title,
    bool force = false,
  }) {
    if (!force && state.isStarted) return;
    _userTouched = true;
    final mins = (minutes ?? state.targetMinutes).clamp(5, 90);
    if (force) {
      _ticker?.cancel();
      _ticker = null;
      _session?.end();
      _session = null;
    }
    state = FocusState(
      phase: FocusPhase.idle,
      targetMinutes: mins,
      remainingSec: mins * 60,
      courseId: courseId,
      itemId: itemId,
      slotId: slotId,
      title: title,
    );
    unawaited(_persist());
  }

  void setMinutes(int minutes) {
    if (state.isStarted) return;
    _userTouched = true;
    final mins = minutes.clamp(5, 90);
    state = state.copyWith(
      phase: FocusPhase.idle,
      targetMinutes: mins,
      remainingSec: mins * 60,
      clearEndAt: true,
      clearFinishedAt: true,
    );
    unawaited(_persist());
  }

  void startOrResume() {
    _userTouched = true;
    if (state.isRunning) return;
    final left = (state.phase == FocusPhase.finished || state.remainingSec <= 0)
        ? state.totalSec
        : state.remainingSec;
    final endAt = DateTime.now().millisecondsSinceEpoch + left * 1000;
    state = state.copyWith(
      phase: FocusPhase.running,
      remainingSec: left,
      endAtMs: endAt,
      clearFinishedAt: true,
    );
    _beginSessionAndTicker();
    unawaited(_persist());
  }

  void pause() {
    if (!state.isRunning) return;
    _userTouched = true;
    final left = _computeRemainingSec();
    _ticker?.cancel();
    _ticker = null;
    _session?.end();
    _session = null;
    if (left <= 0) {
      _complete();
      return;
    }
    state = state.copyWith(
      phase: FocusPhase.paused,
      remainingSec: left,
      clearEndAt: true,
    );
    unawaited(_persist());
  }

  void togglePlayPause() {
    if (state.isRunning) {
      hapticSelect();
      pause();
    } else {
      hapticTap();
      startOrResume();
    }
  }

  /// 提前结束当前专注，并自动上报已累计的专注时长
  void stopAndReset() {
    _userTouched = true;
    _ticker?.cancel();
    _ticker = null;
    _session?.end();
    _session = null;
    state = state.copyWith(
      phase: FocusPhase.idle,
      remainingSec: state.totalSec,
      clearEndAt: true,
      clearFinishedAt: true,
    );
    unawaited(_persist());
  }

  void restartSame() {
    _userTouched = true;
    _ticker?.cancel();
    _ticker = null;
    _session?.end();
    _session = null;
    state = state.copyWith(
      phase: FocusPhase.idle,
      remainingSec: state.totalSec,
      clearEndAt: true,
      clearFinishedAt: true,
    );
    unawaited(_persist());
  }

  void dismissFinished() {
    if (!state.isFinished) return;
    restartSame();
  }

  int _computeRemainingSec() {
    final end = state.endAtMs;
    if (end == null) return state.remainingSec;
    final diffMs = end - DateTime.now().millisecondsSinceEpoch;
    return (diffMs / 1000).ceil().clamp(0, state.totalSec);
  }

  void _beginSessionAndTicker() {
    final reporter = _tryReporter();
    if (reporter != null && _session == null) {
      _session = StudySession(
        reporter,
        courseId: state.courseId,
        itemId: state.itemId,
        slotId: state.slotId,
        source: 'focus',
      )..start();
    }
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || !state.isRunning) return;
      final left = _computeRemainingSec();
      if (left <= 0) {
        _complete();
      } else if (left != state.remainingSec) {
        state = state.copyWith(remainingSec: left);
      }
    });
  }

  void _complete() {
    _ticker?.cancel();
    _ticker = null;
    _session?.end();
    _session = null;
    final completed = state;
    _reportFocusDone(completed);
    state = state.copyWith(
      phase: FocusPhase.finished,
      remainingSec: 0,
      clearEndAt: true,
      finishedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    unawaited(_persist());
  }

  void _reportFocusDone(FocusState s) {
    final reporter = _tryReporter();
    if (reporter == null) return;
    reporter.add(
      'focus_done',
      courseId: s.courseId,
      itemId: s.itemId,
      slotId: s.slotId,
      durationSec: s.totalSec,
    );
    reporter.flush();
  }
}

final focusProvider = NotifierProvider<FocusController, FocusState>(FocusController.new);

/// 全局常驻的番茄专注悬浮状态条：在 AppShell 内展示，切到任意页面都持续跳秒并可一键暂停/返回。
class GlobalFocusBar extends ConsumerWidget {
  const GlobalFocusBar({super.key, required this.location});

  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final focus = ref.watch(focusProvider);
    if (!focus.isActive || location.startsWith('/plan/focus')) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final accent = focus.isFinished
        ? AppColors.success
        : (focus.isRunning ? AppColors.coral : AppColors.warning);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
        child: Material(
          color: isDark
              ? Color.alphaBlend(accent.withValues(alpha: 0.16), AppColors.nightSurface)
              : Color.alphaBlend(accent.withValues(alpha: 0.08), Colors.white),
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              hapticSelect();
              context.push('/plan/focus');
            },
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: isDark ? 0.36 : 0.28)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 7, 6, 6),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            focus.isFinished
                                ? Icons.check_rounded
                                : (focus.isRunning ? Icons.local_fire_department_rounded : Icons.pause_rounded),
                            size: 15,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          focus.isFinished ? '专注达成' : focus.formattedRemaining,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: accent,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            focus.isFinished
                                ? '已完成 ${focus.targetMinutes} 分钟，点此查看'
                                : (focus.title?.isNotEmpty == true
                                    ? focus.title!
                                    : (focus.isRunning ? '番茄专注进行中 · 切页不中断' : '番茄专注已暂停')),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (focus.isFinished)
                          IconButton(
                            tooltip: '关闭提示',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close_rounded, size: 17, color: cs.outline),
                            onPressed: () => ref.read(focusProvider.notifier).dismissFinished(),
                          )
                        else
                          IconButton(
                            tooltip: focus.isRunning ? '暂停专注' : '继续专注',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              focus.isRunning ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
                              size: 20,
                              color: accent,
                            ),
                            onPressed: () => ref.read(focusProvider.notifier).togglePlayPause(),
                          ),
                      ],
                    ),
                  ),
                  if (!focus.isFinished)
                    LinearProgressIndicator(
                      value: focus.progress,
                      minHeight: 2.5,
                      color: accent,
                      backgroundColor: accent.withValues(alpha: 0.12),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
