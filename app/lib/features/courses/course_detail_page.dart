import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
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
        body: Center(child: Text(e is ApiException && e.status == 404 ? '课程不存在或已被删除' : '$e')),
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

  Future<bool> _confirm(BuildContext context, String title, String message, {String ok = '确定'}) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    final api = ref.read(coursesApiProvider);
    final canEdit = course.editable && (me?.hasPerm('app:course:update') ?? false);
    final canUpload = me?.hasPerm('app:file:upload') ?? false;
    final canCreate = me?.hasPerm('app:course:create') ?? false;
    final mine = course.mine;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(course.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (mine != null)
            IconButton(
              tooltip: '学习分析（侧重点、知识图谱）',
              icon: const Icon(Icons.insights_outlined),
              onPressed: () => context.push('/courses/${course.id}/focus'),
            ),
          if (mine != null)
            PopupMenuButton<BoardStatus>(
              tooltip: '看板状态',
              icon: const Icon(Icons.view_kanban_outlined),
              onSelected: (s) => _run(context, ref, () => api.setState(course.id, status: s)),
              itemBuilder: (_) => [
                for (final s in BoardStatus.values)
                  CheckedPopupMenuItem(value: s, checked: mine.status == s, child: Text('标记为「${s.label}」')),
              ],
            ),
          PopupMenuButton<String>(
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
                  if (d != null && context.mounted) await _run(context, ref, () => api.setState(course.id, deadline: d));
                case 'copy':
                  final c = await api.copy(course.id);
                  ref.invalidate(myCoursesProvider);
                  if (context.mounted) context.pushReplacement('/courses/${c.id}');
                case 'delete':
                  final own = course.editable;
                  final yes = await _confirm(
                    context,
                    own ? '删除课程' : '移出我的课程',
                    own ? '课程、章节和上传的文件都会被删除，不能恢复。' : '只是从「我的课程」里移除，你的学习记录会保留。',
                    ok: own ? '删除' : '移出',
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
                const PopupMenuItem(value: 'delete', child: Text('删除课程')),
              if (!course.editable && mine != null) const PopupMenuItem(value: 'delete', child: Text('移出我的课程')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(courseDetailProvider(course.id).future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CourseCover(course: course, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    if (course.isSystem) const _Tag('系统课程'),
                    if (course.sourceCourseId != null) const _Tag('复制自系统课程'),
                    if (course.category.isNotEmpty) _Tag(course.category),
                    for (final t in course.tags) _Tag('#$t'),
                  ]),
                  if (course.description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(course.description, style: theme.textTheme.bodyMedium),
                  ],
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            if (mine != null)
              _ProgressCard(mine: mine)
            else if (canCreate)
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _run(context, ref, () => api.join(course.id), done: '已加入我的课程'),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('加入我的课程'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: () async {
                    try {
                      final c = await api.copy(course.id);
                      ref.invalidate(myCoursesProvider);
                      if (context.mounted) context.pushReplacement('/courses/${c.id}');
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    }
                  },
                  child: const Text('复制一份'),
                ),
              ]),
            const SizedBox(height: 16),
            Text('课程目录', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (course.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text(
                  canEdit ? '还没有内容，点右下角「添加」建章节或上传课件' : '这门课还没有内容',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.outline),
                ),
              ),
            for (final it in course.items)
              if (it.kind == ItemKind.chapter)
                _ChapterTile(course: course, chapter: it, canEdit: canEdit, canUpload: canUpload, onChanged: () => _reload(ref))
              else
                _LessonTile(course: course, item: it, canEdit: canEdit, onChanged: () => _reload(ref)),
          ],
        ),
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () async {
                if (await showAddItemSheet(context, ref, course, canUpload: canUpload)) _reload(ref);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('添加'),
            )
          : null,
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.mine});
  final MyState mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = mine.deadline;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('学习进度', style: theme.textTheme.titleSmall),
            const Spacer(),
            Text(mine.status.label, style: TextStyle(color: theme.colorScheme.primary)),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: mine.progress, minHeight: 8),
          ),
          const SizedBox(height: 8),
          Text(
            [
              '完成 ${(mine.progress * 100).round()}%',
              if (d != null) '目标 ${d.year}-${d.month}-${d.day}',
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
          ),
        ]),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: true,
        shape: const Border(),
        leading: Icon(Icons.folder_rounded, color: scheme.primary),
        title: Text(chapter.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(total == 0 ? '暂无课时' : '$done / $total 已完成', style: TextStyle(color: scheme.outline, fontSize: 12)),
        trailing: canEdit
            ? _ItemMenu(
                course: course,
                item: chapter,
                onChanged: onChanged,
                extra: [
                  PopupMenuItem(
                    onTap: () async {
                      if (await showAddItemSheet(context, ref, course, parentId: chapter.id, canUpload: canUpload)) onChanged();
                    },
                    child: const Text('在本章添加课时'),
                  ),
                ],
              )
            : null,
        childrenPadding: const EdgeInsets.only(left: 12),
        children: [
          for (final it in chapter.children) _LessonTile(course: course, item: it, canEdit: canEdit, onChanged: onChanged),
        ],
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
        ItemKind.video => Icons.play_circle_outline_rounded,
        ItemKind.doc => Icons.description_outlined,
        ItemKind.image => Icons.image_outlined,
        ItemKind.link => Icons.link_rounded,
        ItemKind.text => Icons.checklist_rounded,
        ItemKind.chapter => Icons.folder_rounded,
      };

  String? _subtitle() => switch (item.kind) {
        ItemKind.video || ItemKind.doc || ItemKind.image => item.status == 'missing'
            ? '源文件已清除，可重新上传'
            : [if (item.fileName != null) item.fileName!, if (item.fileSize != null) formatBytes(item.fileSize!)].join(' · '),
        ItemKind.link => Uri.tryParse(item.url)?.host ?? item.url,
        ItemKind.text => item.content.isEmpty ? null : item.content.split('\n').first,
        ItemKind.chapter => null,
      };

  Future<void> _open(BuildContext context, WidgetRef ref) async {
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
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 12, right: 4),
      leading: Icon(iconOf(item.kind), color: item.done ? scheme.outline : scheme.primary),
      title: Text(
        item.title,
        style: item.done ? TextStyle(color: scheme.outline, decoration: TextDecoration.lineThrough) : null,
      ),
      subtitle: sub == null || sub.isEmpty
          ? null
          : Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: scheme.outline, fontSize: 12)),
      onTap: () => _open(context, ref),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Checkbox(
          value: item.done,
          shape: const CircleBorder(),
          onChanged: (v) async {
            try {
              await ref.read(coursesApiProvider).setDone(course.id, item.id, v ?? false);
              onChanged();
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
        ),
        if (canEdit) _ItemMenu(course: course, item: item, onChanged: onChanged),
      ]),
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
            final yes = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(isChapter ? '删除章节' : '删除课时'),
                content: Text(isChapter ? '章节下的课时和文件会一起删除，不能恢复。' : '课时和它的文件会被删除，不能恢复。'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
                ],
              ),
            );
            if (yes != true) return;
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

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: scheme.primaryContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(fontSize: 12, color: scheme.onPrimaryContainer)),
    );
  }
}
