import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../auth/session.dart';
import '../engagement/stats_section.dart';
import 'schools.dart';

class MePage extends ConsumerWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    if (me == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final session = ref.read(sessionProvider.notifier);
    final gb = (me.storageQuotaBytes / (1024 * 1024 * 1024)).round();

    Future<void> setPrivacy({bool? ai, bool? push}) async {
      try {
        await session.updatePrivacy(allowAiAnalysis: ai, allowPersonalizedPush: push);
      } on ApiException catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: CircleAvatar(
                radius: 26,
                backgroundColor: scheme.primaryContainer,
                child: Text(me.displayName.characters.first, style: TextStyle(color: scheme.onPrimaryContainer)),
              ),
              title: Text(me.displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('@${me.username} · ${me.planName} · 存储 $gb GB'),
            ),
          ),
          const SizedBox(height: 12),
          const SchoolsSection(),
          const SizedBox(height: 16),
          if (me.hasPerm('app:plan:view')) ...[
            const StudyStatsCard(),
            const SizedBox(height: 16),
            const _Section('通知设置', [ReminderSettingsTiles()]),
            const SizedBox(height: 16),
          ],
          _Section('隐私与授权', [
            SwitchListTile(
              title: const Text('允许 AI 分析我的笔记和标记'),
              subtitle: const Text('用于生成个人笔记、侧重点总结、知识图谱、AI 排课和个性化鼓励'),
              value: me.allowAiAnalysis,
              onChanged: (v) => setPrivacy(ai: v),
            ),
            SwitchListTile(
              title: const Text('接收个性化推荐'),
              subtitle: const Text('根据学习情况推荐课程和学习方法'),
              value: me.allowPersonalizedPush,
              onChanged: (v) => setPrivacy(push: v),
            ),
            ListTile(
              title: const Text('用户协议与隐私说明'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/agreement'),
            ),
          ]),
          const SizedBox(height: 16),
          _Section('账号', [
            ListTile(
              leading: const Icon(Icons.cloud_download_outlined),
              title: const Text('离线与下载'),
              subtitle: const Text('没网时也能看打开过的内容，离线修改联网后同步'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/me/offline'),
            ),
            ListTile(
              leading: const Icon(Icons.workspace_premium_outlined),
              title: const Text('会员中心'),
              subtitle: const Text('兑换会员、存储用量、权益对比'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [Text(me.planName), const Icon(Icons.chevron_right_rounded)],
              ),
              onTap: () => context.push('/me/member'),
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined),
              title: const Text('AI 点数'),
              trailing: Text('剩余 ${me.quota.remaining}'),
            ),
            ListTile(
              leading: Icon(Icons.logout_rounded, color: scheme.error),
              title: Text('退出登录', style: TextStyle(color: scheme.error)),
              onTap: () => session.logout(),
            ),
          ]),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(left: 8, bottom: 8),
        child: Text(title, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 13)),
      ),
      Card(child: Column(children: children)),
    ]);
  }
}
