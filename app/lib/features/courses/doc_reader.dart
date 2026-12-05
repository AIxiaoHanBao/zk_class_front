import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_fab.dart';
import '../../core/api_client.dart';
import '../engagement/engagement_api.dart';
import 'ai_reports.dart';
import '../auth/session.dart';
import '../notes/notes_api.dart';
import 'courses_api.dart';
import 'lesson_page.dart' show QuickNoteSheet, StudyData;
import 'models.dart';

class DocPageInfo {
  DocPageInfo(this.url, this.width, this.height);
  final String url;
  final int width;
  final int height;
}

class OutlineEntry {
  OutlineEntry(this.title, this.page, this.level);
  final String title;
  final int page;
  final int level;
}

class DocView {
  DocView({
    required this.status,
    required this.error,
    required this.filename,
    required this.downloadUrl,
    required this.pages,
    required this.outline,
    required this.totalPages,
  });

  factory DocView.fromJson(Json j) => DocView(
    status: j['status'] as String,
    error: j['error'] as String? ?? '',
    filename: j['filename'] as String,
    downloadUrl: j['download_url'] as String,
    totalPages: j['total_pages'] as int? ?? 0,
    pages: [
      for (final p in j['pages'] as List)
        DocPageInfo(p['url'] as String, p['width'] as int, p['height'] as int),
    ],
    outline: [
      for (final o in j['outline'] as List)
        OutlineEntry(o['title'] as String, o['page'] as int, o['level'] as int),
    ],
  );

  final String status; // processing / ready / failed / unsupported
  final String error;
  final String filename;
  final String downloadUrl;
  final List<DocPageInfo> pages;
  final List<OutlineEntry> outline;
  final int totalPages;
}

/// 教案阅读：逐页图片 + 大纲 + 页码笔记
class DocLesson extends ConsumerStatefulWidget {
  const DocLesson({
    super.key,
    required this.courseId,
    required this.initial,
    this.startPage,
  });

  final int courseId;
  final StudyData initial;
  final int? startPage; // 从笔记里的页码链接跳进来

  @override
  ConsumerState<DocLesson> createState() => _DocLessonState();
}

class _DocLessonState extends ConsumerState<DocLesson> {
  static const _gap = 12.0;
  DocView? _doc;
  Object? _error;
  Timer? _poll;
  late List<Note> _notes = widget.initial.notes;
  final _scroll = ScrollController();
  int _page = 1;
  bool _done = false;
  bool _jumpedToStart = false;
  double _pageWidth = 0;
  late final CoursesApi _api = ref.read(coursesApiProvider);
  late final ApiClient _client = ref.read(apiClientProvider); // dispose 时 ref 已不可用，提前取好
  late final StudySession _study = StudySession(
    ref.read(eventReporterProvider),
    courseId: widget.courseId,
    itemId: widget.initial.item.id,
  );

  CourseItem get _item => widget.initial.item;
  String get _base => '/courses/${widget.courseId}/items/${_item.id}';

  @override
  void initState() {
    super.initState();
    _done = _item.done;
    _client; // 在 initState 里初始化
    _study.start(); // 学习时长统计、拖延检测
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _study.end();
    _poll?.cancel();
    _saveProgress();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = DocView.fromJson(
        await ref.read(apiClientProvider).get<Json>('$_base/doc'),
      );
      if (!mounted) return;
      setState(() => _doc = d);
      _poll?.cancel();
      if (d.status == 'processing') {
        _poll = Timer(const Duration(seconds: 3), _load);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _reloadNotes() async {
    final d = StudyData.fromJson(
      await ref.read(apiClientProvider).get<Json>('$_base/study'),
    );
    if (mounted) setState(() => _notes = d.notes);
  }

  /// 每页的显示高度（宽度固定，按原始比例）
  double _heightOf(DocPageInfo p) => _pageWidth * p.height / p.width;

  double _offsetOf(int page) {
    final pages = _doc!.pages;
    var y = 0.0;
    for (var i = 0; i < page - 1 && i < pages.length; i++) {
      y += _heightOf(pages[i]) + _gap;
    }
    return y;
  }

  void _onScroll() {
    final pages = _doc?.pages;
    if (pages == null || pages.isEmpty || _pageWidth == 0) return;
    // 视口上方 1/3 处所在的页算「当前页」
    final probe = _scroll.offset + _scroll.position.viewportDimension / 3;
    var y = 0.0, p = 1;
    for (var i = 0; i < pages.length; i++) {
      y += _heightOf(pages[i]) + _gap;
      if (probe < y) {
        p = i + 1;
        break;
      }
      p = i + 1;
    }
    if (p != _page) setState(() => _page = p);
    // 翻到最后一页算学完
    if (!_done &&
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 4) {
      _done = true;
      _api
          .setDone(widget.courseId, _item.id, true)
          .then((_) => ref.invalidate(courseDetailProvider(widget.courseId)));
    }
  }

  void _jump(int page) {
    if (_doc == null || !_scroll.hasClients) return;
    _scroll.animateTo(
      math.min(_offsetOf(page), _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  /// 阅读进度：复用课时进度的 position_sec 字段记页码
  void _saveProgress() {
    if (_doc?.status != 'ready') return;
    _client.post<Json>('$_base/progress', {
      'position_sec': _page,
    }).ignore();
  }

  Future<void> _quickNote() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useRootNavigator: true,
      builder: (_) => QuickNoteSheet(
        courseId: widget.courseId,
        itemId: _item.id,
        anchorPage: _page,
      ),
    );
    if (saved == true) await _reloadNotes();
  }

  void _showOutline() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.6,
        child: _OutlineList(
          outline: _doc!.outline,
          current: _page,
          onTap: (p) {
            Navigator.pop(ctx);
            _jump(p);
          },
        ),
      ),
    );
  }

