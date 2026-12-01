import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: s == null
            ? (async.hasError
                  ? Text('学习统计加载失败', style: TextStyle(color: cs.outline))
                  : const LinearProgressIndicator())
            : _content(theme, s),
      ),
    );
  }

  Widget _content(ThemeData theme, Json s) {
    final cs = theme.colorScheme;
    final days = [for (final d in s['days'] as List) d as Json];
    final maxM = math.max(30, days.fold<int>(0, (a, d) => math.max(a, d['minutes'] as int)));
    final p = (s['procrastination'] as Json?) ?? const {};
    final idx = p['index'] as int?;
    final (label, color) = idx == null
        ? ('暂无', cs.outline)
        : idx < 30
        ? ('很自律', const Color(0xFF4CAF7A))
        : idx < 60
        ? ('偶尔拖延', const Color(0xFFF2B33D))
        : ('拖延较多', cs.error);
    Widget stat(String v, String k, {Color? c}) => Expanded(
      child: Column(
        children: [
          Text(v, style: theme.textTheme.titleLarge?.copyWith(color: c)),
          Text(k, style: theme.textTheme.labelSmall?.copyWith(color: cs.outline)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('学习统计', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        Row(
          children: [
            stat('${s['week_minutes']}', '近 7 天（分钟）'),
            stat('${s['streak_days']}', '连续学习（天）'),
            stat(idx == null ? '—' : '$idx', '拖延指数 · $label', c: color),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 96,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final d in days)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if ((d['minutes'] as int) > 0)
                        Text('${d['minutes']}', style: TextStyle(fontSize: 10, color: cs.outline)),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        height: math.max(3, 60 * (d['minutes'] as int) / maxM),
                        decoration: BoxDecoration(
                          color: (d['minutes'] as int) > 0
                              ? cs.primary
                              : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      Text(
                        '周${'一二三四五六日'[DateTime.parse(d['date'] as String).weekday - 1]}',
                        style: TextStyle(fontSize: 10, color: cs.outline),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (p['planned'] != null && (p['planned'] as int) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '近 7 天计划 ${p['planned']} 段，没开始 ${p['missed']} 段'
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.bedtime_outlined),
              title: const Text('设置免打扰时段'),
              onTap: () => Navigator.pop(ctx, 'set'),
            ),
            if (q.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('关闭免打扰'),
                onTap: () => Navigator.pop(ctx, 'off'),
              ),
          ],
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
          title: const Text('学习计划提醒'),
          subtitle: const Text('计划开始后还没学时提醒；连续拖延时 AI 会发鼓励'),
          value: enabled,
          onChanged: r == null
              ? null
              : (v) => _save(() => ref.read(engagementApiProvider).updateReminders(enabled: v)),
        ),
        ListTile(
          enabled: enabled && r != null,
          leading: const Icon(Icons.bedtime_outlined),
          title: const Text('免打扰时段'),
          subtitle: Text(q.isEmpty ? '未设置' : '${q[0]} - ${q[1]}'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _editQuiet,
        ),
      ],
    );
  }
}
