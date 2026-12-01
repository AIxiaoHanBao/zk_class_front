import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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

  Future<void> _rate(int rating) async {
    final cards = _cards!;
    final c = cards[_i];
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('今日复习'),
        actions: [
          IconButton(
            tooltip: '管理卡片',
            icon: const Icon(Icons.style_outlined),
            onPressed: () => context.push('/home/cards${widget.courseId != null ? '?course=${widget.courseId}' : ''}'),
          ),
        ],
      ),
      body: cards == null
          ? const Center(child: CircularProgressIndicator())
          : _i >= cards.length
          ? _Finished(done: _done, forgot: _forgot, stats: _stats, onAgain: _load)
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LinearProgressIndicator(value: _i / cards.length, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(height: 6),
                      Text(
                        '${_i + 1} / ${cards.length}${cards[_i].isNew ? ' · 新卡' : ''}',
                        style: tt.bodySmall?.copyWith(color: cs.outline),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _flipped = true),
                          child: Card(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (cards[_i].itemTitle != null)
                                    Text(cards[_i].itemTitle!, style: tt.bodySmall?.copyWith(color: cs.outline)),
                                  const SizedBox(height: 8),
                                  Text(cards[_i].front, style: tt.titleLarge),
                                  if (_flipped) ...[
                                    const Divider(height: 40),
                                    SelectableText(cards[_i].back, style: tt.bodyLarge?.copyWith(height: 1.6)),
                                    if (cards[_i].route != null) ...[
                                      const SizedBox(height: 16),
                                      TextButton.icon(
                                        onPressed: () => context.push(cards[_i].route!),
                                        icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                                        label: Text(
                                          '回到课时${cards[_i].anchorLabel != null ? ' ${cards[_i].anchorLabel}' : ''}',
                                        ),
                                      ),
                                    ],
                                  ] else ...[
                                    const SizedBox(height: 40),
                                    Text('先想一想，再点卡片看答案', style: tt.bodyMedium?.copyWith(color: cs.outline)),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (!_flipped)
                        FilledButton(onPressed: () => setState(() => _flipped = true), child: const Text('显示答案'))
                      else
                        Row(
                          children: [
                            for (final (r, label, color) in [
                              (1, '忘了', cs.error),
                              (2, '模糊', cs.tertiary),
                              (3, '记得', cs.primary),
                              (4, '很简单', Colors.green.shade600),
                            ])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      foregroundColor: color,
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                    ),
                                    onPressed: _busy ? null : () => _rate(r),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(label),
                                        Text(
                                          intervalLabel(cards[_i].previewDays(r)),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ],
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
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              done > 0 ? Icons.celebration_rounded : Icons.check_circle_outline_rounded,
              size: 56,
              color: cs.primary,
            ),
            const SizedBox(height: 12),
            Text(done > 0 ? '今天的复习完成了' : '现在没有要复习的卡片', style: tt.titleLarge),
            const SizedBox(height: 8),
            Text(
              done > 0
                  ? '复习了 $done 次${forgot > 0 ? '，其中 $forgot 次没记住，系统会安排它们更早再出现' : ''}'
                  : '在学习页点「复习卡」，可以让 AI 根据课时内容出题，或者自己做卡片',
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.outline),
            ),
            if (stats != null && stats!.total > 0) ...[
              const SizedBox(height: 16),
              Text('共 ${stats!.total} 张卡片，已记牢 ${stats!.learned} 张'),
            ],
            const SizedBox(height: 20),
            OutlinedButton(onPressed: onAgain, child: const Text('刷新')),
          ],
        ),
      ),
    );
  }
}
