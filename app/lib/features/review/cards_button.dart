import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../auth/session.dart';
import '../courses/ai_reports.dart';
import '../courses/courses_page.dart' show showError;
import '../notes/notes_api.dart' show formatMs;
import 'cards_page.dart';
import 'review_api.dart';

/// 学习页右上角「复习卡」：AI 根据本课出题 / 自己做一张（带当前时间点）/ 看本课的卡片
class CardsButton extends ConsumerWidget {
  const CardsButton({super.key, required this.courseId, required this.itemId, this.nowMs});
  final int courseId;
  final int itemId;

  /// 视频当前播放位置（手动做卡片时记下出处）
  final int? Function()? nowMs;

  String get _gen => '/courses/$courseId/items/$itemId/flashcards/generate';

  Future<void> _generate(BuildContext context, WidgetRef ref) async {
    final api = ref.read(apiClientProvider);
    Future<AiReport?> poll() async {
      final j = await api.get<Json?>(_gen);
      return j == null ? null : AiReport(j);
    }

    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('AI 出复习题'),
        content: const Text(
          'AI 会根据这个课时的内容出 6~10 张问答卡，你标「疑问」和反复回看的地方会重点出题。'
          '扣 2 点，失败自动退回。再次生成会替换还没复习过的 AI 卡片。',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('生成')),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
    try {
      await startWithConsent(context, ref, () async => AiReport(await api.post<Json>(_gen, {})));
      if (!context.mounted) return;
      final done = await showDialog<AiReport?>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ProgressDialog(poll: poll, hint: '生成好后在首页「今日复习」或这里的「本课的卡片」查看。'),
      );
      if (!context.mounted || done == null) return;
      if (done.ready) {
        ref.invalidate(cardStatsProvider);
        final n = done.stats['cards'] as int? ?? 0;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('生成了 $n 张复习卡'),
            persist: false, // 带按钮的提示默认一直显示，会挡住复习页的评分按钮
            duration: const Duration(seconds: 5),
            action: SnackBarAction(label: '去复习', onPressed: () => context.push('/home/review?course=$courseId')),
          ),
        );
      } else if (done.status == 'failed') {
        showError(context, '生成失败：${done.error}');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final at = nowMs?.call();
    final r = await editCardDialog(context, hint: at != null ? '出处：视频 ${formatMs(at)}' : null);
    if (r == null || !context.mounted) return;
    try {
      await ref
          .read(reviewApiProvider)
          .create(courseId: courseId, itemId: itemId, front: r.$1, back: r.$2, anchorMs: at);
      ref.invalidate(cardStatsProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已加入复习卡片')));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    if (!(me?.hasPerm('app:note:edit') ?? false)) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      tooltip: '复习卡',
      icon: const Icon(Icons.style_outlined),
      onSelected: (v) => switch (v) {
        'ai' => _generate(context, ref),
        'add' => _add(context, ref),
        'list' => context.push('/home/cards?course=$courseId&item=$itemId'),
        _ => context.push('/home/review?course=$courseId'),
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'ai',
          child: ListTile(leading: Icon(Icons.auto_awesome_outlined), title: Text('AI 出复习题')),
        ),
        PopupMenuItem(
          value: 'add',
          child: ListTile(leading: Icon(Icons.add_card_outlined), title: Text('自己做一张')),
        ),
        PopupMenuItem(
          value: 'list',
          child: ListTile(leading: Icon(Icons.style_outlined), title: Text('本课的卡片')),
        ),
        PopupMenuItem(
          value: 'review',
          child: ListTile(leading: Icon(Icons.replay_rounded), title: Text('复习这门课')),
        ),
      ],
    );
  }
}
