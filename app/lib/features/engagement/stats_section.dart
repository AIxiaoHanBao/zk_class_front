import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../courses/courses_page.dart';
import 'engagement_api.dart';

/// 「我的」里的学习统计：近 7 天每天学习时长、连续学习天数、拖延指数
class StudyStatsCard extends ConsumerWidget {
  const StudyStatsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final async = ref.watch(statsProvider);
    final s = async.value;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: s == null
          ? (async.hasError
              ? Text('学习统计加载失败', style: TextStyle(color: cs.outline))
              : const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: LinearProgressIndicator(minHeight: 4),
                ))
          : _content(context, theme, s),
    );
  }

  Widget _content(BuildContext context, ThemeData theme, Json s) {
    final cs = theme.colorScheme;
    final days = [for (final d in s['days'] as List) d as Json];
    final maxM = math.max(30, days.fold<int>(0, (a, d) => math.max(a, d['minutes'] as int)));
    final p = (s['procrastination'] as Json?) ?? const {};
    final idx = p['index'] as int?;
    final (label, color) = idx == null
        ? ('暂无数据', cs.outline)
        : idx < 30
            ? ('非常自律', AppColors.success)
            : idx < 60
                ? ('偶尔拖延', AppColors.warning)
                : ('需要加油', cs.error);

    Widget statBox(String v, String k, Color accent) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
            decoration: BoxDecoration(
              color: AppColors.softSurfaceOf(context),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Text(
                  v,
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: accent),
                ),
                const SizedBox(height: 2),
                Text(
                  k,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: cs.outline),
                ),
              ],
            ),
          ),
        );

    final today = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.bar_chart_rounded,
          iconColor: cs.primary,
          title: '近 7 天学习统计',
          trailing: StatusPill(label, color: color),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            statBox('${s['week_minutes']}', '学习分钟', cs.primary),
            const SizedBox(width: 8),
            statBox('${s['streak_days']}', '连续天数', AppColors.success),
            const SizedBox(width: 8),
            statBox(idx == null ? '—' : '$idx', '拖延指数', color),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 108,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final d in days)
                Builder(
                  builder: (_) {
                    final dt = DateTime.parse(d['date'] as String);
                    final isToday = dt.year == today.year && dt.month == today.month && dt.day == today.day;
                    final m = d['minutes'] as int;
                    return Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (m > 0)
                            Text(
                              '$m',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                                color: isToday ? cs.primary : cs.outline,
                              ),
                            ),
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            height: math.max(5, 64 * m / maxM),
                            decoration: BoxDecoration(
                              gradient: m > 0
                                  ? LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: isToday
                                          ? const [AppColors.blue, AppColors.cyan]
                                          : [cs.primary.withValues(alpha: 0.72), AppColors.sky.withValues(alpha: 0.85)],
                                    )
                                  : null,
                              color: m == 0 ? AppColors.borderOf(context).withValues(alpha: 0.7) : null,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          Text(
                            isToday ? '今天' : '周${'一二三四五六日'[dt.weekday - 1]}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                              color: isToday ? cs.primary : cs.outline,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        if (p['planned'] != null && (p['planned'] as int) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '近 7 天计划 ${p['planned']} 段，未开始 ${p['missed']} 段'
              '${p['avg_delay_min'] != null ? '，平均晚开始 ${p['avg_delay_min']} 分钟' : ''}',
              style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
            ),
          ),
      ],
    );
  }
}

/// 通知设置：计划提醒开关、免打扰时段
class ReminderSettingsTiles extends ConsumerStatefulWidget {
  const ReminderSettingsTiles({super.key});

  @override
  ConsumerState<ReminderSettingsTiles> createState() => _ReminderSettingsTilesState();
}

class _ReminderSettingsTilesState extends ConsumerState<ReminderSettingsTiles> {
  Json? _r;

  @override
  void initState() {
    super.initState();
    ref.read(engagementApiProvider).reminders().then((r) {
      if (mounted) setState(() => _r = r);
    }, onError: (_) {});
  }

  Future<void> _save(Future<Json> Function() f) async {
    try {
      final r = await f();
      if (mounted) setState(() => _r = r);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  TimeOfDay _t(String s) =>
      TimeOfDay(hour: int.parse(s.substring(0, 2)), minute: int.parse(s.substring(3, 5)));
  String _f(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _editQuiet() async {
    final api = ref.read(engagementApiProvider);
    final q = (_r?['quiet'] as List?)?.cast<String>() ?? const [];
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const IconBadge(icon: Icons.bedtime_outlined, color: AppColors.indigo, boxSize: 34, size: 18),
                title: const Text('设置免打扰时段'),
                onTap: () => Navigator.pop(ctx, 'set'),
              ),
              if (q.isNotEmpty)
                ListTile(
                  leading: const IconBadge(
                    icon: Icons.notifications_active_outlined,
                    color: AppColors.success,
                    boxSize: 34,
                    size: 18,
                  ),
                  title: const Text('关闭免打扰'),
                  onTap: () => Navigator.pop(ctx, 'off'),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == 'off') return _save(() => api.updateReminders(quietOff: true));
    if (choice != 'set' || !mounted) return;
    final a = await showTimePicker(
      context: context,
      initialTime: q.isNotEmpty ? _t(q[0]) : const TimeOfDay(hour: 22, minute: 30),
      helpText: '几点开始免打扰',
    );
    if (a == null || !mounted) return;
    final b = await showTimePicker(
      context: context,
      initialTime: q.length == 2 ? _t(q[1]) : const TimeOfDay(hour: 7, minute: 30),
      helpText: '到几点结束',
    );
    if (b == null) return;
    await _save(() => api.updateReminders(quiet: [_f(a), _f(b)]));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final q = (r?['quiet'] as List?)?.cast<String>() ?? const [];
    final enabled = r?['enabled'] as bool? ?? true;
    return Column(
      children: [
        SwitchListTile(
          secondary: const IconBadge(
            icon: Icons.notifications_active_outlined,
            color: AppColors.blue,
            boxSize: 34,
            size: 18,
          ),
          title: const Text('学习计划提醒'),
          subtitle: const Text('计划开始后未学时轻提醒；连续拖延时 AI 发出温暖鼓励'),
          value: enabled,
          onChanged: r == null
              ? null
              : (v) {
                  hapticSelect();
                  _save(() => ref.read(engagementApiProvider).updateReminders(enabled: v));
                },
        ),
        const Divider(indent: 62, endIndent: 16),
        ListTile(
          enabled: enabled && r != null,
          leading: const IconBadge(icon: Icons.bedtime_outlined, color: AppColors.indigo, boxSize: 34, size: 18),
          title: const Text('免打扰时段'),
          subtitle: Text(q.isEmpty ? '未设置' : '${q[0]} - ${q[1]}'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _editQuiet,
        ),
      ],
    );
  }
}
