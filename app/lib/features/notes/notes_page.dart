import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_fab.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../auth/session.dart';
import 'notes_api.dart';

/// 笔记页：全部笔记 / 快速笔记收件箱（没挂课程的），支持搜索
class NotesPage extends ConsumerStatefulWidget {
  const NotesPage({super.key});

  @override
  ConsumerState<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends ConsumerState<NotesPage> {
  bool _inbox = false;
  String _keyword = '';

  NotesQuery get _q => NotesQuery(inbox: _inbox, keyword: _keyword);

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(sessionProvider).value?.hasPerm('app:note:edit') ?? false;
    final async = ref.watch(notesProvider(_q));

    return Scaffold(
      appBar: AppBar(title: const Text('笔记')),
      floatingActionButton: canEdit
          ? AppFab(
              onPressed: () async {
                hapticTap();
                await context.push('/notes/new');
                ref.invalidate(notesProvider);
              },
              icon: const Icon(Icons.edit_rounded),
              label: '新建笔记',
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(notesProvider(_q).future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
          children: [
            PageContent(
              maxWidth: 1080,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, icon: Icon(Icons.notes_rounded, size: 16), label: Text('全部笔记')),
                          ButtonSegment(value: true, icon: Icon(Icons.inbox_rounded, size: 16), label: Text('收件箱')),
                        ],
                        selected: {_inbox},
                        showSelectedIcon: false,
                        onSelectionChanged: (s) {
                          hapticSelect();
                          setState(() => _inbox = s.first);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClearableSearchBar(
                    hintText: '搜索笔记标题或正文内容',
                    onSearch: (v) => setState(() => _keyword = v),
                  ),
                  const SizedBox(height: 14),
                  ...async.when(
                    loading: () => const [
                      Padding(padding: EdgeInsets.only(top: 64), child: Center(child: CircularProgressIndicator())),
                    ],
                    error: (e, _) => [
                      ErrorStateView(message: '$e', onRetry: () => ref.invalidate(notesProvider(_q))),
                    ],
                    data: (list) => list.isEmpty
                        ? [
                            EmptyStateView(
                              icon: _inbox ? Icons.inbox_outlined : Icons.sticky_note_2_outlined,
                              color: AppColors.indigo,
                              title: _keyword.isNotEmpty
                                  ? '未找到「$_keyword」相关笔记'
                                  : (_inbox ? '收件箱空空如也' : '还没有写下笔记'),
                              message: _keyword.isNotEmpty
                                  ? '试试其他关键词，或切换到「全部笔记」查看'
                                  : (_inbox
                                      ? '首页「快速笔记」记录的灵感会先保存在这里，方便稍后归类到对应课程'
                                      : '看视频时随时点「记笔记」或「截帧」，也可以点击下方按钮开始记录'),
                              action: canEdit && _keyword.isEmpty
                                  ? FilledButton.tonalIcon(
                                      onPressed: () async {
                                        await context.push('/notes/new');
                                        ref.invalidate(notesProvider);
                                      },
                                      icon: const Icon(Icons.edit_rounded, size: 18),
                                      label: const Text('写第一篇笔记'),
                                    )
                                  : null,
                            ),
                          ]
                        : [
                            ResponsiveCards(
                              children: [
                                for (final n in list)
                                  _NoteCard(note: n, onChanged: () => ref.invalidate(notesProvider)),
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

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note, required this.onChanged});

  final Note note;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isAi = note.source == 'ai';
    final aiColor = AppColors.aiColorOf(context);
    final where = [
      if (note.courseTitle != null) note.courseTitle!,
      if (note.itemTitle != null) note.itemTitle!,
      if (note.anchorMs != null) formatMs(note.anchorMs!),
      if (note.anchorPage != null) 'P${note.anchorPage}',
    ];
    final body = note.snippet;
    final u = note.updatedAt;
    final timeStr = '${u.month}-${u.day} ${u.hour.toString().padLeft(2, '0')}:${u.minute.toString().padLeft(2, '0')}';

    return SoftCard(
      padding: const EdgeInsets.all(16),
      gradient: isAi ? AppColors.aiTintGradient(isDark) : null,
      borderColor: isAi ? aiColor.withValues(alpha: isDark ? 0.38 : 0.30) : null,
      onTap: () async {
        await context.push('/notes/${note.id}');
        onChanged();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (isAi) ...[
                StatusPill('AI 笔记', color: aiColor, icon: Icons.auto_awesome_rounded),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  note.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
                ),
              ),
              const SizedBox(width: 8),
              Text(timeStr, style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5, color: scheme.outline)),
            ],
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      where.isEmpty ? Icons.inbox_rounded : Icons.bookmark_border_rounded,
                      size: 14,
                      color: where.isEmpty ? scheme.outline : scheme.primary,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        where.isEmpty ? '快速笔记收件箱' : where.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: where.isEmpty ? scheme.outline : scheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (note.pending) ...[
                const SizedBox(width: 8),
                const StatusPill('待同步', color: AppColors.warning, icon: Icons.cloud_upload_outlined),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