  void _showNotes() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.6,
        child: _NotesList(
          notes: _notes,
          onJump: (p) {
            Navigator.pop(ctx);
            _jump(p);
          },
          onOpen: (n) async {
            Navigator.pop(ctx);
            await context.push('/notes/${n.id}');
            _reloadNotes();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canNote =
        ref.watch(sessionProvider).value?.hasPerm('app:note:edit') ?? false;
    final d = _doc;
    final wide = MediaQuery.sizeOf(context).width >= 1000;

    Widget body;
    if (_error != null) {
      body = Center(
        child: Text(
          _error is ApiException ? (_error as ApiException).message : '$_error',
        ),
      );
    } else if (d == null || d.status == 'processing') {
      body = const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('正在生成预览…第一次打开需要一点时间'),
          ],
        ),
      );
    } else if (d.status != 'ready' || d.pages.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.description_outlined,
                size: 56,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(
                d.status == 'failed' ? '预览生成失败：${d.error}' : '这种文件暂不支持在线预览',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: () => launchUrl(
                  Uri.parse(d.downloadUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.download_rounded),
                label: const Text('下载原文件'),
              ),
            ],
          ),
        ),
      );
    } else {
      final pages = LayoutBuilder(
        builder: (_, box) {
          _pageWidth = math.min(box.maxWidth - 24, 960);
          // 第一次排版后跳到上次读到的页（或笔记链接指定的页）
          if (!_jumpedToStart) {
            _jumpedToStart = true;
            final start = widget.startPage ?? widget.initial.positionSec;
            if (start > 1 && start <= d.pages.length) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (_scroll.hasClients) {
                  _scroll.jumpTo(
                    math.min(
                      _offsetOf(start),
                      _scroll.position.maxScrollExtent,
                    ),
                  );
                }
              });
            }
          }
          return Container(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.4,
            ),
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
              itemCount: d.pages.length,
              itemBuilder: (_, i) {
                final p = d.pages[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: _gap),
                  child: Center(
                    child: GestureDetector(
                      onDoubleTap: () => _zoom(context, p.url),
                      child: Container(
                        width: _pageWidth,
                        height: _heightOf(p),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: Image.network(
                          p.url,
                          fit: BoxFit.contain,
                          loadingBuilder: (_, child, prog) => prog == null
                              ? child
                              : const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      );
      body = wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (d.outline.isNotEmpty)
                  SizedBox(
                    width: 260,
                    child: _OutlineList(
                      outline: d.outline,
                      current: _page,
                      onTap: _jump,
                    ),
                  ),
                if (d.outline.isNotEmpty) const VerticalDivider(width: 1),
                Expanded(child: pages),
                const VerticalDivider(width: 1),
                SizedBox(
                  width: 300,
                  child: _NotesList(
                    notes: _notes,
                    onJump: _jump,
                    onOpen: (n) async {
                      await context.push('/notes/${n.id}');
                      _reloadNotes();
                    },
                  ),
                ),
              ],
            )
          : pages;
    }

    final ready = d != null && d.status == 'ready' && d.pages.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_item.title, overflow: TextOverflow.ellipsis),
            Text(
              ready
                  ? '第 $_page / ${d.pages.length} 页${d.totalPages > d.pages.length ? '（共 ${d.totalPages} 页，预览前 ${d.pages.length} 页）' : ''}'
                  : widget.initial.courseTitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
        actions: [
          if (ready) AiNoteButton(courseId: widget.courseId, itemId: _item.id),
          if (ready && !wide && d.outline.isNotEmpty)
            IconButton(
              tooltip: '目录',
              icon: const Icon(Icons.toc_rounded),
              onPressed: _showOutline,
            ),
          if (ready && !wide)
            IconButton(
              tooltip: '本课时笔记',
              icon: Badge(
                isLabelVisible: _notes.isNotEmpty,
                label: Text('${_notes.length}'),
                child: const Icon(Icons.sticky_note_2_outlined),
              ),
              onPressed: _showNotes,
            ),
          if (d != null)
            IconButton(
              tooltip: '下载原文件',
              icon: const Icon(Icons.download_rounded),
              onPressed: () => launchUrl(
                Uri.parse(d.downloadUrl),
                mode: LaunchMode.externalApplication,
              ),
            ),
        ],
      ),
      floatingActionButton: canNote && ready
          ? AppFab(
              onPressed: _quickNote,
              icon: const Icon(Icons.edit_note_rounded),
              label: '第 $_page 页记笔记',
            )
          : null,
      body: body,
    );
  }

  void _zoom(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            InteractiveViewer(
              maxScale: 5,
              child: Center(
                child: Image.network(
                  url,
                  errorBuilder: (_, _, _) => const Text('图片加载失败', style: TextStyle(color: Colors.white70)),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                color: Colors.white,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutlineList extends StatelessWidget {
  const _OutlineList({
    required this.outline,
    required this.current,
    required this.onTap,
  });

  final List<OutlineEntry> outline;
  final int current;
  final void Function(int page) onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 当前所在的大纲项：页码不超过当前页的最后一项
    final active = outline.lastIndexWhere((o) => o.page <= current);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text('目录', style: Theme.of(context).textTheme.titleSmall),
        ),
        for (final (i, o) in outline.indexed)
          Material(
              // 选中的底色画在自己这层上：滚出列表时跟着被裁掉，不会盖到外面
              type: MaterialType.transparency,
              child: ListTile(
            dense: true,
            selected: i == active,
            selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.35),
            contentPadding: EdgeInsets.only(
              left: 16.0 + o.level * 16,
              right: 12,
            ),
            title: Text(
              o.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: o.level == 0 ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            trailing: Text(
              '${o.page}',
              style: TextStyle(color: scheme.outline, fontSize: 12),
            ),
            onTap: () => onTap(o.page),
          ),
            ),
      ],
    );
  }
}

