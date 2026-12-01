import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../courses/courses_page.dart';
import 'plan_api.dart';

/// 排课设置：不经过 AI，直接填写约束后排课（不扣点数）。AI 排课对话解析出的约束也保存在这里，可以再改。
class PlanSettingsPage extends ConsumerStatefulWidget {
  const PlanSettingsPage({super.key});

  @override
  ConsumerState<PlanSettingsPage> createState() => _PlanSettingsPageState();
}

class _PlanSettingsPageState extends ConsumerState<PlanSettingsPage> {
  late final PlanApi _api = ref.read(planApiProvider);
  Json? _c; // 编辑中的约束（深拷贝）
  List<PlanCourse> _courses = [];
  final Map<int, Json> _courseConf = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await _api.load(dateOnly(DateTime.now()), days: 1);
      if (!mounted) return;
      setState(() {
        _c = jsonDecode(jsonEncode(d.constraints)) as Json;
        _courses = d.courses;
        for (final c in d.courses) {
          _courseConf[c.courseId] = {
            'course_id': c.courseId,
            'priority': c.priority,
            'deadline': c.deadline,
            'included': c.included,
          };
        }
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final c = _c!;
      await _api.updateConstraints({
        for (final k in [
          'weekday',
          'weekend',
          'holiday',
          'blackouts',
          'session_minutes',
          'break_minutes',
        ])
          k: c[k],
        'courses': _courseConf.values.toList(),
      });
      ref.read(planVersionProvider.notifier).bump();
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  TimeOfDay _parse(String s) =>
      TimeOfDay(hour: int.parse(s.substring(0, 2)), minute: int.parse(s.substring(3, 5)));

  Future<void> _addWindow(Json rule) async {
    final a = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 19, minute: 0),
      helpText: '从几点开始',
    );
    if (a == null || !mounted) return;
    final b = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (a.hour + 2).clamp(0, 23), minute: a.minute),
      helpText: '到几点',
    );
    if (b == null) return;
    if (b.hour * 60 + b.minute <= a.hour * 60 + a.minute) {
      if (mounted) showError(context, '结束时间要晚于开始时间');
      return;
    }
    setState(() {
      rule['windows'] = [
        ...(rule['windows'] as List? ?? const []),
        [_fmt(a), _fmt(b)],
      ]..sort((x, y) => (x as List)[0].toString().compareTo((y as List)[0].toString()));
    });
  }

  Future<void> _addBlackout() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: dateOnly(DateTime.now()),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: '特殊时期的日期',
    );
    if (range == null || !mounted) return;
    final reason = TextEditingController(text: '考试周');
    var minutes = 0.0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('${ymd(range.start)} 到 ${ymd(range.end)}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: reason,
                maxLength: 20,
                decoration: const InputDecoration(labelText: '是什么（考试周、出差、旅行…）'),
              ),
              Text(minutes == 0 ? '这几天不学' : '这几天每天最多 ${minutes.round()} 分钟'),
              Slider(
                value: minutes,
                max: 120,
                divisions: 8,
                onChanged: (v) => setLocal(() => minutes = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('添加')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() {
      _c!['blackouts'] = [
        ...(_c!['blackouts'] as List? ?? const []),
        {
          'start': ymd(range.start),
          'end': ymd(range.end),
          'reason': reason.text.trim().isEmpty ? '特殊时期' : reason.text.trim(),
          'minutes': minutes.round(),
        },
      ];
    });
  }

  Widget _section(String title, List<Widget> children, {String? hint}) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(hint, style: TextStyle(color: theme.colorScheme.outline, fontSize: 12)),
              ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }

  List<Widget> _ruleEditor(String key) {
    final rule = (_c![key] as Json?) ?? <String, dynamic>{};
    _c![key] = rule;
    final wins = (rule['windows'] as List? ?? const []);
    final minutes = ((rule['minutes'] as num?) ?? 0).toDouble().clamp(0, 480).toDouble();
    return [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final w in wins)
            InputChip(
              label: Text('${(w as List)[0]} - ${w[1]}'),
              onPressed: () async {
                // 点一下改结束时间
                final b = await showTimePicker(
                  context: context,
                  initialTime: _parse(w[1] as String),
                  helpText: '到几点',
                );
                if (b != null) setState(() => w[1] = _fmt(b));
              },
              onDeleted: () => setState(() => rule['windows'] = [...wins]..remove(w)),
            ),
          ActionChip(
            avatar: const Icon(Icons.add_rounded, size: 18),
            label: const Text('添加时间段'),
            onPressed: () => _addWindow(rule),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(minutes == 0 ? '这些天不学' : '每天最多学 ${minutes.round()} 分钟'),
      Slider(
        value: minutes,
        max: 480,
        divisions: 32,
        label: '${minutes.round()} 分钟',
        onChanged: (v) => setState(() => rule['minutes'] = v.round()),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('排课设置'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: c == null || _saving ? null : _save,
              child: Text(_saving ? '排课中…' : '保存并排课'),
            ),
          ),
        ],
      ),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                _section('平时（工作日）', _ruleEditor('weekday'), hint: '调休上班的周末也按平时安排'),
                _section('周末', _ruleEditor('weekend')),
                _section('法定节假日', [
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'rest', label: Text('不学')),
                      ButtonSegment(value: 'weekend', label: Text('同周末')),
                      ButtonSegment(value: 'custom', label: Text('自定')),
                    ],
                    selected: {((c['holiday'] as Json?)?['policy'] as String?) ?? 'rest'},
                    onSelectionChanged: (v) => setState(() {
                      c['holiday'] = {...(c['holiday'] as Json? ?? {}), 'policy': v.first};
                    }),
                  ),
                  if ((c['holiday'] as Json?)?['policy'] == 'custom') ...[
                    const SizedBox(height: 8),
                    Text(
                      '每天 ${((c['holiday'] as Json)['minutes'] as num? ?? 60).round()} 分钟（时间段同周末）',
                    ),
                    Slider(
                      value: (((c['holiday'] as Json)['minutes'] as num?) ?? 60)
                          .toDouble()
                          .clamp(0, 300)
                          .toDouble(),
                      max: 300,
                      divisions: 20,
                      onChanged: (v) =>
                          setState(() => (c['holiday'] as Json)['minutes'] = v.round()),
                    ),
                  ],
                ], hint: '元旦、春节、清明、五一、端午、中秋、国庆，自动识别调休'),
                _section('特殊时期', [
                  for (final b in (c['blackouts'] as List? ?? const []))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_busy_rounded),
                      title: Text((b as Json)['reason'] as String? ?? '特殊时期'),
                      subtitle: Text(
                        '${b['start']} 到 ${b['end']} · ${(b['minutes'] as num? ?? 0) == 0 ? '不学' : '每天 ${b['minutes']} 分钟'}',
                      ),
                      trailing: IconButton(
                        tooltip: '删除',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () =>
                            setState(() => c['blackouts'] = [...c['blackouts'] as List]..remove(b)),
                      ),
                    ),
                  TextButton.icon(
                    onPressed: _addBlackout,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('添加考试周、出差、旅行…'),
                  ),
                ]),
                _section('课程', [
                  if (_courses.isEmpty)
                    Text('还没有在学的课程', style: TextStyle(color: theme.colorScheme.outline)),
                  for (final x in _courses) _courseTile(x),
                ], hint: '「我的课程」里未开始和学习中的课；截止日期默认用课程看板里设置的'),
                _section('每次学习', [
                  Text('单次最长 ${c['session_minutes']} 分钟（更长的课时拆成几段）'),
                  Slider(
                    value: ((c['session_minutes'] as num?) ?? 45)
                        .toDouble()
                        .clamp(15, 120)
                        .toDouble(),
                    min: 15,
                    max: 120,
                    divisions: 7,
                    onChanged: (v) => setState(() => c['session_minutes'] = v.round()),
                  ),
                  Text('两段之间休息 ${c['break_minutes']} 分钟'),
                  Slider(
                    value: ((c['break_minutes'] as num?) ?? 10).toDouble().clamp(0, 30).toDouble(),
                    max: 30,
                    divisions: 6,
                    onChanged: (v) => setState(() => c['break_minutes'] = v.round()),
                  ),
                ]),
              ],
            ),
    );
  }

  Widget _courseTile(PlanCourse x) {
    final conf = _courseConf[x.courseId]!;
    final theme = Theme.of(context);
    final included = conf['included'] as bool? ?? true;
    final deadline = conf['deadline'] as String?;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(x.title, style: theme.textTheme.titleSmall),
                    Text(
                      '剩 ${x.lessonsLeft} 个课时 · 约 ${x.minutesLeft} 分钟',
                      style: TextStyle(color: theme.colorScheme.outline, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch(value: included, onChanged: (v) => setState(() => conf['included'] = v)),
            ],
          ),
          if (included)
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: const [
                    ButtonSegment(value: 1, label: Text('优先')),
                    ButtonSegment(value: 2, label: Text('普通')),
                    ButtonSegment(value: 3, label: Text('不急')),
                  ],
                  selected: {conf['priority'] as int? ?? 2},
                  onSelectionChanged: (v) => setState(() => conf['priority'] = v.first),
                ),
                InputChip(
                  avatar: const Icon(Icons.flag_outlined, size: 18),
                  label: Text(deadline == null ? '截止日期' : '$deadline 前'),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: deadline != null
                          ? DateTime.parse(deadline)
                          : DateTime.now().add(const Duration(days: 30)),
                      firstDate: dateOnly(DateTime.now()),
                      lastDate: DateTime.now().add(const Duration(days: 730)),
                    );
                    if (d != null) setState(() => conf['deadline'] = ymd(d));
                  },
                  onDeleted: deadline == null
                      ? null
                      : () => setState(() => conf['deadline'] = null),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
