import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../courses/courses_page.dart' show showError;
import 'downloads.dart';

/// 学习页右上角：下载视频离线看 / 下载进度 / 已下载（点了可以删除）
class DownloadButton extends ConsumerWidget {
  const DownloadButton({
    super.key,
    required this.courseId,
    required this.itemId,
    required this.title,
    this.courseTitle = '',
  });
  final int courseId;
  final int itemId;
  final String title;
  final String courseTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(downloadsProvider);
    final dl = ref.read(downloadsProvider.notifier);
    final p = s.progress[itemId];
    final done = s.done[itemId];
    if (p != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(value: p > 0 ? p : null, strokeWidth: 2.5),
        ),
      );
    }
    if (done != null) {
      return IconButton(
        tooltip: '已下载（${formatBytes(done.size)}）',
        icon: Icon(Icons.download_done_rounded, color: Theme.of(context).colorScheme.primary),
        onPressed: () async {
          final del = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('已下载'),
              content: Text('这个视频已经存在手机里（${formatBytes(done.size)}），没网也能看。删除下载可以腾出空间。'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除下载')),
                FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('好的')),
              ],
            ),
          );
          if (del == true) await dl.remove(itemId);
        },
      );
    }
    return IconButton(
      tooltip: '下载到手机，离线观看',
      icon: const Icon(Icons.download_rounded),
      onPressed: () async {
        try {
          await dl.download(courseId: courseId, itemId: itemId, title: title, courseTitle: courseTitle);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('下载好了，没网时也能看这个视频')));
          }
        } catch (e) {
          if (context.mounted) showError(context, e);
        }
      },
    );
  }
}
