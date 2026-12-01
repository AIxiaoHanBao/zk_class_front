import 'note_images.dart';
import 'dart:async';

import 'package:flutter_quill/flutter_quill.dart' show QuillController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../auth/session.dart';
import '../courses/courses_page.dart' show showError;
import 'notes_api.dart';
import 'rich_editor.dart';

/// 笔记编辑：所见即所得（工具栏加粗、标题、列表、待办），存储仍是 Markdown；高级用户可以切到 Markdown 源码。
/// `[▶ 12:34](t:754)` 这样的时间链接点了跳到视频对应位置，`(p:12)` 翻到教案对应页。
class NoteEditorPage extends ConsumerWidget {
  const NoteEditorPage({super.key, this.id});

  final int? id; // null = 新建（放进收件箱）

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (id == null) return const _Editor(note: null);
    return ref.watch(noteProvider(id!)).when(
          loading: () => Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator())),
          error: (e, _) => Scaffold(appBar: AppBar(), body: Center(child: Text(e is ApiException ? e.message : '$e'))),
          data: (n) => _Editor(key: ValueKey(n.id), note: n),
        );
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({super.key, required this.note});
  final Note? note;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  late Note? _note = widget.note;
  late final _title = TextEditingController(text: widget.note?.title);
  late final QuillController _q = controllerFromMarkdown(widget.note?.contentMd ?? '');
  final _src = TextEditingController(); // Markdown 源码模式
  bool _source = false;
  StreamSubscription<Object?>? _changes;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(_markDirty);
    _src.addListener(() {
      if (_source) _markDirty();
    });
    _watch();
  }

  void _watch() {
    _changes?.cancel();
    _changes = _q.document.changes.listen((_) => _markDirty());
  }

  void _markDirty() {
    if (!_dirty && mounted) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _changes?.cancel();
    _title.dispose();
    _src.dispose();
    _q.dispose();
    super.dispose();
  }

  String get _content => _source ? _src.text : documentToMarkdown(_q.document);

  void _setContent(String markdown) {
    _q.document = markdownToDocument(markdown);
    _watch();
    _src.text = markdown;
  }

  void _toggleSource() {
    setState(() {
      if (_source) {
        _setContent(_src.text);
      } else {
        _src.text = documentToMarkdown(_q.document);
      }
      _source = !_source;
    });
  }

  NotesApi get _api => ref.read(notesApiProvider);

  Future<bool> _save() async {
    final content = _content;
    if (content.trim().isEmpty && _title.text.trim().isEmpty) return true;
    setState(() => _saving = true);
    try {
      final n = _note == null
          ? await _api.create(title: _title.text.trim(), content: content)
          : await _api.save(_note!, title: _title.text.trim(), content: content);
      setState(() {
        _note = n;
        _dirty = false;
      });
      return true;
    } on NoteConflict catch (c) {
      return _resolveConflict(c.latest);
    } catch (e) {
      if (mounted) showError(context, e);
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 别的设备改过：让用户选保留哪一份
  Future<bool> _resolveConflict(Note latest) async {
    final keepMine = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('笔记在其他设备上改过了'),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('另一台设备上的版本：', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(latest.contentMd, maxLines: 8, overflow: TextOverflow.ellipsis),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('用另一台的')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保留我这份')),
        ],
      ),
    );
    if (keepMine == true) {
      _note = latest; // 基于最新版本号再保存一次，覆盖成我的内容
      return _save();
    }
    setState(() {
      _note = latest;
      _title.text = latest.title;
      _setContent(latest.contentMd);
      _dirty = false;
    });
    return true;
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除笔记'),
        content: const Text('删除后不能恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
        ],
      ),
    );
    if (yes != true || _note == null) return;
    try {
      await _api.delete(_note!.id);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// 插入当前笔记时间点的跳转链接
  void _insertTimeLink() {
    final ms = _note?.anchorMs;
    if (ms == null) return;
    insertLink(_q, '▶ ${formatMs(ms)}', 't:${ms ~/ 1000}');
  }

  void _onLink(String? href) {
    if (href == null) return;
    if (href.startsWith('http')) {
      launchUrl(Uri.parse(href));
      return;
    }
    final n = _note;
    if (n?.courseId == null || n?.itemId == null) return;
    final lesson = '/courses/${n!.courseId}/items/${n.itemId}';
    if (href.startsWith('t:')) {
      context.push('$lesson?t=${(int.tryParse(href.substring(2)) ?? 0) * 1000}'); // 视频时间
    } else if (href.startsWith('p:')) {
      context.push('$lesson?p=${int.tryParse(href.substring(2)) ?? 1}'); // 教案页码
    }
  }

  /// 从相册选图插入笔记（存成我的文件，笔记里只记文件 id，图片地址不会过期）
  Future<void> _insertImage() async {
    try {
      final src = await pickAndUploadImage(ref);
      if (src != null) insertImage(_q, src);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(sessionProvider).value?.hasPerm('app:note:edit') ?? false;
    final n = _note;
    final theme = Theme.of(context);
    _q.readOnly = !canEdit;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await _save(); // 返回时自动保存
        if (ok && mounted) setState(() => _dirty = false);
        if (ok && context.mounted) context.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(n == null ? '新建笔记' : '笔记'),
          actions: [
            if (canEdit)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'source') _toggleSource();
                  if (v == 'delete') _delete();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'source', child: Text(_source ? '回到排版编辑' : 'Markdown 源码（高级）')),
                  if (n != null) const PopupMenuItem(value: 'delete', child: Text('删除笔记')),
                ],
              ),
            if (canEdit)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton(
                  onPressed: _saving || !_dirty ? null : _save,
                  child: Text(_saving ? '保存中' : (_dirty ? '保存' : '已保存')),
                ),
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            if (n != null && (n.courseTitle != null || n.anchorMs != null))
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (n.courseTitle != null)
                  ActionChip(
                    avatar: const Icon(Icons.school_outlined, size: 16),
                    label: Text([n.courseTitle!, ?n.itemTitle].join(' · ')),
                    onPressed: () => context.push('/courses/${n.courseId}'),
                  ),
                if (n.anchorPage != null && n.itemId != null)
                  ActionChip(
                    avatar: const Icon(Icons.find_in_page_outlined, size: 16),
                    label: Text('翻到第 ${n.anchorPage} 页'),
                    onPressed: () => context.push('/courses/${n.courseId}/items/${n.itemId}?p=${n.anchorPage}'),
                  ),
                if (n.anchorMs != null && n.itemId != null)
                  ActionChip(
                    avatar: const Icon(Icons.play_circle_outline_rounded, size: 16),
                    label: Text('跳到 ${formatMs(n.anchorMs!)}'),
                    onPressed: () => context.push('/courses/${n.courseId}/items/${n.itemId}?t=${n.anchorMs}'),
                  ),
              ]),
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              readOnly: !canEdit,
              style: theme.textTheme.titleLarge,
              decoration: const InputDecoration(hintText: '标题（可选）', filled: false, border: InputBorder.none),
            ),
            if (_source)
              TextField(
                controller: _src,
                minLines: 12,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                decoration: const InputDecoration(hintText: 'Markdown：# 标题、- 列表、**加粗**、- [ ] 待办'),
              )
            else
              RichNoteEditor(
                controller: _q,
                autofocus: n == null,
                minHeight: 320,
                placeholder: canEdit ? '写点什么…可以用上面的按钮加粗、列表、待办' : '（空）',
                onLink: _onLink,
                toolbarExtras: [
                  if (n?.anchorMs != null)
                    ToolbarChip(icon: Icons.add_link_rounded, label: '插入时间点', onTap: _insertTimeLink),
                  ToolbarChip(icon: Icons.image_outlined, label: '图片', onTap: _insertImage),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
