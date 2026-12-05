import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_fab.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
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
            hintText: '输入老师提供的 6 位邀请码',
            prefixIcon: Icon(Icons.vpn_key_outlined),
            counterText: '',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('立即加入')),
        ],
      ),
    );
    if (code == null || code.isEmpty || !context.mounted) return;
    try {
      final c = ClassInfo(
        await ref.read(apiClientProvider).post<Json>('/classes/join', {'code': code}),
      );
      ref.invalidate(myClassesProvider);
      if (!context.mounted) return;
      if (c.pending) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已申请加入「${c.name}」，等待老师审核')),
        );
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
                decoration: const InputDecoration(hintText: '班级名称，如「高一(3)班 数学」'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: desc,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(hintText: '班级简介（可选）'),
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('加入需要我审核'),
                value: approval,
                onChanged: (v) => setSt(() => approval = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的班级'),
        actions: [
          if (canJoin && canCreate)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                icon: const Icon(Icons.group_add_outlined, size: 18),
                label: const Text('加入班级'),
                onPressed: () => _join(context, ref),
              ),
            ),
        ],
      ),
      floatingActionButton: canCreate
          ? AppFab(
              onPressed: () {
                hapticTap();
                _create(context, ref);
              },
              icon: const Icon(Icons.add_rounded),
              label: '创建班级',
            )
          : canJoin
              ? AppFab(
                  onPressed: () {
                    hapticTap();
                    _join(context, ref);
                  },
                  icon: const Icon(Icons.group_add_rounded),
                  label: '加入班级',
                )
              : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myClassesProvider.future),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorStateView(
            message: e is ApiException ? e.message : '$e',
            onRetry: () => ref.invalidate(myClassesProvider),
          ),
          data: (list) => list.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    EmptyStateView(
                      icon: Icons.groups_outlined,
                      color: AppColors.warning,
                      title: '还没有加入任何班级',
                      message: canCreate
                          ? '创建一个教学班级，生成 6 位邀请码即可邀请学生加入，集中布置课件、群聊与批改作业'
                          : '向老师获取 6 位班级邀请码，一键加入并同步班级课程、群聊与作业提醒',
                      action: canCreate
                          ? FilledButton.icon(
                              onPressed: () => _create(context, ref),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('创建班级'),
                            )
                          : (canJoin
                              ? FilledButton.icon(
                                  onPressed: () => _join(context, ref),
                                  icon: const Icon(Icons.group_add_rounded),
                                  label: const Text('输入邀请码加入'),
                                )
                              : null),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
                  children: [
                    PageContent(
                      maxWidth: 1080,
                      child: ResponsiveCards(
                        children: [for (final c in list) _ClassCard(info: c)],
                      ),
                    ),
                  ],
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
    return SoftCard(
      padding: const EdgeInsets.all(16),
      onTap: info.pending
          ? () => ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('入班申请仍在等待老师审核')),
              )
          : () => context.push('/classes/${info.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: info.isTeacher ? Icons.co_present_rounded : Icons.groups_rounded,
                gradient: AppColors.brandGradient,
                boxSize: 50,
                size: 24,
                radius: 15,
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (info.isTeacher) StatusPill('教师', color: scheme.primary),
                        if (info.pending) const StatusPill('审核中', color: AppColors.warning),
                        if (info.archived) StatusPill('已归档', color: scheme.outline),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(Icons.people_outline_rounded, size: 14, color: scheme.outline),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            [
                              if (info.teacherName != null && !info.isTeacher) '${info.teacherName} 老师',
                              '${info.studentCount} 名学生',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.outline),
            ],
          ),
          if (info.announcement.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.softSurfaceOf(context),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  const Icon(Icons.campaign_rounded, size: 16, color: AppColors.warning),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      info.announcement,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
