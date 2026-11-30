import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../auth/session.dart';
import 'course_forms.dart';
import 'courses_api.dart';
import 'models.dart';

/// 课程页：我的课程（个人看板）+ 课程广场（系统课程）
class CoursesPage extends ConsumerWidget {
  const CoursesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    final canCreate = me?.hasPerm('app:course:create') ?? false;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('课程'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            tabs: [Tab(text: '我的课程'), Tab(text: '课程广场')],
          ),
        ),
        body: const TabBarView(children: [_MyCourses(), _Plaza()]),
        floatingActionButton: canCreate
            ? FloatingActionButton.extended(
                onPressed: () => createCourse(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('新建课程'),
              )
            : null,
      ),
    );
  }
}

Future<void> createCourse(BuildContext context, WidgetRef ref) async {
  final created = await showCourseForm(context, ref);
  if (created != null && context.mounted) {
    ref.invalidate(myCoursesProvider);
    context.push('/courses/${created.id}');
  }
}

class _MyCourses extends ConsumerStatefulWidget {
  const _MyCourses();

  @override
  ConsumerState<_MyCourses> createState() => _MyCoursesState();
}

class _MyCoursesState extends ConsumerState<_MyCourses> with AutomaticKeepAliveClientMixin {
  BoardStatus? _filter;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final async = ref.watch(myCoursesProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(myCoursesProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorView(message: '$e', onRetry: () => ref.invalidate(myCoursesProvider)),
        data: (all) {
          if (all.isEmpty) {
            return _Empty(
              icon: Icons.auto_stories_outlined,
              title: '还没有课程',
              message: '新建一门自己的课程，或者去「课程广场」加入系统课程',
              action: (ref.watch(sessionProvider).value?.hasPerm('app:course:create') ?? false)
                  ? FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(minimumSize: const Size(160, 44)),
                      onPressed: () => createCourse(context, ref),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('新建课程'),
                    )
                  : null,
            );
          }
          final count = {for (final s in BoardStatus.values) s: all.where((c) => c.mine?.status == s).length};
          final list = _filter == null ? all.where((c) => c.mine?.status != BoardStatus.archived).toList()
              : all.where((c) => c.mine?.status == _filter).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _chip('全部', null, all.length - count[BoardStatus.archived]!),
                  for (final s in BoardStatus.values) _chip(s.label, s, count[s]!),
                ]),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Center(child: Text('这里没有课程', style: TextStyle(color: Theme.of(context).colorScheme.outline))),
                ),
              for (final c in list) ...[CourseCard(course: c), const SizedBox(height: 10)],
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, BoardStatus? s, int n) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text('$label $n'),
          selected: _filter == s,
          onSelected: (_) => setState(() => _filter = s),
          showCheckmark: false,
        ),
      );
}

class _Plaza extends ConsumerStatefulWidget {
  const _Plaza();

  @override
  ConsumerState<_Plaza> createState() => _PlazaState();
}

class _PlazaState extends ConsumerState<_Plaza> with AutomaticKeepAliveClientMixin {
  String _keyword = '';

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final async = ref.watch(plazaProvider(_keyword));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(plazaProvider(_keyword).future),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          SearchBar(
            hintText: '搜索课程、标签',
            leading: const Icon(Icons.search_rounded),
            elevation: const WidgetStatePropertyAll(0),
            onSubmitted: (v) => setState(() => _keyword = v.trim()),
          ),
          const SizedBox(height: 12),
          ...async.when(
            loading: () => [const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))],
            error: (e, _) => [_ErrorView(message: '$e', onRetry: () => ref.invalidate(plazaProvider(_keyword)))],
            data: (list) => list.isEmpty
                ? [
                    _Empty(
                      icon: Icons.travel_explore_rounded,
                      title: _keyword.isEmpty ? '课程广场还没有课程' : '没有找到相关课程',
                      message: _keyword.isEmpty ? '管理员发布系统课程后会出现在这里' : '换个关键词试试',
                    ),
                  ]
                : [for (final c in list) ...[CourseCard(course: c, showJoined: true), const SizedBox(height: 10)]],
          ),
        ],
      ),
    );
  }
}

/// 课程卡片：封面（没有封面用首字）、标题、标签、进度
class CourseCard extends StatelessWidget {
  const CourseCard({super.key, required this.course, this.showJoined = false});

  final Course course;
  final bool showJoined;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mine = course.mine;
    final deadline = mine?.deadline;
    final overdue = deadline != null && mine?.status != BoardStatus.done && deadline.isBefore(DateTime.now());
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/courses/${course.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CourseCover(course: course, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(course.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                  ),
                  if (course.isSystem && !showJoined) _Badge('系统', scheme.primary),
                  if (showJoined && course.joined) _Badge('已加入', scheme.primary),
                  if (mine != null && !showJoined) _Badge(mine.status.label, _statusColor(mine.status, scheme)),
                ]),
                const SizedBox(height: 4),
                Text(
                  [
                    '${course.lessonCount} 个课时',
                    if (course.category.isNotEmpty) course.category,
                    ...course.tags.take(3),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                ),
                if (mine != null && !showJoined) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(value: mine.progress, minHeight: 6),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('${(mine.progress * 100).round()}%', style: theme.textTheme.bodySmall),
                  ]),
                  if (deadline != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${overdue ? '已超过' : '目标'} ${deadline.month}月${deadline.day}日',
                      style: theme.textTheme.bodySmall?.copyWith(color: overdue ? scheme.error : scheme.outline),
                    ),
                  ],
                ] else if (course.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(course.description,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

Color _statusColor(BoardStatus s, ColorScheme scheme) => switch (s) {
      BoardStatus.inProgress => scheme.primary,
      BoardStatus.done => const Color(0xFF2E9D6A),
      BoardStatus.notStarted => scheme.outline,
      BoardStatus.archived => scheme.outline,
    };

class CourseCover extends StatelessWidget {
  const CourseCover({super.key, required this.course, this.size = 56});

  final Course course;
  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.25);
    if (course.coverUrl != null) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.network(course.coverUrl!, width: size, height: size, fit: BoxFit.cover),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: radius),
      alignment: Alignment.center,
      child: Text(
        course.title.characters.first,
        style: TextStyle(color: Colors.white, fontSize: size * 0.42, fontWeight: FontWeight.w700, height: 1),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 12, color: color)),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      shrinkWrap: true,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(32, 80, 32, 32),
      children: [
        Icon(icon, size: 56, color: theme.colorScheme.primary.withValues(alpha: 0.6)),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(message, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.outline)),
        if (action != null) ...[const SizedBox(height: 20), Center(child: action)],
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _Empty(
        icon: Icons.cloud_off_rounded,
        title: '加载失败',
        message: message,
        action: OutlinedButton(onPressed: onRetry, child: const Text('重试')),
      );
}

/// 统一的出错提示
void showError(BuildContext context, Object e) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : '$e')));
}
