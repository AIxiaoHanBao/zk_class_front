import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_root.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../auth/session.dart';

/// 我加入的学校（带我在每个学校里的角色）
final myTenantsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) async => (await ref.read(apiClientProvider).get<List<dynamic>>('/tenants/mine')).cast<Json>(),
);

/// 切换学校：记住选择，整个 App 重新加载（课程广场、班级、提醒配置都按新学校来）
Future<void> switchTenant(BuildContext context, WidgetRef ref, int? id) async {
  await ref.read(tokenStorageProvider).setTenant(id);
  if (context.mounted) AppRoot.restart(context);
}

/// 选择学校的底部弹窗
Future<void> showSchoolSwitcher(BuildContext context, WidgetRef ref) async {
  final me = ref.read(sessionProvider).value;
  if (me == null) return;
  final cs = Theme.of(context).colorScheme;
  final picked = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('切换学校', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          ),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('个人空间'),
            subtitle: const Text('不属于任何学校的课程和班级'),
            trailing: me.tenant == null ? Icon(Icons.check_rounded, color: cs.primary) : null,
            onTap: () => Navigator.pop(ctx, 0),
          ),
          for (final t in me.tenants)
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: Text(t.name),
              trailing: me.tenant?.id == t.id ? Icon(Icons.check_rounded, color: cs.primary) : null,
              onTap: () => Navigator.pop(ctx, t.id),
            ),
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: const Text('加入学校'),
            onTap: () => Navigator.pop(ctx, -1),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  if (picked == -1) {
    await joinSchool(context, ref);
  } else if (picked != (me.tenant?.id ?? 0)) {
    await switchTenant(context, ref, picked == 0 ? null : picked);
  }
}

/// 用学校邀请码加入学校，加入后直接切换过去
Future<void> joinSchool(BuildContext context, WidgetRef ref) async {
  final code = TextEditingController();
  final remark = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('加入学校'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: code,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: '学校邀请码', hintText: '6 位，向老师或学校管理员要'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: remark,
            decoration: const InputDecoration(labelText: '学号 / 姓名（可选）', hintText: '方便学校核对身份'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('加入')),
      ],
    ),
  );
  if (ok != true) return;
  try {
    final t = await ref.read(apiClientProvider).post<Json>('/tenants/join', {
      'code': code.text.trim(),
      'remark': remark.text.trim(),
    });
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已加入「${t['name']}」')));
    await switchTenant(context, ref, t['id'] as int);
  } on ApiException catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// 「我的」页里的学校卡片：当前学校、我在各学校的身份、加入 / 切换 / 退出
class SchoolsSection extends ConsumerWidget {
  const SchoolsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    if (me == null) return const SizedBox.shrink();
    final mine = ref.watch(myTenantsProvider).value ?? const [];
    final cs = Theme.of(context).colorScheme;

    Future<void> leave(Json t) async {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('退出「${t['name']}」？'),
          content: const Text('退出后看不到这个学校的课程和班级，个人笔记和学习记录不受影响。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('退出')),
          ],
        ),
      );
      if (yes != true) return;
      try {
        await ref.read(apiClientProvider).post<Object?>('/tenants/${t['id']}/leave');
        if (!context.mounted) return;
        if (me.tenant?.id == t['id']) {
          await switchTenant(context, ref, null);
        } else {
          ref.invalidate(myTenantsProvider);
          await ref.read(sessionProvider.notifier).reload();
        }
      } on ApiException catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }

    return SoftCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: IconBadge(
              icon: me.tenant == null ? Icons.person_outline_rounded : Icons.school_rounded,
              color: me.tenant == null ? cs.primary : AppColors.indigo,
              boxSize: 36,
              size: 19,
            ),
            title: Text(me.tenant?.name ?? '个人空间', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('当前学习空间'),
            trailing: FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(56, 34),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => showSchoolSwitcher(context, ref),
              child: const Text('切换', style: TextStyle(fontSize: 13)),
            ),
          ),
          if (mine.isNotEmpty) const Divider(height: 1, indent: 16, endIndent: 16),
          for (final t in mine)
            ListTile(
              dense: true,
              leading: Icon(Icons.apartment_rounded, size: 18, color: cs.outline),
              title: Text(t['name'] as String),
              subtitle: Text((t['role_names'] as List).join('、')),
              trailing: PopupMenuButton<String>(
                onSelected: (v) => v == 'leave' ? leave(t) : switchTenant(context, ref, t['id'] as int),
                itemBuilder: (_) => [
                  if (me.tenant?.id != t['id']) const PopupMenuItem(value: 'switch', child: Text('切换到这个学校')),
                  const PopupMenuItem(value: 'leave', child: Text('退出学校')),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
            child: TextButton.icon(
              onPressed: () => joinSchool(context, ref),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('使用学校邀请码加入学校'),
            ),
          ),
        ],
      ),
    );
  }
}
