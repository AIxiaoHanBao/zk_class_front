import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_fab.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../auth/session.dart';
import 'course_forms.dart';
import 'courses_api.dart';
import 'courses_page.dart';
import 'models.dart';

class CourseDetailPage extends ConsumerWidget {
  const CourseDetailPage({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(courseDetailProvider(id));
    return async.when(
      loading: () => Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorStateView(
          message: e is ApiException && e.status == 404 ? '课程不存在或已被删除' : '$e',
          onRetry: () => ref.invalidate(courseDetailProvider(id)),
        ),
      ),
      data: (c) => _Detail(course: c),
    );
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({required this.course});

  final Course course;

  void _reload(WidgetRef ref) {
    ref.invalidate(courseDetailProvider(course.id));
    ref.invalidate(myCoursesProvider);
  }

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() action, {String? done}) async {
    try {
      await action();
      _reload(ref);
      if (done != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  /// 找到下一个未完成的在线学习课时（视频 / 教案 / 图片），用于一键继续学习
  CourseItem? _nextPlayableLesson() {
    final all = <CourseItem>[];
    for (final it in course.items) {
      if (it.kind == ItemKind.chapter) {
        all.addAll(it.children);
      } else {
        all.add(it);
      }
    }
    final playable = all.where(
      (x) => x.kind == ItemKind.video || x.kind == ItemKind.doc || x.kind == ItemKind.image,
    );
    return playable.where((x) => !x.done).firstOrNull ?? playable.firstOrNull;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    final api = ref.read(coursesApiProvider);
    final canEdit = course.editable && (me?.hasPerm('app:course:update') ?? false);
    final canUpload = me?.hasPerm('app:file:upload') ?? false;
    final canCreate = me?.hasPerm('app:course:create') ?? false;
    final mine = course.mine;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final nextLesson = _nextPlayableLesson();

    return Scaffold(
      appBar: AppBar(
        title: Text(course.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (mine != null)
            PopupMenuButton<BoardStatus>(
              tooltip: '切换学习状态',
              icon: const Icon(Icons.view_kanban_outlined),
              onSelected: (s) => _run(context, ref, () => api.setState(course.id, status: s), done: '已标记为「${s.label}」'),
              itemBuilder: (_) => [
                for (final s in BoardStatus.values)
                  CheckedPopupMenuItem(value: s, checked: mine.status == s, child: Text('标记为「${s.label}」')),
              ],
            ),
          PopupMenuButton<String>(
            tooltip: '更多操作',
            onSelected: (v) async {
              switch (v) {
                case 'edit':
                  await showCourseForm(context, ref, edit: course);
                  _reload(ref);
                case 'deadline':
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    firstDate: DateTime(now.year - 1),
                    lastDate: DateTime(now.year + 5),
                    initialDate: mine?.deadline ?? now.add(const Duration(days: 30)),
                  );
                  if (d != null && context.mounted) {
                    await _run(context, ref, () => api.setState(course.id, deadline: d), done: '目标日期已更新');
                  }
                case 'copy':
                  final c = await api.copy(course.id);
                  ref.invalidate(myCoursesProvider);
                  if (context.mounted) context.pushReplacement('/courses/${c.id}');
                case 'delete':
                  final own = course.editable;
                  final yes = await confirmAction(
                    context,
                    title: own ? '删除课程' : '移出我的课程',
                    message: own ? '课程、章节和上传的文件都会被删除，且无法恢复。' : '仅从「我的课程」中移除，你的学习记录与笔记仍会保留。',
                    confirmLabel: own ? '确认删除' : '确认移出',
                    destructive: own,
                  );
                  if (!yes || !context.mounted) return;
                  try {
                    await api.deleteOrLeave(course.id);
                    ref.invalidate(myCoursesProvider);
                    if (context.mounted) context.pop();
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
              }
            },
            itemBuilder: (_) => [
              if (canEdit) const PopupMenuItem(value: 'edit', child: Text('编辑课程信息')),
              if (mine != null) const PopupMenuItem(value: 'deadline', child: Text('设置目标完成日期')),
              if (course.isSystem && canCreate) const PopupMenuItem(value: 'copy', child: Text('复制到我的空间')),
              if (course.editable && (me?.hasPerm('app:course:delete') ?? false))
                PopupMenuItem(
                  value: 'delete',
                  child: Text('删除课程', style: TextStyle(color: cs.error)),
                ),
              if (!course.editable && mine != null) const PopupMenuItem(value: 'delete', child: Text('移出我的课程')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(courseDetailProvider(course.id).future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
          children: [
            PageContent(
              maxWidth: 920,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 课程头部信息卡 + 进度一体化呈现
                  SoftCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CourseCover(course: course, size: 68),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(course.title, style: theme.textTheme.titleLarge),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      if (course.isSystem) StatusPill('系统课程', color: cs.primary),
                                      if (course.sourceCourseId != null)
                                        StatusPill('复制自系统课', color: AppColors.aiColorOf(context)),
                                      if (course.category.isNotEmpty)
                                        StatusPill(course.category, color: cs.outline),
                                      for (final t in course.tags) StatusPill('#$t', color: cs.primary),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (course.description.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            course.description,
                            style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant, height: 1.55),
                          ),
                        ],
                        if (mine != null) ...[
                          const SizedBox(height: 16),
                          _ProgressBarSection(mine: mine),
                          const SizedBox(height: 14),
                          // 一键继续学习 + AI 洞察快捷操作栏
                          if (nextLesson != null) ...[
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: () async {
                                  hapticTap();
                                  await context.push('/courses/${course.id}/items/${nextLesson.id}');
                                  _reload(ref);
                                },
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(
                                  nextLesson.done ? '重温：${nextLesson.title}' : '继续学习：${nextLesson.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _CourseActionPill(
                                icon: Icons.insights_rounded,
                                label: '侧重点总结',
                                color: AppColors.blue,
                                onTap: () => context.push('/courses/${course.id}/focus'),
                              ),
                              _CourseActionPill(
                                icon: Icons.hub_rounded,
                                label: '知识图谱',
                                color: AppColors.aiColorOf(context),
                                onTap: () => context.push('/courses/${course.id}/focus?tab=graph'),
                              ),
                              _CourseActionPill(
                                icon: Icons.style_rounded,
                                label: '复习卡片',
                                color: AppColors.indigo,
                                onTap: () => context.push('/home/cards?course=${course.id}'),
                              ),
                              _CourseActionPill(
                                icon: Icons.event_outlined,
                                label: mine.deadline == null
                                    ? '设目标日期'
                                    : '目标 ${mine.deadline!.month}/${mine.deadline!.day}',
                                color: AppColors.warning,
                                onTap: () async {
                                  final now = DateTime.now();
                                  final d = await showDatePicker(
                                    context: context,
                                    firstDate: DateTime(now.year - 1),
                                    lastDate: DateTime(now.year + 5),
                                    initialDate: mine.deadline ?? now.add(const Duration(days: 30)),
                                  );
                                  if (d != null && context.mounted) {
                                    await _run(context, ref, () => api.setState(course.id, deadline: d), done: '目标日期已更新');
                                  }
                                },
                              ),
                            ],
                          ),
                        ] else if (canCreate) ...[
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => _run(context, ref, () => api.join(course.id), done: '已加入我的课程'),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('加入我的课程'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  try {
                                    final c = await api.copy(course.id);
                                    ref.invalidate(myCoursesProvider);
                                    if (context.mounted) context.pushReplacement('/courses/${c.id}');
                                  } catch (e) {
                                    if (context.mounted) showError(context, e);
                                  }
                                },
                                icon: const Icon(Icons.copy_all_rounded, size: 18),
                                label: const Text('复制一份'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SectionHeader(
                    icon: Icons.format_list_bulleted_rounded,
                    iconColor: cs.primary,
                    title: '课程目录',
                    subtitle: course.lessonCount > 0 ? '共 ${course.lessonCount} 个课时，点击即可开始学习' : null,
                  ),
                  const SizedBox(height: 12),
                  if (course.items.isEmpty)
                    EmptyStateView(
                      icon: Icons.video_library_outlined,
                      topPadding: 32,
                      title: '还没有课程内容',
                      message: canEdit ? '点击下方按钮创建章节或上传视频、PDF/Office 教案与笔记待办' : '这门课暂时还没有上传学习内容',
                      action: canEdit
                          ? FilledButton.tonalIcon(
                              onPressed: () async {
                                if (await showAddItemSheet(context, ref, course, canUpload: canUpload)) _reload(ref);
                              },
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('添加章节或课时'),
                            )
                          : null,
                    ),
                  for (final it in course.items)
                    if (it.kind == ItemKind.chapter)
                      _ChapterTile(
                        course: course,
                        chapter: it,
                        canEdit: canEdit,
                        canUpload: canUpload,
                        onChanged: () => _reload(ref),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SoftCard(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          radius: 16,
                          shadow: false,
                          child: _LessonTile(
                            course: course,
                            item: it,
                            canEdit: canEdit,
                            onChanged: () => _reload(ref),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: canEdit
          ? AppFab(
              onPressed: () async {
                hapticTap();
                if (await showAddItemSheet(context, ref, course, canUpload: canUpload)) _reload(ref);
              },
              icon: const Icon(Icons.add_rounded),
              label: '添加内容',
            )
          : null,
    );
  }
}

class _CourseActionPill extends StatelessWidget {
  const _CourseActionPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: color.withValues(alpha: isDark ? 0.18 : 0.10),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          hapticSelect();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressBarSection extends StatelessWidget {
  const _ProgressBarSection({required this.mine});
  final MyState mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final pct = (mine.progress * 100).round();
    final isDone = mine.status == BoardStatus.done;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.softSurfaceOf(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('学习进度', style: theme.textTheme.titleSmall),
              const SizedBox(width: 8),
              StatusPill(mine.status.label, color: isDone ? AppColors.success : cs.primary),
              const Spacer(),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDone ? AppColors.success : cs.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: mine.progress,
              minHeight: 8,
              color: isDone ? AppColors.success : cs.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChapterTile extends ConsumerWidget {
  const _ChapterTile({
    required this.course,
    required this.chapter,
    required this.canEdit,
    required this.canUpload,
    required this.onChanged,
  });

  final Course course;
  final CourseItem chapter;
  final bool canEdit;
  final bool canUpload;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (done, total) = chapter.chapterProgress;
    final scheme = Theme.of(context).colorScheme;
    final allDone = total > 0 && done == total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        padding: EdgeInsets.zero,
        radius: 18,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: true,
            tilePadding: const EdgeInsets.fromLTRB(14, 6, 12, 6),
            shape: const Border(),
            collapsedShape: const Border(),
            leading: IconBadge(
              icon: allDone ? Icons.folder_copy_rounded : Icons.folder_rounded,
              color: allDone ? AppColors.success : scheme.primary,
              boxSize: 38,
              size: 20,
              radius: 12,
            ),
            title: Text(chapter.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                total == 0 ? '暂无课时' : '已完成 $done / $total 课时',
                style: TextStyle(color: allDone ? AppColors.success : scheme.outline, fontSize: 12),
              ),
            ),
            trailing: canEdit
                ? _ItemMenu(
                    course: course,
                    item: chapter,
                    onChanged: onChanged,
                    extra: [
                      PopupMenuItem(
                        onTap: () async {
                          if (await showAddItemSheet(
                            context,
                            ref,
                            course,
                            parentId: chapter.id,
                            canUpload: canUpload,
                          )) {
                            onChanged();
                          }
                        },
                        child: const Text('在本章添加课时'),
                      ),
                    ],
                  )
                : null,
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            children: [
              if (chapter.children.isNotEmpty) const Divider(indent: 8, endIndent: 8),
              for (final it in chapter.children)
                _LessonTile(course: course, item: it, canEdit: canEdit, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

class _LessonTile extends ConsumerWidget {
  const _LessonTile({required this.course, required this.item, required this.canEdit, required this.onChanged});

  final Course course;
  final CourseItem item;
  final bool canEdit;
  final VoidCallback onChanged;

  static IconData iconOf(ItemKind k) => switch (k) {
        ItemKind.video => Icons.play_circle_filled_rounded,
        ItemKind.doc => Icons.description_rounded,
        ItemKind.image => Icons.image_rounded,
        ItemKind.link => Icons.link_rounded,
        ItemKind.text => Icons.article_rounded,
        ItemKind.chapter => Icons.folder_rounded,
      };

  static Color colorOf(ItemKind k, ColorScheme cs) => switch (k) {
        ItemKind.video => cs.primary,
        ItemKind.doc => AppColors.success,
        ItemKind.image => AppColors.warning,
        ItemKind.link => AppColors.sky,
        ItemKind.text => AppColors.indigo,
        ItemKind.chapter => cs.primary,
      };

  String? _subtitle() => switch (item.kind) {
        ItemKind.video || ItemKind.doc || ItemKind.image => item.status == 'missing'
            ? '源文件已清除，可重新上传'
            : [if (item.fileName != null) item.fileName!, if (item.fileSize != null) formatBytes(item.fileSize!)]
                .join(' · '),
        ItemKind.link => Uri.tryParse(item.url)?.host ?? item.url,
        ItemKind.text => item.content.isEmpty ? null : item.content.split('\n').first,
        ItemKind.chapter => null,
      };

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    hapticSelect();
    try {
      switch (item.kind) {
        case ItemKind.link:
          await launchUrl(Uri.parse(item.url), mode: LaunchMode.externalApplication);
        case ItemKind.text:
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(item.title),
              content: SingleChildScrollView(child: SelectableText(item.content.isEmpty ? '（没有备注）' : item.content)),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭'))],
            ),
          );
        case ItemKind.video || ItemKind.doc || ItemKind.image:
          await context.push('/courses/${course.id}/items/${item.id}');
          onChanged(); // 回来后刷新进度
        case ItemKind.chapter:
          break;
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final sub = _subtitle();
    final col = item.done ? scheme.outline : colorOf(item.kind, scheme);
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 8, right: 4),
      leading: IconBadge(
        icon: iconOf(item.kind),
        color: col,
        boxSize: 34,
        size: 18,
        radius: 10,
      ),
      title: Text(
        item.title,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          color: item.done ? scheme.outline : null,
          decoration: item.done ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: sub == null || sub.isEmpty
          ? null
          : Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: scheme.outline, fontSize: 12)),
      onTap: () => _open(context, ref),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: item.done,
            activeColor: AppColors.success,
            shape: const CircleBorder(),
            onChanged: (v) async {
              hapticTap();
              try {
                await ref.read(coursesApiProvider).setDone(course.id, item.id, v ?? false);
                onChanged();
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
          ),
          if (canEdit) _ItemMenu(course: course, item: item, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _ItemMenu extends ConsumerWidget {
  const _ItemMenu({required this.course, required this.item, required this.onChanged, this.extra = const []});

  final Course course;
  final CourseItem item;
  final VoidCallback onChanged;
  final List<PopupMenuEntry<void>> extra;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(coursesApiProvider);
    return PopupMenuButton<void>(
      icon: const Icon(Icons.more_vert_rounded, size: 20),
      itemBuilder: (_) => [
        ...extra,
        PopupMenuItem(
          onTap: () async {
            final t = await promptText(context, title: '重命名', initial: item.title);
            if (t == null) return;
            try {
              await api.updateItem(course.id, item.id, title: t);
              onChanged();
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
          child: const Text('重命名'),
        ),
        if (item.kind == ItemKind.text)
          PopupMenuItem(
            onTap: () async {
              final t = await promptText(
                context,
                title: '编辑备注',
                initial: item.content,
                multiline: true,
                required: false,
              );
              if (t == null) return;
              try {
                await api.updateItem(course.id, item.id, content: t);
                onChanged();
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
            child: const Text('编辑备注'),
          ),
        PopupMenuItem(
          onTap: () async {
            final isChapter = item.kind == ItemKind.chapter;
            final yes = await confirmAction(
              context,
              title: isChapter ? '删除章节' : '删除课时',
              message: isChapter ? '章节下的课时和文件会一起删除，不能恢复。' : '课时和它的文件会被删除，不能恢复。',
              confirmLabel: '确认删除',
              destructive: true,
            );
            if (!yes) return;
            try {
              await api.deleteItem(course.id, item.id);
              onChanged();
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
          child: Text('删除', style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ),
      ],
    );
  }
}
