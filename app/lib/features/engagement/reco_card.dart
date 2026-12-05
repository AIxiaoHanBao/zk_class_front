import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';

/// 首页「为你推荐」：根据学习画像推荐的课程（附推荐理由）。点「不感兴趣」以后少推类似的。
/// 只有在「我的」里打开了「接收个性化推荐」才显示。
class RecoItem {
  RecoItem(this.j);
  final Json j;
  int get pushId => j['push_id'] as int;
  int get courseId => j['course_id'] as int;
  String get title => j['title'] as String;
  String get reason => j['reason'] as String? ?? '';
  List<String> get tags => [for (final t in j['tags'] as List? ?? const []) t as String];
}

final recommendationsProvider = FutureProvider.autoDispose<List<RecoItem>>((ref) async {
  final j = await ref.watch(apiClientProvider).get<Json>('/recommendations');
  if (j['enabled'] != true) return const [];
  return [for (final x in j['items'] as List) RecoItem(x as Json)];
});

class RecommendationsCard extends ConsumerWidget {
  const RecommendationsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(recommendationsProvider).value ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final api = ref.read(apiClientProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              icon: Icons.recommend_rounded,
              iconColor: AppColors.sky,
              title: '为你推荐',
              subtitle: '基于你的学习兴趣与薄弱点智能匹配',
            ),
            const SizedBox(height: 12),
            for (int i = 0; i < items.take(3).length; i++) ...[
              _RecoTile(item: items[i], api: api, ref: ref, cs: cs, theme: theme),
              if (i + 1 < items.take(3).length) const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _RecoTile extends StatelessWidget {
  const _RecoTile({
    required this.item,
    required this.api,
    required this.ref,
    required this.cs,
    required this.theme,
  });

  final RecoItem item;
  final ApiClient api;
  final WidgetRef ref;
  final ColorScheme cs;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.softSurfaceOf(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: theme.textTheme.titleSmall),
          if (item.reason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                item.reason,
                style: TextStyle(color: cs.outline, fontSize: 12.5, height: 1.45),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final t in item.tags.take(3)) StatusPill('#$t', color: cs.primary),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () async {
                  try {
                    await api.post<Object?>('/pushes/${item.pushId}/dismiss');
                  } catch (_) {}
                  ref.invalidate(recommendationsProvider);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('好的，以后少推荐类似的')),
                    );
                  }
                },
                child: Text('不感兴趣', style: TextStyle(color: cs.outline, fontSize: 12.5)),
              ),
              const SizedBox(width: 4),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(64, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () async {
                  api.post<Object?>('/pushes/${item.pushId}/open').ignore();
                  await context.push('/courses/${item.courseId}');
                  ref.invalidate(recommendationsProvider);
                },
                child: const Text('去看看', style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
