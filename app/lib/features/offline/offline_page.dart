import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'downloads.dart';
import 'outbox.dart';

/// 离线与下载：没同步的修改、下载到手机的视频
class OfflinePage extends ConsumerWidget {
  const OfflinePage({super.key});

  static String _label(Json o) => switch (o['op']) {
    'note_create' => '新建笔记「${_noteTitle(o)}」',
    'note_update' => '修改笔记「${_noteTitle(o)}」',
    'note_delete' => '删除一篇笔记',
    _ => o['label'] as String? ?? '一项修改',
  };

  static String _noteTitle(Json o) {
    final n = o['note'] as Json?;
    final t = (n?['title'] as String?)?.trim() ?? '';
    if (t.isNotEmpty) return t;
    final c = (n?['content_md'] as String? ?? '').trim().split('\n').first;
    return c.isEmpty ? '无标题' : (c.length > 16 ? '${c.substring(0, 16)}…' : c);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(networkStatusProvider);
    final ops = ref.watch(outboxProvider);
    final dl = ref.watch(downloadsProvider);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('离线与下载')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            child: ListTile(
              leading: Icon(
                online ? Icons.cloud_done_outlined : Icons.cloud_off_rounded,
                color: online ? cs.primary : cs.outline,
              ),
              title: Text(online ? '已连接' : '离线中'),
              subtitle: const Text('打开过的课程、课时、笔记和计划会存在本机，没网时也能看；离线时写的笔记、打的标记联网后自动同步。'),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('等待同步（${ops.length}）', style: tt.titleSmall),
              const Spacer(),
              if (ops.isNotEmpty)
                TextButton.icon(
                  onPressed: () => ref.read(outboxProvider.notifier).flush().then((r) {
                    if (r.$1 > 0) ref.read(syncResultProvider.notifier).set(r);
                  }),
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('立即同步'),
                ),
            ],
          ),
          if (ops.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('全部修改都已同步', style: TextStyle(color: cs.outline)),
            )
          else
            Card(
              child: Column(
                children: [
                  for (final o in ops)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.schedule_rounded, size: 20),
                      title: Text(_label(o)),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text('下载到手机的视频', style: tt.titleSmall),
              const Spacer(),
              if (dl.done.isNotEmpty) Text('共 ${formatBytes(dl.totalBytes)}', style: TextStyle(color: cs.outline)),
            ],
          ),
          if (!downloadsSupported)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('网页版不能下载视频；在手机 App 的学习页点右上角的下载按钮，没网时也能看。', style: TextStyle(color: cs.outline)),
            )
          else if (dl.done.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('还没有下载。在学习页点右上角的下载按钮。', style: TextStyle(color: cs.outline)),
            )
          else
            Card(
              child: Column(
                children: [
                  for (final e in dl.done.values)
                    ListTile(
                      leading: const Icon(Icons.play_circle_outline_rounded),
                      title: Text(e.title),
                      subtitle: Text('${e.courseTitle} · ${formatBytes(e.size)}'),
                      onTap: () => context.push('/courses/${e.courseId}/items/${e.itemId}'),
                      trailing: IconButton(
                        tooltip: '删除下载',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => ref.read(downloadsProvider.notifier).remove(e.itemId),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
