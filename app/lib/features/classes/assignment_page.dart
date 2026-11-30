import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/markdown.dart';
import '../courses/courses_api.dart';
import '../courses/courses_page.dart' show showError;
import '../courses/models.dart' show formatBytes;
import 'class_detail_page.dart' show dueText;
import 'classes_api.dart';

/// 布置作业：标题、要求（Markdown）、附件、截止时间、是否允许补交、满分
Future<bool> showAssignmentForm(
  BuildContext context,
  WidgetRef ref,
  int classId,
) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useRootNavigator: true,
    builder: (_) => _AssignmentForm(classId: classId),
  );
  return saved == true;
}

class _AssignmentForm extends ConsumerStatefulWidget {
  const _AssignmentForm({required this.classId});
  final int classId;

  @override
  ConsumerState<_AssignmentForm> createState() => _AssignmentFormState();
}

class _AssignmentFormState extends ConsumerState<_AssignmentForm> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  DateTime? _due = DateTime.now()
      .add(const Duration(days: 7))
      .copyWith(hour: 22, minute: 0);
  bool _allowLate = false;
  final _files = <(int, String)>[];
  bool _busy = false;

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 1),
      initialDate: _due ?? now,
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_due ?? now),
    );
    if (t == null) return;
    setState(() => _due = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _attach() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: uploadExtensions,
    );
    if (files.isEmpty) return;
    setState(() => _busy = true);
    try {
      for (final f in files) {
        _files.add((await ref.read(coursesApiProvider).upload(f), f.name));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post<Json>(
        '/classes/${widget.classId}/assignments',
        {
          'title': _title.text.trim(),
          'content_md': _content.text,
          'file_ids': [for (final f in _files) f.$1],
          'due_at': _due?.toUtc().toIso8601String(),
          'allow_late': _allowLate,
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('布置作业', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              autofocus: true,
              decoration: const InputDecoration(hintText: '作业标题，如「习题 2-2」'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _content,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(hintText: '作业要求（支持 Markdown）'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.event_rounded, size: 18),
                  label: Text(_due == null ? '不限截止时间' : '截止 ${dueText(_due!)}'),
                  onPressed: _pickDue,
                ),
                if (_due != null)
                  ActionChip(
                    label: const Text('不限时间'),
                    onPressed: () => setState(() => _due = null),
                  ),
                FilterChip(
                  label: const Text('截止后允许补交'),
                  selected: _allowLate,
                  onSelected: (v) => setState(() => _allowLate = v),
                ),
                ActionChip(
                  avatar: const Icon(Icons.attach_file_rounded, size: 18),
                  label: const Text('添加附件'),
                  onPressed: _busy ? null : _attach,
                ),
                for (final f in _files)
                  InputChip(
                    label: Text(f.$2),
                    onDeleted: () => setState(() => _files.remove(f)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? '请稍等…' : '布置'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 作业详情：学生提交 / 修改；老师看提交情况、批改
class AssignmentPage extends ConsumerWidget {
  const AssignmentPage({
    super.key,
    required this.classId,
    required this.assignmentId,
  });
  final int classId;
  final int assignmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (classId, assignmentId);
    final cls = ref.watch(classProvider(classId)).value;
    return ref
        .watch(assignmentProvider(key))
        .when(
          loading: () => Scaffold(
            appBar: AppBar(),
            body: const Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Scaffold(
            appBar: AppBar(),
            body: Center(child: Text(e is ApiException ? e.message : '$e')),
          ),
          data: (a) {
            final theme = Theme.of(context);
            return Scaffold(
              appBar: AppBar(title: Text(a.title)),
              body: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 60),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(
                        label: Text(
                          a.dueAt == null ? '不限时间' : '截止 ${dueText(a.dueAt!)}',
                        ),
                      ),
                      if (a.allowLate) const Chip(label: Text('允许补交')),
                      Chip(label: Text('满分 ${a.maxScore}')),
                      if (a.state != 'open')
                        Chip(
                          label: Text(
                            a.state == 'closed' ? '已截止' : '已截止 · 可补交',
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (a.content.isNotEmpty) AppMarkdown(data: a.content),
                  if (a.files.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _Files(files: a.files),
                  ],
                  const Divider(height: 32),
                  if (cls?.isTeacher ?? false)
                    _Submissions(classId: classId, a: a)
                  else
                    _MySubmission(
                      classId: classId,
                      a: a,
                      onSaved: () => ref.invalidate(assignmentProvider(key)),
                    ),
                  const SizedBox(height: 8),
                  Text(' ', style: theme.textTheme.bodySmall),
                ],
              ),
            );
          },
        );
  }
}

class _Files extends StatelessWidget {
  const _Files({required this.files});
  final List<ChatFile> files;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final f in files)
        ActionChip(
          avatar: const Icon(Icons.attach_file_rounded, size: 16),
          label: Text('${f.filename} · ${formatBytes(f.size)}'),
          onPressed: () =>
              launchUrl(Uri.parse(f.url), mode: LaunchMode.externalApplication),
        ),
    ],
  );
}

class _MySubmission extends ConsumerStatefulWidget {
  const _MySubmission({
    required this.classId,
    required this.a,
    required this.onSaved,
  });
  final int classId;
  final Assignment a;
  final VoidCallback onSaved;

  @override
  ConsumerState<_MySubmission> createState() => _MySubmissionState();
}

class _MySubmissionState extends ConsumerState<_MySubmission> {
  late final _text = TextEditingController(text: widget.a.mine?.content);
  late final _files = <(int, String)>[
    for (final f in widget.a.mine?.files ?? const <ChatFile>[])
      (f.j['id'] as int, f.filename),
  ];
  bool _editing = false;
  bool _busy = false;

  Future<void> _attach() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: uploadExtensions,
    );
    if (files.isEmpty) return;
    setState(() => _busy = true);
    try {
      for (final f in files) {
        _files.add((await ref.read(coursesApiProvider).upload(f), f.name));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).put<Json>(
        '/classes/${widget.classId}/assignments/${widget.a.id}/submission',
        {
          'content_md': _text.text,
          'file_ids': [for (final f in _files) f.$1],
        },
      );
      setState(() => _editing = false);
      widget.onSaved();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已提交')));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.a.mine;
    final graded = s?.score != null;
    final canSubmit = !graded && widget.a.state != 'closed';
    final showEditor = canSubmit && (s == null || _editing);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('我的作业', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (graded)
          Card(
            color: const Color(0xFF2E9D6A).withValues(alpha: 0.1),
            child: ListTile(
              leading: const Icon(
                Icons.grading_rounded,
                color: Color(0xFF2E9D6A),
              ),
              title: Text('${s!.score} / ${widget.a.maxScore} 分'),
              subtitle: s.feedback.isEmpty ? null : Text('老师评语：${s.feedback}'),
            ),
          ),
        if (s != null && !showEditor) ...[
          Text(
            '提交于 ${dueText(s.submittedAt!)}${s.late ? '（迟交）' : ''}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          const SizedBox(height: 8),
          if (s.content.isNotEmpty) AppMarkdown(data: s.content),
          if (s.files.isNotEmpty) ...[
            const SizedBox(height: 8),
            _Files(files: s.files),
          ],
          if (canSubmit) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() => _editing = true),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('修改'),
            ),
          ],
        ],
        if (s == null && !canSubmit)
          Text('作业已截止，没有提交', style: TextStyle(color: theme.colorScheme.error)),
        if (showEditor) ...[
          if (widget.a.state == 'late_ok')
            Text(
              '已过截止时间，现在提交会记为迟交',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          TextField(
            controller: _text,
            minLines: 5,
            maxLines: 15,
            decoration: const InputDecoration(
              hintText: '写下你的作业（支持 Markdown），也可以上传图片或文件',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.attach_file_rounded, size: 18),
                label: const Text('上传图片 / 文件'),
                onPressed: _busy ? null : _attach,
              ),
              for (final f in _files)
                InputChip(
                  label: Text(f.$2),
                  onDeleted: () => setState(() => _files.remove(f)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? '请稍等…' : (s == null ? '提交作业' : '保存修改')),
          ),
        ],
      ],
    );
  }
}

