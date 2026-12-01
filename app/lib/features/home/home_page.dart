import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../auth/session.dart';
import '../courses/courses_api.dart';
import '../courses/courses_page.dart';
import '../courses/models.dart';
import '../plan/plan_api.dart';
import '../plan/plan_page.dart' show courseColor;

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 6) return '夜深了';
    if (h < 12) return '早上好';
    if (h < 14) return '中午好';
    if (h < 18) return '下午好';
    return '晚上好';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    if (me == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final q = me.quota;
    final total = q.granted + q.bonus;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(myCoursesProvider);
            ref.invalidate(todayPlanProvider);
            await ref.read(sessionProvider.notifier).reload();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
            children: [
              Text('${_greeting()}，${me.displayName}', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text('今天也学一点点', style: TextStyle(color: theme.colorScheme.outline)),
              const SizedBox(height: 20),
              _Card(
                icon: Icons.today_rounded,
                title: '今日计划',
                trailing: me.hasPerm('app:plan:view')
                    ? TextButton(onPressed: () => context.go('/plan'), child: const Text('全部'))
                    : null,
                child: const _TodayPlan(),
              ),
              const SizedBox(height: 12),
              _Card(
                icon: Icons.auto_awesome_rounded,
                iconColor: AppColors.cyan,
                title: '本月 AI 点数',
                trailing: Text(me.planName, style: TextStyle(color: theme.colorScheme.primary)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${q.remaining}', style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : (q.used / total).clamp(0, 1).toDouble(),
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('已用 ${q.used} / $total · ${q.period}',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
                ]),
              ),
              const SizedBox(height: 12),
              const _Card(
                icon: Icons.play_circle_outline_rounded,
                iconColor: AppColors.mark,
                title: '继续学习',
                child: _ContinueLearning(),
              ),
            ],
          ),
        ),
      ),
      // 快速笔记：先进收件箱，之后再归到课程里
      floatingActionButton: me.hasPerm('app:note:edit')
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/notes/new'),
              icon: const Icon(Icons.edit_rounded),
              label: const Text('快速笔记'),
            )
          : null,
    );
  }
}

/// 今天的学习安排：还没过去的排前面，最多 4 段
class _TodayPlan extends ConsumerWidget {
  const _TodayPlan();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outline = Theme.of(context).colorScheme.outline;
    final me = ref.watch(sessionProvider).value;
    if (!(me?.hasPerm('app:plan:view') ?? false)) {
      return Text('没有使用计划的权限', style: TextStyle(color: outline));
    }
    final async = ref.watch(todayPlanProvider);
    final d = async.value;
    if (d == null) {
      return async.hasError
          ? Text('计划加载失败，下拉刷新重试', style: TextStyle(color: outline))
          : const LinearProgressIndicator();
    }
    final slots = d.slots.where((s) => s.status != 'skipped').toList();
    if (slots.isEmpty) {
      return Text(
        d.planned ? '今天没有安排，休息一下 🌿' : '还没有学习计划。去「计划」让 AI 按你的空闲时间排课。',
        style: TextStyle(color: outline),
      );
    }
    final left = slots.where((s) => s.status == 'planned' || s.status == 'missed').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          left == 0 ? '今天的 ${slots.length} 段都完成了，真棒！' : '今天 ${slots.length} 段，还剩 $left 段',
          style: TextStyle(color: outline, fontSize: 13),
        ),
        for (final s in slots.take(4))
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Container(
              width: 4,
              height: 32,
              decoration: BoxDecoration(color: courseColor(s.courseId), borderRadius: BorderRadius.circular(2)),
            ),
            title: Text(
              s.lessonTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                decoration: s.status == 'done' ? TextDecoration.lineThrough : null,
                color: s.status == 'done' ? outline : null,
              ),
            ),
            subtitle: Text('${hm(s.start)} - ${hm(s.end)} · ${s.courseTitle}', maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: s.itemId != null && s.status != 'done'
                ? const Icon(Icons.play_circle_outline_rounded)
                : (s.status == 'done' ? const Icon(Icons.check_circle_rounded, color: Color(0xFF4CAF7A)) : null),
            onTap: s.itemId == null ? null : () => context.push('/courses/${s.courseId}/items/${s.itemId}'),
          ),
      ],
    );
  }
}

/// 最近学习、还没学完的课程（最多 3 门）
class _ContinueLearning extends ConsumerWidget {
  const _ContinueLearning();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outline = Theme.of(context).colorScheme.outline;
    final async = ref.watch(myCoursesProvider);
    final list = (async.value ?? const <Course>[])
        .where((c) => c.mine != null && c.mine!.status != BoardStatus.done && c.mine!.status != BoardStatus.archived)
        .take(3)
        .toList();
    if (async.isLoading && list.isEmpty) return const LinearProgressIndicator();
    if (list.isEmpty) {
      return Text('还没有在学的课程。去「课程」新建或加入一门吧。', style: TextStyle(color: outline));
    }
    return Column(children: [
      for (final c in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CourseCover(course: c, size: 40),
          title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${c.mine!.status.label} · 完成 ${(c.mine!.progress * 100).round()}%',
              style: TextStyle(color: outline, fontSize: 12)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.push('/courses/${c.id}'),
        ),
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.title, required this.child, this.iconColor, this.trailing});

  final IconData icon;
  final Color? iconColor;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (iconColor ?? scheme.primary).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: iconColor ?? scheme.primary),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
            ?trailing,
          ]),
          const SizedBox(height: 14),
          child,
        ]),
      ),
    );
  }
}
