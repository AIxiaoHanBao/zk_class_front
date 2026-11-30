import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/markdown.dart';
import '../auth/session.dart';
import '../courses/courses_page.dart' show showError;
import 'notes_api.dart';

/// 笔记编辑：Markdown 编辑 / 预览。预览里 `[▶ 12:34](t:754)` 这样的时间链接点了跳到视频对应位置。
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
  late final _body = TextEditingController(text: widget.note?.contentMd);
  late bool _preview = widget.note != null && widget.note!.contentMd.isNotEmpty;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(_markDirty);
    _body.addListener(_markDirty);
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  NotesApi get _api => ref.read(notesApiProvider);

  Future<bool> _save() async {
    if (_body.text.trim().isEmpty && _title.text.trim().isEmpty) return true;
    setState(() => _saving = true);
    try {
      final n = _note == null
          ? await _api.create(title: _title.text.trim(), content: _body.text)
          : await _api.save(_note!, title: _title.text.trim(), content: _body.text);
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
      _body.text = latest.contentMd;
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
    final link = '[▶ ${formatMs(ms)}](t:${ms ~/ 1000})';
    final sel = _body.selection;
    final pos = sel.isValid ? sel.start : _body.text.length;
    _body.text = _body.text.replaceRange(pos, sel.isValid ? sel.end : pos, link);
    _body.selection = TextSelection.collapsed(offset: pos + link.length);
  }

  void _onLink(String? href) {
    if (href == null) return;
    final n = _note;
    if (n?.courseId == null || n?.itemId == null) return;
    final lesson = '/courses/${n!.courseId}/items/${n.itemId}';
    if (href.startsWith('t:')) {
      context.push('$lesson?t=${(int.tryParse(href.substring(2)) ?? 0) * 1000}'); // 视频时间
    } else if (href.startsWith('p:')) {
      context.push('$lesson?p=${int.tryParse(href.substring(2)) ?? 1}'); // 教案页码
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(sessionProvider).value?.hasPerm('app:note:edit') ?? false;
    final n = _note;
    final theme = Theme.of(context);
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
            IconButton(
              tooltip: _preview ? '编辑' : '预览',
              icon: Icon(_preview ? Icons.edit_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _preview = !_preview),
            ),
            if (canEdit && n != null) IconButton(tooltip: '删除', icon: const Icon(Icons.delete_outline), onPressed: _delete),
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
                if (!_preview && n.anchorMs != null && canEdit)
                  ActionChip(
                    avatar: const Icon(Icons.add_link_rounded, size: 16),
                    label: const Text('插入时间链接'),
                    onPressed: _insertTimeLink,
                  ),
              ]),
            const SizedBox(height: 8),
            if (_preview) ...[
              if (_title.text.trim().isNotEmpty) Text(_title.text.trim(), style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              AppMarkdown(data: _body.text.isEmpty ? '_（空）_' : _body.text, onTapLink: _onLink),
            ] else ...[
              TextField(
                controller: _title,
                readOnly: !canEdit,
                style: theme.textTheme.titleLarge,
                decoration: const InputDecoration(hintText: '标题（可选）', filled: false, border: InputBorder.none),
              ),
              TextField(
                controller: _body,
                readOnly: !canEdit,
                autofocus: n == null,
                minLines: 12,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(hintText: '写点什么…支持 Markdown，如 # 标题、- 列表、**加粗**'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
