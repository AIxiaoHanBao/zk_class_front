import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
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
      padding: const EdgeInsets.only(bottom: 14),
      child: SoftCard(
        padding: const EdgeInsets.all(16),
        borderColor: (todo > 0 ? AppColors.indigo : AppColors.success).withValues(alpha: 0.25),
        onTap: () => context.push('/home/review'),
        child: Row(
          children: [
            IconBadge(
              icon: todo > 0 ? Icons.style_rounded : Icons.verified_rounded,
              color: todo > 0 ? AppColors.indigo : AppColors.success,
              boxSize: 44,
              size: 22,
              radius: 14,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          todo > 0 ? '今天待复习 $todo 张卡片' : '今日卡片已全部复习完成',
                          style: tt.titleSmall?.copyWith(fontSize: 15),
                        ),
                      ),
                      if (s.streak > 1)
                        StatusPill('连续 ${s.streak} 天', color: AppColors.warning, icon: Icons.local_fire_department_rounded),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (s.due > 0) '到期 ${s.due}',
                      if (s.fresh > 0) '新卡 ${s.fresh}',
                      if (s.reviewedToday > 0) '今日已复习 ${s.reviewedToday} 次',
                      '已掌握 ${s.learned}/${s.total}',
                    ].join(' · '),
                    style: tt.bodySmall?.copyWith(color: cs.outline),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (todo > 0)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.indigo,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(64, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => context.push('/home/review'),
                child: const Text('开始'),
              )
            else
              const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 24),
          ],
        ),
      ),
    );
  }
}
