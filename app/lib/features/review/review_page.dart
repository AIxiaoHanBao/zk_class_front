import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../courses/courses_page.dart' show showError;
import 'review_api.dart';

/// 今日复习：先看问题，想一想再翻面，按记得的程度打分，系统安排下次复习时间。
class ReviewPage extends ConsumerStatefulWidget {
  const ReviewPage({super.key, this.courseId});
  final int? courseId;

  @override
  ConsumerState<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<ReviewPage> {
  List<Flashcard>? _cards;
  CardStats? _stats;
  int _i = 0;
  int _done = 0;
  int _forgot = 0;
  bool _flipped = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar(); // 别让上一页的提示挡住评分按钮
    });
    _load();
  }

  Future<void> _load() async {
    try {
      final (cards, stats) = await ref.read(reviewApiProvider).queue(courseId: widget.courseId);
      if (mounted) {
        setState(() {
          _cards = cards;
          _stats = stats;
          _i = 0;
          _flipped = false;
        });
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _flip() {
    if (_flipped) return;
    hapticSelect();
    setState(() => _flipped = true);
  }

  Future<void> _rate(int rating) async {
    final cards = _cards!;
    final c = cards[_i];
    hapticTap();
    setState(() => _busy = true);
    try {
      await ref.read(reviewApiProvider).rate(c.id, rating);
      setState(() {
        _done++;
        if (rating == 1) {
          _forgot++;
          cards.add(c); // 忘了的这一轮最后再来一遍
        }
        _i++;
        _flipped = false;
      });
      ref.invalidate(cardStatsProvider);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = _cards;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('今日复习'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              icon: const Icon(Icons.style_outlined, size: 18),
              label: const Text('管理卡片'),
              onPressed: () =>
                  context.push('/home/cards${widget.courseId != null ? '?course=${widget.courseId}' : ''}'),
            ),
          ),
        ],
      ),
      body: cards == null
          ? const Center(child: CircularProgressIndicator())
          : _i >= cards.length
              ? _Finished(done: _done, forgot: _forgot, stats: _stats, onAgain: _load)
              : SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 顶部进度条与序号胶囊
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: (_i + (_flipped ? 0.5 : 0)) / cards.length,
                                      minHeight: 7,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                StatusPill(
                                  '${_i + 1} / ${cards.length}',
                                  color: cs.primary,
                                ),
                                if (cards[_i].isNew) ...[
                                  const SizedBox(width: 6),
                                  const StatusPill('新卡', color: AppColors.indigo),
                                ],
                              ],
                            ),
                            const SizedBox(height: 16),
                            // 闪卡主体（丝滑翻面过渡）
                            Expanded(
                              child: SoftCard(
                                radius: 24,
                                padding: EdgeInsets.zero,
                                borderColor: _flipped
                                    ? cs.primary.withValues(alpha: isDark ? 0.45 : 0.30)
                                    : AppColors.borderOf(context),
                                onTap: _flipped ? null : _flip,
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          StatusPill(
                                            _flipped ? '问题与解析' : '先想一想',
                                            color: _flipped ? AppColors.success : cs.primary,
                                            icon: _flipped ? Icons.lightbulb_outline_rounded : Icons.help_outline_rounded,
                                          ),
                                          if (cards[_i].itemTitle != null) ...[
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                cards[_i].itemTitle!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.right,
                                                style: tt.bodySmall?.copyWith(color: cs.outline),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 20),
                                      Text(
                                        cards[_i].front,
                                        style: tt.titleLarge?.copyWith(height: 1.45),
                                      ),
                                      AnimatedSwitcher(
                                        duration: const Duration(milliseconds: 240),
                                        switchInCurve: Curves.easeOutCubic,
                                        child: _flipped
                                            ? Column(
                                                key: ValueKey('back-${cards[_i].id}-$_i'),
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  const Padding(
                                                    padding: EdgeInsets.symmetric(vertical: 22),
                                                    child: Divider(),
                                                  ),
                                                  const StatusPill(
                                                    '参考答案',
                                                    color: AppColors.indigo,
                                                    icon: Icons.auto_awesome_rounded,
                                                  ),
                                                  const SizedBox(height: 12),
                                                  SelectableText(
                                                    cards[_i].back,
                                                    style: tt.bodyLarge?.copyWith(height: 1.7),
                                                  ),
                                                  if (cards[_i].route != null) ...[
                                                    const SizedBox(height: 18),
                                                    OutlinedButton.icon(
                                                      style: OutlinedButton.styleFrom(
                                                        minimumSize: const Size(64, 40),
                                                      ),
                                                      onPressed: () => context.push(cards[_i].route!),
                                                      icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                                                      label: Text(
                                                        '回到原课时${cards[_i].anchorLabel != null ? ' · ${cards[_i].anchorLabel}' : ''}',
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              )
                                            : Padding(
                                                key: const ValueKey('hint'),
                                                padding: const EdgeInsets.only(top: 56),
                                                child: Center(
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                                    decoration: BoxDecoration(
                                                      color: AppColors.softSurfaceOf(context),
                                                      borderRadius: BorderRadius.circular(999),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.touch_app_rounded, size: 16, color: cs.outline),
                                                        const SizedBox(width: 6),
                                                        Text(
                                                          '轻点卡片或下方按钮查看答案',
                                                          style: tt.bodySmall?.copyWith(color: cs.outline),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (!_flipped)
                              SizedBox(
                                height: 52,
                                child: FilledButton.icon(
                                  onPressed: _flip,
                                  icon: const Icon(Icons.visibility_rounded),
                                  label: const Text('显示答案'),
                                ),
                              )
                            else
                              Row(
                                children: [
                                  for (final (r, label, color) in [
                                    (1, '忘了', AppColors.danger),
                                    (2, '模糊', AppColors.warning),
                                    (3, '记得', cs.primary),
                                    (4, '很简单', AppColors.success),
                                  ])
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        child: Material(
                                          color: color.withValues(alpha: isDark ? 0.22 : 0.12),
                                          borderRadius: BorderRadius.circular(14),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            onTap: _busy ? null : () => _rate(r),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(vertical: 11),
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(14),
                                                border: Border.all(color: color.withValues(alpha: 0.28)),
                                              ),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    label,
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.w700,
                                                      color: color,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    intervalLabel(cards[_i].previewDays(r)),
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: color.withValues(alpha: 0.85),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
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

class _Finished extends StatelessWidget {
  const _Finished({required this.done, required this.forgot, required this.stats, required this.onAgain});
  final int done;
  final int forgot;
  final CardStats? stats;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return EmptyStateView(
      icon: done > 0 ? Icons.celebration_rounded : Icons.check_circle_outline_rounded,
      color: done > 0 ? AppColors.success : Theme.of(context).colorScheme.primary,
      title: done > 0 ? '今日复习圆满完成！' : '暂时没有待复习卡片',
      message: done > 0
          ? '本轮共复习 $done 次${forgot > 0 ? '，其中 $forgot 次已安排更早重现加深记忆' : '，记忆掌握非常扎实'}'
          : '在任意课时学习页点击「复习卡」，即可让 AI 根据内容出题或手动制卡',
      action: s != null && s.todo > 0
          ? FilledButton.icon(
              onPressed: onAgain,
              icon: const Icon(Icons.replay_rounded),
              label: Text('继续复习剩余 ${s.todo} 张'),
            )
          : FilledButton.tonalIcon(
              onPressed: () => context.pop(),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('返回'),
            ),
    );
  }
}
