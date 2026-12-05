import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import 'outbox.dart';

/// 页面顶部的离线提示：连不上服务器时显示；还有没同步的修改时显示条数，点「同步」立刻发
class OfflineBar extends ConsumerWidget {
  const OfflineBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(networkStatusProvider);
    final pending = ref.watch(outboxProvider).length;
    // 同步完成的提示（另存了冲突版本时要告诉用户）
    ref.listen(syncResultProvider, (_, r) {
      if (r == null) return;
      final (n, conflicts) = r;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            conflicts > 0
                ? '已同步 $n 项离线修改；$conflicts 篇笔记在别的设备也改过，离线写的内容另存成了新笔记'
                : '已同步 $n 项离线修改',
          ),
        ),
      );
    });
    if (online && pending == 0) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = online ? AppColors.blue : AppColors.warning;
    final bg = accent.withValues(alpha: isDark ? 0.20 : 0.11);
    return Material(
      color: bg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 10, 6),
          child: Row(
            children: [
              Icon(online ? Icons.cloud_sync_rounded : Icons.cloud_off_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  online
                      ? '有 $pending 项离线修改等待同步'
                      : '离线模式：展示上次缓存内容${pending > 0 ? '，$pending 项修改联网后自动同步' : '，修改将在联网后同步'}',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: accent),
                ),
              ),
              if (pending > 0)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: accent,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => ref.read(outboxProvider.notifier).flush().then((r) {
                    if (r.$1 > 0) ref.read(syncResultProvider.notifier).set(r);
                  }),
                  child: const Text('立即同步'),
                ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () => context.push('/me/offline'),
                child: const Text('详情'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
