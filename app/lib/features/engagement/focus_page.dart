import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../plan/plan_api.dart';
import 'engagement_api.dart';

/// 专注 / 番茄钟（§2.8）：倒计时学习，时长自动记录。
/// 适合不在 App 里学的内容（看课本、做习题）；从提醒「只学 10 分钟」进来时带上课时信息。
class FocusPage extends ConsumerStatefulWidget {
  const FocusPage({
    super.key,
    this.minutes = 25,
    this.courseId,
    this.itemId,
    this.slotId,
    this.title,
  });
  final int minutes;
  final int? courseId;
  final int? itemId;
  final int? slotId;
  final String? title;

  @override
  ConsumerState<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends ConsumerState<FocusPage> {
  late int _minutes = widget.minutes.clamp(5, 90);
  late final EventReporter _reporter = ref.read(eventReporterProvider);
  late final PlanApi _plan = ref.read(planApiProvider);
  StudySession? _session;
  Timer? _timer;
  Duration _left = Duration.zero;
  bool _running = false;
  bool _finished = false;

  Duration get _total => Duration(minutes: _minutes);
  bool get _started => _session != null;

  @override
  void initState() {
    super.initState();
    _left = _total;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _session?.end(); // 中途离开：按实际学的时长记
    super.dispose();
  }

  void _start() {
    _session ??= StudySession(
      _reporter,
      courseId: widget.courseId,
      itemId: widget.itemId,
      slotId: widget.slotId,
      source: 'focus',
    )..start();
    _running = true;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _left -= const Duration(seconds: 1));
      if (_left <= Duration.zero) _complete();
    });
    setState(() {});
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _running = false);
  }

  void _complete() {
    _timer?.cancel();
    _session?.end();
    _session = null;
    _reporter.add(
      'focus_done',
      courseId: widget.courseId,
      itemId: widget.itemId,
      slotId: widget.slotId,
      durationSec: _total.inSeconds,
    );
    _reporter.flush();
    setState(() {
      _running = false;
      _finished = true;
      _left = Duration.zero;
    });
  }

  Future<void> _stop() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('提前结束？'),
        content: Text('已经专注了 ${(_total - _left).inMinutes} 分钟，会按实际时长记录。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('继续专注')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('结束')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _timer?.cancel();
    _session?.end();
    _session = null;
    context.pop();
  }

  Future<void> _markSlotDone() async {
    try {
      await _plan.updateSlot(widget.slotId!, status: 'done');
      ref.read(planVersionProvider.notifier).bump();
      if (mounted) context.pop();
    } catch (_) {
      if (mounted) context.pop();
    }
  }

  String _fmt(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final progress = _total.inSeconds == 0 ? 0.0 : 1 - _left.inSeconds / _total.inSeconds;
    final hasLesson = widget.courseId != null && widget.itemId != null;
    return PopScope(
      canPop: !_started || _finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _stop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('专注')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.title != null) ...[
                    Text(
                      widget.title!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    _finished
                        ? '完成了 $_minutes 分钟专注，真棒！'
                        : (_started ? '保持专注，切到其他应用的时间不计入学习时长' : '选好时长，开始专注'),
                    style: TextStyle(color: cs.outline),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: _finished ? 1 : math.max(0.001, progress),
                            strokeWidth: 12,
                            strokeCap: StrokeCap.round,
                            backgroundColor: cs.surfaceContainerHighest,
                            color: _finished ? const Color(0xFF4CAF7A) : cs.primary,
                          ),
                        ),
                        _finished
                            ? const Icon(Icons.check_rounded, size: 96, color: Color(0xFF4CAF7A))
                            : Text(
                                _fmt(_left),
                                style: theme.textTheme.displayMedium?.copyWith(
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (!_started && !_finished)
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final m in const [10, 25, 45, 60])
                          ChoiceChip(
                            label: Text('$m 分钟'),
                            selected: _minutes == m,
                            onSelected: (_) => setState(() {
                              _minutes = m;
                              _left = _total;
                            }),
                          ),
                      ],
                    ),
                  const SizedBox(height: 20),
                  if (_finished) ...[
                    if (widget.slotId != null)
                      FilledButton.icon(
                        onPressed: _markSlotDone,
                        icon: const Icon(Icons.task_alt_rounded),
                        label: const Text('这段计划完成了'),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => setState(() {
                        _finished = false;
                        _left = _total;
                      }),
                      child: const Text('再来一轮'),
                    ),
                  ] else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_started) ...[
                          OutlinedButton(onPressed: _stop, child: const Text('结束')),
                          const SizedBox(width: 12),
                        ],
                        FilledButton.icon(
                          onPressed: _running ? _pause : _start,
                          icon: Icon(_running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                          label: Text(_running ? '暂停' : (_started ? '继续' : '开始专注')),
                        ),
                      ],
                    ),
                  if (hasLesson && !_started) ...[
                    const SizedBox(height: 24),
                    TextButton.icon(
                      onPressed: () => context.pushReplacement(
                        '/courses/${widget.courseId}/items/${widget.itemId}',
                      ),
                      icon: const Icon(Icons.play_circle_outline_rounded),
                      label: const Text('直接打开课时学习'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
