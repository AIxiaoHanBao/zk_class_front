import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_fab.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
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
            tabs: [Tab(text: '我的课程'), Tab(text: '课程广场')],
          ),
        ),
        body: const TabBarView(children: [_MyCourses(), _Plaza()]),
        floatingActionButton: canCreate
            ? AppFab(
                onPressed: () {
                  hapticTap();
                  createCourse(context, ref);
                },
                icon: const Icon(Icons.add_rounded),
                label: '新建课程',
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
    final canCreate = ref.watch(sessionProvider).value?.hasPerm('app:course:create') ?? false;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(myCoursesProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorStateView(message: '$e', onRetry: () => ref.invalidate(myCoursesProvider)),
        data: (all) {
          if (all.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                EmptyStateView(
                  icon: Icons.auto_stories_outlined,
                  title: '还没有课程',
                  message: '新建一门属于自己的课程空间，或切换到「课程广场」加入系统课程',
                  action: canCreate
                      ? FilledButton.icon(
                          onPressed: () => createCourse(context, ref),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('新建我的第一门课'),
                        )
                      : null,
                ),
              ],
            );
          }
          final count = {for (final s in BoardStatus.values) s: all.where((c) => c.mine?.status == s).length};
          final list = _filter == null
              ? all.where((c) => c.mine?.status != BoardStatus.archived).toList()
              : all.where((c) => c.mine?.status == _filter).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
            children: [
              PageContent(
                maxWidth: 1080,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _chip('全部', null, all.length - count[BoardStatus.archived]!),
                          for (final s in BoardStatus.values) _chip(s.label, s, count[s]!),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (list.isEmpty)
                      EmptyStateView(
                        icon: Icons.inbox_outlined,
                        topPadding: 40,
                        title: '当前分类暂无课程',
                        message: '可以切换上方状态标签，或继续推进正在学习的课程',
                        action: _filter != null
                            ? OutlinedButton(
                                onPressed: () => setState(() => _filter = null),
                                child: const Text('查看全部课程'),
                              )
                            : null,
                      )
                    else
                      ResponsiveCards(
                        children: [for (final c in list) CourseCard(course: c)],
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, BoardStatus? s, int n) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text('$label · $n'),
          selected: _filter == s,
          onSelected: (_) {
            hapticSelect();
            setState(() => _filter = s);
          },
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
        children: [
          PageContent(
            maxWidth: 1080,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClearableSearchBar(
                  hintText: '搜索课程名称、分类或标签',
                  onSearch: (v) => setState(() => _keyword = v),
                ),
                const SizedBox(height: 14),
                ...async.when(
                  loading: () => const [
                    Padding(padding: EdgeInsets.only(top: 64), child: Center(child: CircularProgressIndicator())),
                  ],
                  error: (e, _) => [
                    ErrorStateView(message: '$e', onRetry: () => ref.invalidate(plazaProvider(_keyword))),
                  ],
                  data: (list) => list.isEmpty
                      ? [
                          EmptyStateView(
                            icon: Icons.travel_explore_rounded,
                            title: _keyword.isEmpty ? '课程广场还没有课程' : '没有找到「$_keyword」相关课程',
                            message: _keyword.isEmpty ? '管理员发布系统预设课程后会在这里展示' : '试试换一个更简短的关键词',
                          ),
                        ]
                      : [
                          ResponsiveCards(
                            children: [for (final c in list) CourseCard(course: c, showJoined: true)],
                          ),
                        ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 课程卡片：渐变封面（无封面按课程 ID 分配和谐色系首字）、标题、标签、进度条与目标日期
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
    final pct = mine == null ? 0 : (mine.progress * 100).round();

    return SoftCard(
      padding: const EdgeInsets.all(15),
      onTap: () => context.push('/courses/${course.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CourseCover(course: course, size: 60),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        course.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (showJoined && course.joined)
                      const StatusPill('已加入', color: AppColors.success)
                    else if (mine != null && !showJoined)
                      StatusPill(mine.status.label, color: _statusColor(mine.status, scheme))
                    else if (course.isSystem && !showJoined)
                      StatusPill('系统课', color: scheme.primary),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${course.lessonCount} 课时',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline, fontWeight: FontWeight.w500),
                    ),
                    if (course.isSystem && !showJoined && mine != null)
                      Text('· 系统课', style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary)),
                    if (course.category.isNotEmpty)
                      Text('· ${course.category}', style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline)),
                    for (final t in course.tags.take(2))
                      Text('#$t', style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary.withValues(alpha: 0.85))),
                  ],
                ),
                if (mine != null && !showJoined) ...[
                  const SizedBox(height: 11),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: mine.progress,
                            minHeight: 6,
                            color: mine.status == BoardStatus.done ? AppColors.success : scheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$pct%',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: mine.status == BoardStatus.done ? AppColors.success : scheme.primary,
                        ),
                      ),
                    ],
                  ),
                  if (deadline != null) ...[
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Icon(
                          overdue ? Icons.schedule_rounded : Icons.flag_outlined,
                          size: 13.5,
                          color: overdue ? scheme.error : scheme.outline,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${overdue ? '已超过目标' : '目标日期'} ${deadline.month}月${deadline.day}日',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: overdue ? scheme.error : scheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ],
                ] else if (course.description.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(
                    course.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.45),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Color _statusColor(BoardStatus s, ColorScheme scheme) => switch (s) {
      BoardStatus.inProgress => scheme.primary,
      BoardStatus.done => AppColors.success,
      BoardStatus.notStarted => scheme.outline,
      BoardStatus.archived => scheme.outline,
    };

const _coverGradients = [
  LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0E49B5), Color(0xFF33B8F5)]),
  LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A6BE3), Color(0xFF6B8BFF)]),
  LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0E7C86), Color(0xFF2CC5B4)]),
  LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B4CCA), Color(0xFF7B61FF)]),
  LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF155E95), Color(0xFF4CA8E0)]),
  LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0F7A5A), Color(0xFF36C28F)]),
];

class CourseCover extends StatelessWidget {
  const CourseCover({super.key, required this.course, this.size = 56});

  final Course course;
  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.27);
    final gradient = _coverGradients[course.id % _coverGradients.length];
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: gradient.colors.first.withValues(alpha: 0.24),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        course.title.characters.isEmpty ? '课' : course.title.characters.first,
        style: TextStyle(color: Colors.white, fontSize: size * 0.42, fontWeight: FontWeight.w700, height: 1),
      ),
    );
    final url = course.coverUrl;
    if (url == null || url.isEmpty) return fallback;
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: radius,
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
          loadingBuilder: (_, child, progress) => progress == null ? child : fallback,
        ),
      ),
    );
  }
}

/// 统一的出错提示
void showError(BuildContext context, Object e) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : '$e')));
}
