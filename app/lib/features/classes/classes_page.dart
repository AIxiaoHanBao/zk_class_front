import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../auth/session.dart';
import '../courses/courses_page.dart' show showError;
import 'classes_api.dart';

/// 我的班级：学生用邀请码加入，老师创建和管理
class ClassesPage extends ConsumerWidget {
  const ClassesPage({super.key});

  Future<void> _join(BuildContext context, WidgetRef ref) async {
    final ctl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('加入班级'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          decoration: const InputDecoration(
            hintText: '输入老师给的 6 位邀请码',
            counterText: '',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: const Text('加入'),
          ),
        ],
      ),
    );
    if (code == null || code.isEmpty || !context.mounted) return;
    try {
      final c = ClassInfo(
        await ref.read(apiClientProvider).post<Json>('/classes/join', {
          'code': code,
        }),
      );
      ref.invalidate(myClassesProvider);
      if (!context.mounted) return;
      if (c.pending) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('已申请加入「${c.name}」，等老师审核')));
      } else {
        context.push('/classes/${c.id}');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController(), desc = TextEditingController();
    var approval = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('创建班级'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: '班级名称，如「高一(3)班 数学」',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: desc,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(hintText: '班级简介（可选）'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('加入需要我审核'),
                value: approval,
                onChanged: (v) => setSt(() => approval = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, name.text.trim().isNotEmpty),
              child: const Text('创建'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final c = ClassInfo(
        await ref.read(apiClientProvider).post<Json>('/classes', {
          'name': name.text.trim(),
          'description': desc.text.trim(),
          'need_approval': approval,
        }),
      );
      ref.invalidate(myClassesProvider);
      if (context.mounted) context.push('/classes/${c.id}');
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    final canCreate = me?.hasPerm('app:class:create') ?? false;
    final canJoin = me?.hasPerm('app:class:join') ?? false;
    final async = ref.watch(myClassesProvider);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的班级'),
        actions: [
          if (canJoin && canCreate)
            IconButton(
              tooltip: '加入班级',
              icon: const Icon(Icons.group_add_outlined),
              onPressed: () => _join(context, ref),
            ),
        ],
      ),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: () => _create(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('创建班级'),
            )
          : canJoin
          ? FloatingActionButton.extended(
              onPressed: () => _join(context, ref),
              icon: const Icon(Icons.group_add_rounded),
              label: const Text('加入班级'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myClassesProvider.future),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) =>
              Center(child: Text(e is ApiException ? e.message : '$e')),
          data: (list) => list.isEmpty
              ? ListView(
                  children: [
                    const SizedBox(height: 120),
                    Icon(
                      Icons.groups_outlined,
                      size: 56,
                      color: scheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      canCreate
                          ? '还没有班级，点右下角创建一个，把邀请码发给学生'
                          : '还没有加入班级\n向老师要 6 位邀请码，点右下角加入',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.outline),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [for (final c in list) _ClassCard(info: c)],
                ),
        ),
      ),
    );
  }
}

class _ClassCard extends StatelessWidget {
  const _ClassCard({required this.info});
  final ClassInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: info.pending
            ? () => ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('还在等老师审核')))
            : () => context.push('/classes/${info.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.groups_rounded, color: Colors.white),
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
                            info.name,
                            style: theme.textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (info.isTeacher) _Tag('我是老师', scheme.primary),
                        if (info.pending) _Tag('审核中', scheme.outline),
                        if (info.archived) _Tag('已归档', scheme.outline),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (info.teacherName != null && !info.isTeacher)
                          '${info.teacherName}',
                        '${info.studentCount} 名学生',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                    if (info.announcement.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '📢 ${info.announcement}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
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

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 6),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(text, style: TextStyle(fontSize: 12, color: color)),
  );
}
