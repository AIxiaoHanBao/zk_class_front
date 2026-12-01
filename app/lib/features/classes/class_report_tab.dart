import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../courses/courses_page.dart' show showError;
import 'classes_api.dart';

/// 老师看的班级学情：整体情况、每门课程的完成度（细到课时）、作业、每个学生的进度和需要关注的地方
final classReportProvider = FutureProvider.autoDispose.family<Json, int>(
  (ref, id) => ref.read(apiClientProvider).get<Json>('/classes/$id/report'),
);

String _mmss(int ms) {
  final s = ms ~/ 1000;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

String _pct(num v) => '${(v * 100).round()}%';

String _ago(String? iso) {
  if (iso == null) return '从未学习';
  final d = DateTime.now().difference(DateTime.parse(iso).toLocal());
  if (d.inHours < 24) return '今天学过';
  if (d.inDays < 2) return '昨天学过';
  return '${d.inDays} 天前学过';
}

class ClassReportTab extends ConsumerStatefulWidget {
  const ClassReportTab({super.key, required this.info});
  final ClassInfo info;

  @override
  ConsumerState<ClassReportTab> createState() => _ClassReportTabState();
}

class _ClassReportTabState extends ConsumerState<ClassReportTab> {
  bool _onlyRisk = false;

  Future<void> _nudge(List<Json> students) async {
    final ctrl = TextEditingController();
    final names = students.map((s) => s['name']).take(3).join('、');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('提醒学习'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('给 $names${students.length > 3 ? ' 等 ${students.length} 人' : ''} 发一条站内消息（每人每天最多一次）'),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLength: 200,
              maxLines: 3,
              decoration: const InputDecoration(hintText: '想说的话（可不填，用默认文字）'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('发送')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await ref.read(apiClientProvider).post<Json>('/classes/${widget.info.id}/nudge', {
        'user_ids': [for (final s in students) s['user_id']],
        'message': ctrl.text.trim(),
      });
      if (!mounted) return;
      final skipped = r['skipped'] as int;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已提醒 ${r['sent']} 人${skipped > 0 ? '，$skipped 人今天已经提醒过' : ''}')));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _studentSheet(Json s, List<Json> courses) {
    final cs = Theme.of(context).colorScheme;
    final per = (s['courses'] as Map).cast<String, num>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s['name'] as String, style: Theme.of(ctx).textTheme.titleLarge),
              Text(
                '${s['username']} · ${_ago(s['last_active'] as String?)} · 近 7 天 ${s['minutes_7d']} 分钟',
                style: TextStyle(color: cs.outline),
              ),
              const SizedBox(height: 16),
              for (final c in courses) ...[
                Text(c['title'] as String),
                const SizedBox(height: 4),
                _Bar(value: (per['${c['id']}'] ?? 0).toDouble()),
                const SizedBox(height: 12),
              ],
              Text(
                '作业：交了 ${s['submitted']} 份'
                '${(s['missing'] as int) > 0 ? '，缺交 ${s['missing']} 份' : ''}'
                '${s['avg_score'] != null ? '，平均 ${s['avg_score']} 分（百分制）' : ''}',
              ),
              if (s['procrastination'] != null) Text('拖延指数：${s['procrastination']}（0–100，越高越容易拖延）'),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _nudge([s]);
                  },
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('提醒学习'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(classReportProvider(widget.info.id));
    return report.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('加载失败：$e')),
      data: (r) {
        final o = r['overview'] as Json;
        final courses = (r['courses'] as List).cast<Json>();
        final assigns = (r['assignments'] as List).cast<Json>();
        final students = (r['students'] as List).cast<Json>()
          ..sort((a, b) {
            final ra = (a['risk'] as List).isEmpty ? 1 : 0, rb = (b['risk'] as List).isEmpty ? 1 : 0;
            return ra != rb ? ra - rb : (a['completion'] as num).compareTo(b['completion'] as num);
          });
        final risky = students.where((s) => (s['risk'] as List).isNotEmpty).toList();
        final shown = _onlyRisk ? risky : students;
        final cs = Theme.of(context).colorScheme;
        final tt = Theme.of(context).textTheme;
        return RefreshIndicator(
          onRefresh: () => ref.refresh(classReportProvider(widget.info.id).future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _Stat('学生', '${o['students']}', (o['pending'] as int) > 0 ? '${o['pending']} 人待审核' : null),
                  _Stat('近 7 天学习', '${o['active_7d']}/${o['students']} 人', '共 ${o['minutes_7d']} 分钟'),
                  _Stat('平均完成度', _pct(o['avg_completion'] as num), '${o['finished_all']} 人全部学完'),
                  _Stat(
                    '作业提交率',
                    o['submit_rate'] == null ? '—' : _pct(o['submit_rate'] as num),
                    o['avg_score'] == null ? '已截止的作业' : '平均 ${o['avg_score']} 分',
                  ),
                  _Stat('需要关注', '${o['at_risk']} 人', null, warn: (o['at_risk'] as int) > 0),
                ],
              ),
              const SizedBox(height: 20),
              Text('近 14 天学习时长', style: tt.titleMedium),
              const SizedBox(height: 8),
              _Trend(trend: (r['trend'] as List).cast<Json>()),
              const SizedBox(height: 20),
              Text('课程完成情况', style: tt.titleMedium),
              const SizedBox(height: 4),
              if (courses.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('还没有布置课程，在「课程」里添加', style: TextStyle(color: cs.outline)),
                ),
              for (final c in courses) _CourseCard(course: c, students: o['students'] as int),
              if (assigns.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text('作业', style: tt.titleMedium),
                for (final a in assigns)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(a['title'] as String),
                    subtitle: Text(
                      '提交 ${a['submitted']}/${o['students']}'
                      '${(a['late'] as int) > 0 ? ' · 迟交 ${a['late']}' : ''}'
                      ' · 已批改 ${a['graded']}'
                      '${a['avg_score'] != null ? ' · 平均 ${a['avg_score']}/${a['max_score']}' : ''}',
                    ),
                  ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Text('学生', style: tt.titleMedium),
                  const SizedBox(width: 12),
                  FilterChip(
                    label: Text('只看需要关注（${risky.length}）'),
                    selected: _onlyRisk,
                    onSelected: (v) => setState(() => _onlyRisk = v),
                  ),
                  const Spacer(),
                  if (risky.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _nudge(risky),
                      icon: const Icon(Icons.notifications_active_outlined, size: 18),
                      label: const Text('全部提醒'),
                    ),
                ],
              ),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(_onlyRisk ? '没有需要特别关注的学生' : '还没有学生加入', style: TextStyle(color: cs.outline)),
                ),
              for (final s in shown)
                InkWell(
                  onTap: () => _studentSheet(s, courses),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(s['name'] as String, style: tt.titleSmall)),
                            Text(_pct(s['completion'] as num), style: TextStyle(color: cs.primary)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _Bar(value: (s['completion'] as num).toDouble()),
                        const SizedBox(height: 4),
                        Text(
                          '${_ago(s['last_active'] as String?)} · 近 7 天 ${s['minutes_7d']} 分钟 · 作业 ${s['submitted']}/${assigns.length}',
                          style: tt.bodySmall?.copyWith(color: cs.outline),
                        ),
                        if ((s['risk'] as List).isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final x in (s['risk'] as List).cast<String>())
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: cs.errorContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(x, style: TextStyle(fontSize: 12, color: cs.onErrorContainer)),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.sub, {this.warn = false});
  final String label;
  final String value;
  final String? sub;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warn ? cs.errorContainer : cs.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: warn ? cs.onErrorContainer : cs.outline)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: warn ? cs.onErrorContainer : cs.primary),
          ),
          if (sub != null) Text(sub!, style: TextStyle(fontSize: 12, color: warn ? cs.onErrorContainer : cs.outline)),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value});
  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: LinearProgressIndicator(value: value.clamp(0, 1), minHeight: 6),
  );
}

