import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('笔记')),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () async {
                await context.push('/notes/new');
                ref.invalidate(notesProvider);
              },
              icon: const Icon(Icons.edit_rounded),
              label: const Text('新建笔记'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(notesProvider(_q).future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          children: [
            Row(children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('全部')),
                  ButtonSegment(value: true, label: Text('收件箱')),
                ],
                selected: {_inbox},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _inbox = s.first),
              ),
            ]),
            const SizedBox(height: 10),
            SearchBar(
              hintText: '搜索笔记',
              leading: const Icon(Icons.search_rounded),
              elevation: const WidgetStatePropertyAll(0),
              onSubmitted: (v) => setState(() => _keyword = v.trim()),
            ),
            const SizedBox(height: 12),
            ...async.when(
              loading: () => [const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))],
              error: (e, _) => [Center(child: Text('$e'))],
              data: (list) => list.isEmpty
                  ? [
                      Padding(
                        padding: const EdgeInsets.only(top: 64),
                        child: Column(children: [
                          Icon(Icons.sticky_note_2_outlined, size: 56, color: scheme.primary.withValues(alpha: 0.6)),
                          const SizedBox(height: 12),
                          Text(
                            _inbox ? '收件箱是空的\n首页「快速笔记」记下的内容会先放在这里' : '还没有笔记\n看视频时点「记笔记」，或者右下角新建',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: scheme.outline),
                          ),
                        ]),
                      ),
                    ]
                  : [for (final n in list) _NoteCard(note: n, onChanged: () => ref.invalidate(notesProvider))],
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
    final where = [
      if (note.courseTitle != null) note.courseTitle!,
      if (note.itemTitle != null) note.itemTitle!,
      if (note.anchorMs != null) formatMs(note.anchorMs!),
      if (note.anchorPage != null) '第 ${note.anchorPage} 页',
    ];
    final body = note.snippet;
    final u = note.updatedAt;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await context.push('/notes/${note.id}');
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (note.source == 'ai') ...[
                Icon(Icons.auto_awesome_rounded, size: 16, color: scheme.tertiary),
                const SizedBox(width: 4),
              ],
              Expanded(child: Text(note.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall)),
              // 离线时改的、还没同步到服务器
              if (note.pending) ...[
                Icon(Icons.cloud_upload_outlined, size: 14, color: scheme.tertiary),
                const SizedBox(width: 2),
                Text('待同步', style: theme.textTheme.bodySmall?.copyWith(color: scheme.tertiary)),
                const SizedBox(width: 8),
              ],
              Text('${u.month}-${u.day} ${u.hour.toString().padLeft(2, '0')}:${u.minute.toString().padLeft(2, '0')}',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline)),
            ]),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(body, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 8),
            Text(
              where.isEmpty ? '收件箱' : where.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary),
            ),
          ]),
        ),
      ),
    );
  }
}
