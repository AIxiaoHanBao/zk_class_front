import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';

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
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: cs.tertiary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.recommend_rounded, size: 20, color: cs.tertiary),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      '为你推荐',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final r in items.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.title, style: theme.textTheme.titleSmall),
                      if (r.reason.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(r.reason, style: TextStyle(color: cs.outline, fontSize: 13)),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              children: [
                                for (final t in r.tags.take(3))
                                  Text('#$t', style: TextStyle(color: cs.primary, fontSize: 12)),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              try {
                                await api.post<Object?>('/pushes/${r.pushId}/dismiss');
                              } catch (_) {}
                              ref.invalidate(recommendationsProvider);
                              if (context.mounted) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(const SnackBar(content: Text('好的，以后少推荐类似的')));
                              }
                            },
                            child: Text('不感兴趣', style: TextStyle(color: cs.outline)),
                          ),
                          FilledButton.tonal(
                            onPressed: () async {
                              api.post<Object?>('/pushes/${r.pushId}/open').ignore();
                              await context.push('/courses/${r.courseId}');
                              ref.invalidate(recommendationsProvider);
                            },
                            child: const Text('去看看'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
