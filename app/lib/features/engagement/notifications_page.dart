import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../courses/courses_page.dart';
import 'engagement_api.dart';

/// 消息中心：学习提醒和鼓励
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return '刚刚';
  if (d.inHours < 1) return '${d.inMinutes} 分钟前';
  if (d.inDays < 1) return '${d.inHours} 小时前';
  if (d.inDays < 7) return '${d.inDays} 天前';
  return '${t.month}月${t.day}日';
}

/// 打开一条通知：标记已读、上报「点开了提醒」、跳到对应页面
Future<void> openNotification(BuildContext context, WidgetRef ref, AppNotification n) async {
  final api = ref.read(engagementApiProvider);
  ref
      .read(eventReporterProvider)
      .add(
        'reminder_open',
        slotId: n.slotId,
        courseId: n.courseId,
        itemId: n.itemId,
        meta: {'notification_id': n.id},
      );
  try {
    await api.markRead([n.id]);
    final pushId = n.payload['push_id'] as int?;
    if (pushId != null) {
      await ref.read(apiClientProvider).post<Object?>('/pushes/$pushId/open'); // 推送效果回流
    }
  } catch (_) {}
  ref.invalidate(unreadProvider);
  if (context.mounted) await context.push(notificationRoute(n));
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  List<AppNotification>? _items;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (u, list) = await ref.read(engagementApiProvider).notifications();
      if (mounted) {
        setState(() {
          _unread = u;
          _items = list;
        });
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('消息'),
        actions: [
          if (_unread > 0)
            TextButton(
              onPressed: () async {
                await ref.read(engagementApiProvider).markRead();
                ref.invalidate(unreadProvider);
                await _load();
              },
              child: const Text('全部已读'),
            ),
        ],
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: items.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 120),
                        Icon(Icons.notifications_none_rounded, size: 48, color: cs.outline),
                        const SizedBox(height: 8),
                        Text(
                          '还没有消息',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.outline),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
                      itemBuilder: (_, i) {
                        final n = items[i];
                        final encourage = n.kind == 'encourage';
                        final member = n.kind == 'member';
                        final push = n.kind == 'push';
                        final cls = n.kind == 'class';
                        final review = n.kind == 'review';
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: (encourage ? cs.tertiary : cs.primary).withValues(
                              alpha: 0.15,
                            ),
                            child: Icon(
                              review
                                  ? Icons.style_rounded
                                  : cls
                                  ? Icons.groups_rounded
                                  : push
                                  ? Icons.recommend_rounded
                                  : member
                                  ? Icons.workspace_premium_rounded
                                  : encourage
                                  ? Icons.favorite_rounded
                                  : (n.level >= 2 ? Icons.alarm_rounded : Icons.schedule_rounded),
                              color: encourage ? cs.tertiary : cs.primary,
                            ),
                          ),
                          title: Text(
                            n.title,
                            style: TextStyle(
                              fontWeight: n.read ? FontWeight.normal : FontWeight.w600,
                            ),
                          ),
                          subtitle: Text('${n.body}\n${timeAgo(n.createdAt)}'),
                          isThreeLine: true,
                          trailing: n.read
                              ? null
                              : Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: cs.error,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                          onTap: () async {
                            await openNotification(context, ref, n);
                            await _load();
                          },
                        );
                      },
                    ),
            ),
    );
  }
}
