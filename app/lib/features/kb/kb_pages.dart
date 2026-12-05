import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_fab.dart';
import '../../core/api_client.dart';
import '../../core/markdown.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../auth/session.dart';
import '../courses/courses_api.dart';
import '../courses/courses_page.dart' show showError;
import '../courses/models.dart';
import '../engagement/ai_tasks_page.dart';
import 'kb_api.dart';

// ---------------- 知识库列表 ----------------

class KbListPage extends ConsumerWidget {
  const KbListPage({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController(), desc = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建知识库'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(hintText: '名称，如「高数期末复习」'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: desc,
              decoration: const InputDecoration(hintText: '说明（可选）'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, name.text.trim().isNotEmpty),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final kb = await ref.read(apiClientProvider).post<Json>('/kb', {
        'name': name.text.trim(),
        'description': desc.text.trim(),
      });
      ref.invalidate(kbListProvider);
      if (context.mounted) context.push('/kb/${kb['id']}?tab=sources');
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canEdit =
        ref.watch(sessionProvider).value?.hasPerm('app:kb:edit') ?? false;
    final status = ref.watch(kbStatusProvider).value;
    final scheme = Theme.of(context).colorScheme;
    final async = ref.watch(kbListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('AI 问答')),
      floatingActionButton: canEdit
          ? AppFab(
              onPressed: () => _create(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: '新建知识库',
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(kbListProvider.future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
          children: [
            PageContent(
              maxWidth: 1080,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SoftCard(
                    padding: const EdgeInsets.all(16),
                    gradient: AppColors.aiTintGradient(Theme.of(context).brightness == Brightness.dark),
                    borderColor: AppColors.aiColorOf(context).withValues(alpha: 0.25),
                    shadow: false,
                    child: Row(
                      children: [
                        IconBadge(
                          icon: Icons.auto_awesome_rounded,
                          color: AppColors.aiColorOf(context),
                          boxSize: 42,
                          size: 21,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('个人学习知识库 · 溯源问答', style: Theme.of(context).textTheme.titleSmall),
                              const SizedBox(height: 3),
                              Text(
                                '汇总你的笔记、视频字幕、教案与文档，AI 基于原文作答并标注跳转出处',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (status != null &&
                      (status['embedding_available'] != true || status['llm_available'] != true)) ...[
                    const SizedBox(height: 10),
                    SoftCard(
                      padding: const EdgeInsets.all(12),
                      color: scheme.errorContainer.withValues(alpha: 0.45),
                      borderColor: scheme.error.withValues(alpha: 0.25),
                      shadow: false,
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 18, color: scheme.error),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              status['embedding_available'] != true
                                  ? '管理员还没有配置向量模型，暂时不能添加资料。'
                                  : '管理员还没有配置大模型，暂时不能提问。',
                              style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ...async.when(
                    loading: () => const [
                      Center(
                        child: Padding(
                          padding: EdgeInsets.all(48),
                          child: CircularProgressIndicator(),
                        ),
                      ),
                    ],
                    error: (e, _) => [
                      ErrorStateView(message: '$e', onRetry: () => ref.invalidate(kbListProvider)),
                    ],
                    data: (list) => list.isEmpty
                        ? [
                            EmptyStateView(
                              icon: Icons.psychology_outlined,
                              color: AppColors.aiColorOf(context),
                              title: '还没有专属知识库',
                              message: '按学科或考试主题创建一个知识库，导入课时与笔记后即可随时向 AI 提问',
                              action: canEdit
                                  ? FilledButton.icon(
                                      onPressed: () => _create(context, ref),
                                      icon: const Icon(Icons.add_rounded),
                                      label: const Text('新建知识库'),
                                    )
                                  : null,
                            ),
                          ]
                        : [
                            ResponsiveCards(
                              children: [
                                for (final kb in list)
                                  SoftCard(
                                    padding: const EdgeInsets.all(15),
                                    onTap: () async {
                                      await context.push('/kb/${kb.id}');
                                      ref.invalidate(kbListProvider);
                                    },
                                    child: Row(
                                      children: [
                                        const IconBadge(
                                          icon: Icons.psychology_rounded,
                                          gradient: AppColors.brandGradient,
                                          boxSize: 48,
                                          size: 24,
                                          radius: 14,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                kb.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context).textTheme.titleMedium,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                [
                                                  if (kb.description.isNotEmpty) kb.description,
                                                  '${kb.sourceCount} 份资料',
                                                ].join(' · '),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(color: scheme.outline),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(Icons.chevron_right_rounded, color: scheme.outline),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 知识库详情：问答 + 资料 ----------------

class KbDetailPage extends ConsumerWidget {
  const KbDetailPage({super.key, required this.id, this.initialTab = 0});
  final int id;
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kb = ref.watch(kbProvider(id));
    final canEdit =
        ref.watch(sessionProvider).value?.hasPerm('app:kb:edit') ?? false;
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(kb.value?.name ?? '知识库'),
          actions: [
            if (canEdit)
              PopupMenuButton<String>(
                onSelected: (v) async {
                  final api = ref.read(apiClientProvider);
                  try {
                    if (v == 'clear') {
                      final ok = await confirmAction(
                        context,
                        title: '清空问答记录？',
                        message: '仅清空历史对话，不会删除知识库里的资料。',
                        confirmLabel: '清空记录',
                        destructive: true,
                      );
                      if (!ok || !context.mounted) return;
                      await api.delete<void>('/kb/$id/chats');
                    } else if (v == 'delete') {
                      final ok = await confirmAction(
                        context,
                        title: '删除知识库？',
                        message: '知识库及其向量索引与问答记录将被永久删除，原课程与笔记不受影响。',
                        confirmLabel: '确认删除',
                        destructive: true,
                      );
                      if (!ok || !context.mounted) return;
                      await api.delete<void>('/kb/$id');
                      ref.invalidate(kbListProvider);
                      if (context.mounted) context.pop();
                      return;
                    }
                    ref.invalidate(_chatsProvider(id));
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'clear', child: Text('清空问答记录')),
                  PopupMenuItem(value: 'delete', child: Text('删除知识库')),
                ],
              ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: '问答'),
              Tab(text: '资料'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _AskTab(kbId: id),
            _SourcesTab(kbId: id),
          ],
        ),
      ),
    );
  }
}

final _chatsProvider = FutureProvider.autoDispose.family<List<KbChat>, int>((
  ref,
  id,
) async {
  return [
    for (final c
        in await ref
            .watch(apiClientProvider)
            .get<List<dynamic>>('/kb/$id/chats'))
      KbChat(c as Json),
  ];
});

class _AskTab extends ConsumerStatefulWidget {
  const _AskTab({required this.kbId});
  final int kbId;

  @override
  ConsumerState<_AskTab> createState() => _AskTabState();
}

class _AskTabState extends ConsumerState<_AskTab>
    with AutomaticKeepAliveClientMixin {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  String? _pending; // 正在回答的问题

  @override
  bool get wantKeepAlive => true;

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  });

  Future<void> _ask([String? preset]) async {
    final q = (preset ?? _input.text).trim();
    if (q.isEmpty || _pending != null) return;
    setState(() => _pending = q);
    _input.clear();
    _toBottom();
    try {
      await ref.read(apiClientProvider).post<Json>('/kb/${widget.kbId}/ask', {
        'question': q,
      });
      ref.invalidate(_chatsProvider(widget.kbId));
      await ref.read(_chatsProvider(widget.kbId).future);
    } catch (e) {
      if (mounted) showError(context, e);
      _input.text = q;
    } finally {
      if (mounted) setState(() => _pending = null);
      _toBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final canAsk =
        ref.watch(sessionProvider).value?.hasPerm('app:kb:ask') ?? false;
    final chats =
        ref.watch(_chatsProvider(widget.kbId)).value ?? const <KbChat>[];
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: chats.isEmpty && _pending == null
              ? ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const SizedBox(height: 40),
                    Icon(
                      Icons.forum_outlined,
                      size: 48,
                      color: scheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '先在「资料」里加入笔记、课时或文档，然后在下面提问。',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.outline),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final q in ['帮我总结一下重点', '有哪些容易混淆的概念？', '出几道复习题'])
                          ActionChip(
                            label: Text(q),
                            onPressed: canAsk ? () => _ask(q) : null,
                          ),
                      ],
                    ),
                  ],
                )
              : ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  children: [
                    for (final c in chats) ...[
                      _Question(c.question),
                      _Answer(chat: c),
                    ],
                    if (_pending != null) ...[
                      _Question(_pending!),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '正在查找资料并思考…',
                              style: TextStyle(color: scheme.outline),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        if (canAsk)
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border(top: BorderSide(color: AppColors.borderOf(context))),
            ),
            child: SafeArea(
              top: false,
              child: PageContent(
                maxWidth: 880,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _ask(),
                        decoration: const InputDecoration(
                          hintText: '基于知识库资料提问，支持多轮追问…',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _pending == null ? _ask : null,
                      icon: const Icon(Icons.send_rounded, size: 20),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Question extends StatelessWidget {
  const _Question(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: const BoxConstraints(maxWidth: 560),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: SelectableText(text),
    ),
  );
}

class _Answer extends StatelessWidget {
  const _Answer({required this.chat});
  final KbChat chat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10, right: 24),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: scheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'AI 回答',
                  style: TextStyle(fontSize: 12, color: scheme.outline),
                ),
              ],
            ),
            const SizedBox(height: 6),
            AppMarkdown(data: chat.answer),
            if (chat.citations.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('出处', style: TextStyle(fontSize: 12, color: scheme.outline)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in chat.citations)
                    ActionChip(
                      avatar: Icon(
                        c.anchor['time_ms'] != null
                            ? Icons.play_circle_outline_rounded
                            : c.anchor['page'] != null
                            ? Icons.description_outlined
                            : c.kind == 'note'
                            ? Icons.sticky_note_2_outlined
                            : Icons.insert_drive_file_outlined,
                        size: 16,
                      ),
                      label: Text(
                        '[${c.n}] ${c.title}${c.where.isEmpty ? '' : ' · ${c.where}'}',
                        overflow: TextOverflow.ellipsis,
                      ),
                      tooltip: c.snippet,
                      onPressed: () {
                        final r = c.route;
                        if (r != null) {
                          context.push(r);
                        } else {
                          showDialog<void>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(c.title),
                              content: Text(c.snippet),
                            ),
                          );
                        }
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------- 资料 ----------------

class _SourcesTab extends ConsumerStatefulWidget {
  const _SourcesTab({required this.kbId});
  final int kbId;

  @override
  ConsumerState<_SourcesTab> createState() => _SourcesTabState();
}

class _SourcesTabState extends ConsumerState<_SourcesTab> {
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  Future<void> _add(Json body) async {
    try {
      await _api.post<Json>('/kb/${widget.kbId}/sources', body);
      ref.invalidate(kbProvider(widget.kbId));
      ref.read(aiTasksVersionProvider.notifier).bump();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _addNote() async {
    final page = await _api.get<Json>('/notes', query: {'size': 100});
    if (!mounted) return;
    final notes = page['items'] as List;
    final picked = await _pick<Json>('选择笔记', [
      for (final n in notes)
        (
          n as Json,
          (n['title'] as String).isNotEmpty
              ? n['title'] as String
              : (n['content_md'] as String).split('\n').first,
          n['course_title'] as String? ?? '收件箱',
        ),
    ]);
    if (picked != null) await _add({'kind': 'note', 'note_id': picked['id']});
  }

  Future<void> _addLesson() async {
    final courses = [
      for (final c in await _api.get<List<dynamic>>('/courses/mine'))
        Course.fromJson(c as Json),
    ];
    if (!mounted) return;
    final course = await _pick<Course>('选择课程', [
      for (final c in courses) (c, c.title, '${c.lessonCount} 个课时'),
    ]);
    if (course == null) return;
    final detail = Course.fromJson(
      await _api.get<Json>('/courses/${course.id}'),
    );
    final lessons =
        [
              for (final it in detail.items)
                ...(it.kind == ItemKind.chapter ? it.children : [it]),
            ]
            .where(
              (it) =>
                  it.kind == ItemKind.video ||
                  it.kind == ItemKind.doc ||
                  it.kind == ItemKind.text,
            )
            .toList();
    if (!mounted) return;
    final it = await _pick<CourseItem>('选择课时（视频需要先生成字幕）', [
      for (final l in lessons) (l, l.title, l.kind.label),
    ]);
    if (it != null) await _add({'kind': 'item', 'item_id': it.id});
  }

  Future<void> _addFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'doc',
        'docx',
        'ppt',
        'pptx',
        'txt',
        'md',
      ],
    );
    for (final f in files) {
      try {
        final id = await ref.read(coursesApiProvider).upload(f);
        await _add({'kind': 'file', 'file_id': id});
      } catch (e) {
        if (mounted) showError(context, e);
      }
    }
  }

  Future<T?> _pick<T>(String title, List<(T, String, String)> options) =>
      showModalBottomSheet<T>(
        context: context,
        showDragHandle: true,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (ctx) => SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.6,
          child: ListView(
            children: [
              ListTile(
                title: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (options.isEmpty) const ListTile(title: Text('没有可选的内容')),
              for (final o in options)
                ListTile(
                  title: Text(
                    o.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(o.$3),
                  onTap: () => Navigator.pop(ctx, o.$1),
                ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final canEdit =
        ref.watch(sessionProvider).value?.hasPerm('app:kb:edit') ?? false;
    final async = ref.watch(kbProvider(widget.kbId));
    final scheme = Theme.of(context).colorScheme;
    // 有资料在处理时每 3 秒刷新一次
    final busy = async.value?.sources.any((s) => s.busy) ?? false;
    _poll?.cancel();
    if (busy) {
      _poll = Timer(
        const Duration(seconds: 3),
        () => ref.invalidate(kbProvider(widget.kbId)),
      );
    }

    return Scaffold(
      floatingActionButton: canEdit
          ? PopupMenuButton<String>(
              onSelected: (v) => {
                'note': _addNote,
                'lesson': _addLesson,
                'file': _addFile,
              }[v]!(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'note',
                  child: ListTile(
                    leading: Icon(Icons.sticky_note_2_outlined),
                    title: Text('我的笔记'),
                  ),
                ),
                PopupMenuItem(
                  value: 'lesson',
                  child: ListTile(
                    leading: Icon(Icons.school_outlined),
                    title: Text('课时（字幕 / 教案）'),
                  ),
                ),
                PopupMenuItem(
                  value: 'file',
                  child: ListTile(
                    leading: Icon(Icons.upload_file_rounded),
                    title: Text('上传文档'),
                  ),
                ),
              ],
              child: const AppFab(
                onPressed: null,
                icon: Icon(Icons.add_rounded),
                label: '添加资料',
              ),
            )
          : null,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (kb) => kb.sources.isEmpty
            ? Center(
                child: Text(
                  '还没有资料，点右下角添加',
                  style: TextStyle(color: scheme.outline),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                children: [
                  for (final s in kb.sources)
                    Card(
                      child: ListTile(
                        leading: Icon(switch (s.kind) {
                          'note' => Icons.sticky_note_2_outlined,
                          'item' => Icons.school_outlined,
                          _ => Icons.insert_drive_file_outlined,
                        }, color: scheme.primary),
                        title: Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          s.busy
                              ? '处理中…'
                              : s.status == 'failed'
                              ? '失败：${s.error}'
                              : '${s.chunkCount} 段 · ${s.charCount} 字',
                          style: TextStyle(
                            color: s.status == 'failed' ? scheme.error : null,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: canEdit
                            ? PopupMenuButton<String>(
                                onSelected: (v) async {
                                  try {
                                    if (v == 'retry') {
                                      await _api.post<Json>(
                                        '/kb/${widget.kbId}/sources/${s.id}/retry',
                                      );
                                      ref.read(aiTasksVersionProvider.notifier).bump();
                                    }
                                    if (v == 'delete') {
                                      await _api.delete<void>(
                                        '/kb/${widget.kbId}/sources/${s.id}',
                                      );
                                    }
                                    ref.invalidate(kbProvider(widget.kbId));
                                  } catch (e) {
                                    if (context.mounted) showError(context, e);
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (s.status == 'failed')
                                    const PopupMenuItem(
                                      value: 'retry',
                                      child: Text('重试'),
                                    ),
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('移出知识库'),
                                  ),
                                ],
                              )
                            : (s.busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : null),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