class _NotesList extends StatelessWidget {
  const _NotesList({
    required this.notes,
    required this.onJump,
    required this.onOpen,
  });

  final List<Note> notes;
  final void Function(int page) onJump;
  final void Function(Note) onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sorted = [...notes]
      ..sort(
        (a, b) => (a.anchorPage ?? 1 << 30).compareTo(b.anchorPage ?? 1 << 30),
      );
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Text(
            '本课时笔记 · ${notes.length}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (notes.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '读到哪页想记点什么，点右下角按钮，笔记会记住页码。',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.outline),
            ),
          ),
        for (final n in sorted)
          Card(
            child: ListTile(
              leading: Icon(
                Icons.sticky_note_2_outlined,
                color: scheme.primary,
              ),
              title: Text(
                n.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: n.anchorPage == null
                  ? null
                  : Text('第 ${n.anchorPage} 页'),
              onTap: () => onOpen(n),
              trailing: n.anchorPage == null
                  ? null
                  : IconButton(
                      tooltip: '翻到这一页',
                      icon: const Icon(Icons.find_in_page_outlined),
                      onPressed: () => onJump(n.anchorPage!),
                    ),
            ),
          ),
      ],
    );
  }
}

/// 图片课时：可以缩放查看，可以记笔记
class ImageLesson extends ConsumerStatefulWidget {
  const ImageLesson({super.key, required this.courseId, required this.initial});

  final int courseId;
  final StudyData initial;

  @override
  ConsumerState<ImageLesson> createState() => _ImageLessonState();
}

class _ImageLessonState extends ConsumerState<ImageLesson> {
  @override
  void initState() {
    super.initState();
    // 打开图片就算看过
    if (!widget.initial.item.done) {
      ref
          .read(coursesApiProvider)
          .setDone(widget.courseId, widget.initial.item.id, true)
          .ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.initial.fileUrl;
    final canNote =
        ref.watch(sessionProvider).value?.hasPerm('app:note:edit') ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(widget.initial.item.title)),
      backgroundColor: Colors.black,
      floatingActionButton: canNote
          ? AppFab(
              onPressed: () => showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                useRootNavigator: true,
                builder: (_) => QuickNoteSheet(
                  courseId: widget.courseId,
                  itemId: widget.initial.item.id,
                ),
              ),
              icon: const Icon(Icons.edit_note_rounded),
              label: '记笔记',
            )
          : null,
      body: url == null
          ? const Center(
              child: Text(
                '图片不存在或已被清除',
                style: TextStyle(color: Colors.white70),
              ),
            )
          : InteractiveViewer(
              maxScale: 6,
              child: Center(
                child: Image.network(
                  url,
                  errorBuilder: (_, _, _) => const Text('图片加载失败', style: TextStyle(color: Colors.white70)),
                ),
              ),
            ),
    );
  }
}