/// 近 14 天每天的学习分钟数（柱高）和活跃人数
class _Trend extends StatelessWidget {
  const _Trend({required this.trend});
  final List<Json> trend;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxM = trend.fold<int>(1, (m, x) => (x['minutes'] as int) > m ? x['minutes'] as int : m);
    return SizedBox(
      height: 110,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final x in trend)
            Expanded(
              child: Tooltip(
                message: '${(x['date'] as String).substring(5)}：${x['minutes']} 分钟，${x['active']} 人学习',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if ((x['minutes'] as int) > 0)
                      Text('${x['minutes']}', style: TextStyle(fontSize: 9, color: cs.outline)),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      height: 4 + 70 * (x['minutes'] as int) / maxM,
                      decoration: BoxDecoration(
                        color: (x['minutes'] as int) > 0 ? cs.primary : cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text((x['date'] as String).substring(8), style: TextStyle(fontSize: 10, color: cs.outline)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.course, required this.students});
  final Json course;
  final int students;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = (course['items'] as List).cast<Json>();
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          title: Text(course['title'] as String),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 6),
              _Bar(value: (course['avg_completion'] as num).toDouble()),
              const SizedBox(height: 4),
              Text(
                '平均完成 ${_pct(course['avg_completion'] as num)} · ${course['lessons']} 个课时 · '
                '学完 ${course['finished']} 人 · 未开始 ${course['not_started']} 人',
                style: TextStyle(fontSize: 12, color: cs.outline),
              ),
            ],
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            for (final it in items) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(it['title'] as String, overflow: TextOverflow.ellipsis)),
                    if ((it['rewatch'] as int? ?? 0) > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text('回看 ${it['rewatch']}', style: TextStyle(fontSize: 12, color: cs.tertiary)),
                      ),
                    if ((it['questions'] as int) > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text('疑问 ${it['questions']}', style: TextStyle(fontSize: 12, color: cs.error)),
                      ),
                    SizedBox(width: 60, child: _Bar(value: students == 0 ? 0 : (it['done'] as int) / students)),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${it['done']}/$students',
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              if (it['hotspot'] case final Json h)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Icon(Icons.fast_rewind_rounded, size: 14, color: cs.tertiary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${_mmss(h['start_ms'] as int)}–${_mmss(h['end_ms'] as int)} 被 ${h['users']} 人反复回看，可以考虑补讲',
                          style: TextStyle(fontSize: 12, color: cs.tertiary),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
