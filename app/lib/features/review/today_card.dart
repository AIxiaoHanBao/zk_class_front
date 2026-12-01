import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'review_api.dart';

/// 首页「今日复习」：有卡片才显示
class TodayReviewCard extends ConsumerWidget {
  const TodayReviewCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(cardStatsProvider).value;
    if (s == null || s.total == 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final todo = s.todo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/home/review'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.sky.withValues(alpha: 0.18),
                  child: const Icon(Icons.style_rounded, color: AppColors.blue),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(todo > 0 ? '今天要复习 $todo 张卡片' : '今天的卡片复习完了', style: tt.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (s.due > 0) '到期 ${s.due}',
                          if (s.fresh > 0) '新卡 ${s.fresh}',
                          if (s.reviewedToday > 0) '今天已复习 ${s.reviewedToday} 次',
                          if (s.streak > 1) '连续 ${s.streak} 天',
                          '已记牢 ${s.learned}/${s.total}',
                        ].join(' · '),
                        style: tt.bodySmall?.copyWith(color: cs.outline),
                      ),
                    ],
                  ),
                ),
                if (todo > 0)
                  FilledButton.tonal(onPressed: () => context.push('/home/review'), child: const Text('开始'))
                else
                  Icon(Icons.check_circle_rounded, color: cs.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