final _submissionsProvider = FutureProvider.autoDispose
    .family<List<Json>, (int, int)>((ref, k) async {
      return [
        for (final x
            in await ref
                .watch(apiClientProvider)
                .get<List<dynamic>>(
                  '/classes/${k.$1}/assignments/${k.$2}/submissions',
                ))
          x as Json,
      ];
    });

class _Submissions extends ConsumerWidget {
  const _Submissions({required this.classId, required this.a});
  final int classId;
  final Assignment a;

  Future<void> _grade(
    BuildContext context,
    WidgetRef ref,
    String name,
    Submission s,
  ) async {
    final score = TextEditingController(text: s.score?.toString());
    final fb = TextEditingController(text: s.feedback);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('批改 · $name'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (s.content.isNotEmpty) AppMarkdown(data: s.content),
                if (s.files.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _Files(files: s.files),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: score,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(hintText: '分数（满分 ${a.maxScore}）'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: fb,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(hintText: '评语（可选）'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    final value = int.tryParse(score.text.trim());
    if (ok != true || value == null) return;
    try {
      await ref.read(apiClientProvider).post<Json>(
        '/classes/$classId/assignments/${a.id}/submissions/${s.id}/grade',
        {'score': value, 'feedback': fb.text.trim()},
      );
      ref.invalidate(_submissionsProvider((classId, a.id)));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return ref
        .watch(_submissionsProvider((classId, a.id)))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('$e'),
          data: (rows) {
            final done = rows.where((r) => r['submission'] != null).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '提交情况 · $done / ${rows.length}',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (rows.isEmpty)
                  Text(
                    '班级里还没有学生',
                    style: TextStyle(color: theme.colorScheme.outline),
                  ),
                for (final r in rows)
                  Builder(
                    builder: (_) {
                      final name = r['name'] as String;
                      final s = r['submission'] == null
                          ? null
                          : Submission(r['submission'] as Json);
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text(name.characters.first),
                          ),
                          title: Text(name),
                          subtitle: Text(
                            s == null
                                ? '未提交'
                                : '提交于 ${dueText(s.submittedAt!)}${s.late ? ' · 迟交' : ''}${s.score != null ? ' · ${s.score} 分' : ''}',
                          ),
                          trailing: s == null
                              ? null
                              : FilledButton.tonal(
                                  onPressed: () =>
                                      _grade(context, ref, name, s),
                                  child: Text(s.score == null ? '批改' : '改分'),
                                ),
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        );
  }
}
