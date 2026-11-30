import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'courses_api.dart';
import 'models.dart';

/// 新建 / 编辑课程。新建时返回创建好的课程，编辑时返回 null（调用方自己刷新）。
Future<Course?> showCourseForm(BuildContext context, WidgetRef ref, {Course? edit}) {
  return showModalBottomSheet<Course>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (_) => _CourseForm(edit: edit),
  );
}

class _CourseForm extends ConsumerStatefulWidget {
  const _CourseForm({this.edit});
  final Course? edit;

  @override
  ConsumerState<_CourseForm> createState() => _CourseFormState();
}

class _CourseFormState extends ConsumerState<_CourseForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.edit?.title);
  late final _desc = TextEditingController(text: widget.edit?.description);
  late final _tags = TextEditingController(text: widget.edit?.tags.join(' '));
  DateTime? _deadline;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final tags = _tags.text.split(RegExp(r'[\s,，、]+')).where((t) => t.isNotEmpty).toList();
    final api = ref.read(coursesApiProvider);
    try {
      if (widget.edit == null) {
        final c = await api.create(title: _title.text.trim(), description: _desc.text.trim(), tags: tags, deadline: _deadline);
        if (mounted) Navigator.pop(context, c);
      } else {
        await api.update(widget.edit!.id, title: _title.text.trim(), description: _desc.text.trim(), tags: tags);
        if (mounted) Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.edit != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(editing ? '编辑课程' : '新建课程', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextFormField(
            controller: _title,
            autofocus: !editing,
            maxLength: 128,
            decoration: const InputDecoration(hintText: '课程名称，如「线性代数」', counterText: ''),
            validator: (v) => (v ?? '').trim().isEmpty ? '请填写课程名称' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _desc,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(hintText: '简介（可选）'),
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _tags, decoration: const InputDecoration(hintText: '标签，用空格或逗号分隔（可选）')),
          if (!editing) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                  context: context,
                  firstDate: now,
                  lastDate: DateTime(now.year + 5),
                  initialDate: _deadline ?? now.add(const Duration(days: 30)),
                );
                if (d != null) setState(() => _deadline = d);
              },
              icon: const Icon(Icons.flag_outlined),
              label: Text(_deadline == null ? '设置目标完成日期（可选）' : '目标：${_deadline!.year}-${_deadline!.month}-${_deadline!.day}'),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(editing ? '保存' : '创建'),
          ),
        ]),
      ),
    );
  }
}

/// 单行 / 多行文本输入对话框
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  bool multiline = false,
  bool required = true,
  String? Function(String)? validator,
}) {
  final ctl = TextEditingController(text: initial);
  final key = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      void submit() {
        if (key.currentState!.validate()) Navigator.pop(ctx, ctl.text.trim());
      }

      return AlertDialog(
        title: Text(title),
        content: Form(
          key: key,
          child: TextFormField(
            controller: ctl,
            autofocus: true,
            minLines: multiline ? 3 : 1,
            maxLines: multiline ? 8 : 1,
            decoration: InputDecoration(hintText: hint),
            // 单行输入按回车直接确定
            textInputAction: multiline ? TextInputAction.newline : TextInputAction.done,
            onFieldSubmitted: multiline ? null : (_) => submit(),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return required ? '不能为空' : null;
              return validator?.call(t);
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          TextButton(onPressed: submit, child: const Text('确定')),
        ],
      );
    },
  );
}

/// 添加章节或课时。parentId 为空时加在课程根下。成功返回 true。
Future<bool> showAddItemSheet(BuildContext context, WidgetRef ref, Course course, {int? parentId, bool canUpload = true}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    useRootNavigator: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (parentId == null)
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: const Text('新建章节'),
            onTap: () => Navigator.pop(ctx, 'chapter'),
          ),
        if (canUpload)
          ListTile(
            leading: const Icon(Icons.upload_file_rounded),
            title: const Text('上传文件'),
            subtitle: const Text('视频、PDF / Office 文档、图片，单个不超过 2GB'),
            onTap: () => Navigator.pop(ctx, 'file'),
          ),
        ListTile(
          leading: const Icon(Icons.link_rounded),
          title: const Text('添加链接'),
          subtitle: const Text('网课地址、在线文档'),
          onTap: () => Navigator.pop(ctx, 'link'),
        ),
        ListTile(
          leading: const Icon(Icons.checklist_rounded),
          title: const Text('文本 / 待办'),
          subtitle: const Text('如「看完课本第 3 章」'),
          onTap: () => Navigator.pop(ctx, 'text'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return false;
  final api = ref.read(coursesApiProvider);
  try {
    switch (choice) {
      case 'chapter':
        final t = await promptText(context, title: '新建章节', hint: '如「第一章 行列式」');
        if (t == null) return false;
        await api.addItem(course.id, ItemKind.chapter, t);
      case 'link':
        final t = await promptText(context, title: '链接名称', hint: '如「B 站第 1 讲」');
        if (t == null || !context.mounted) return false;
        final url = await promptText(
          context,
          title: '链接地址',
          hint: 'https://',
          validator: (v) => v.startsWith('http://') || v.startsWith('https://') ? null : '请填写 http(s) 开头的地址',
        );
        if (url == null) return false;
        await api.addItem(course.id, ItemKind.link, t, parentId: parentId, url: url);
      case 'text':
        final t = await promptText(context, title: '标题', hint: '如「看完课本第 3 章」');
        if (t == null || !context.mounted) return false;
        final content = await promptText(context, title: '备注（可选）', multiline: true, required: false);
        await api.addItem(course.id, ItemKind.text, t, parentId: parentId, content: content ?? '');
      case 'file':
        return await _uploadLessons(context, ref, course, parentId);
    }
    return true;
  } on ApiException catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// 选文件 → 逐个上传 → 每个文件建一个课时（标题用文件名）
Future<bool> _uploadLessons(BuildContext context, WidgetRef ref, Course course, int? parentId) async {
  final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: uploadExtensions);
  if (files.isEmpty || !context.mounted) return false;
  final progress = ValueNotifier<(int, double)>((0, 0));
  var cancelled = false;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('正在上传'),
        content: ValueListenableBuilder(
          valueListenable: progress,
          builder: (_, v, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${files[v.$1.clamp(0, files.length - 1)].name}（${v.$1 + 1}/${files.length}）',
                maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: v.$2),
          ]),
        ),
      ),
    ),
  );
  final api = ref.read(coursesApiProvider);
  var ok = 0;
  try {
    for (var i = 0; i < files.length && !cancelled; i++) {
      progress.value = (i, 0);
      final f = files[i];
      final fileId = await api.upload(f, onProgress: (p) => progress.value = (i, p));
      final kind = kindOfMime(mimeOf(f.name)!)!;
      final title = f.name.contains('.') ? f.name.substring(0, f.name.lastIndexOf('.')) : f.name;
      await api.addItem(course.id, kind, title, parentId: parentId, fileId: fileId);
      ok++;
    }
  } on ApiException catch (e) {
    cancelled = true;
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    progress.dispose();
  }
  if (ok > 0 && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已上传 $ok 个文件')));
  }
  return ok > 0;
}
