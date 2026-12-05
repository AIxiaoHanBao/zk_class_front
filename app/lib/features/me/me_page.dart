import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../auth/session.dart';
import '../engagement/ai_tasks_page.dart';
import '../engagement/stats_section.dart';
import 'schools.dart';

class MePage extends ConsumerWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    if (me == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final session = ref.read(sessionProvider.notifier);
    final gb = (me.storageQuotaBytes / (1024 * 1024 * 1024)).round();

    Future<void> setPrivacy({bool? ai, bool? push}) async {
      hapticSelect();
      try {
        await session.updatePrivacy(allowAiAnalysis: ai, allowPersonalizedPush: push);
      } on ApiException catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }

    Future<void> handleLogout() async {
      final yes = await confirmAction(
        context,
        title: '确认退出登录？',
        message: '退出后需要重新输入账号密码登录，未同步的本地离线数据请确保已完成同步。',
        confirmLabel: '退出登录',
        destructive: true,
      );
      if (yes) await session.logout();
    }

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          PageContent(
            maxWidth: 820,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 清透晨曦个人名片卡（与首页统一的柔和浅光质感）
                Container(
                  decoration: BoxDecoration(
                    gradient: isDark ? AppColors.heroDarkGradient : AppColors.heroGradient,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.borderOf(context)),
                    boxShadow: AppColors.softShadow(context, tint: AppColors.indigo),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned(
                        right: -30,
                        top: -35,
                        child: IgnorePointer(
                          child: Container(
                            width: 150,
                            height: 150,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  AppColors.indigo.withValues(alpha: isDark ? 0.20 : 0.12),
                                  AppColors.indigo.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: scheme.primary.withValues(alpha: isDark ? 0.25 : 0.12),
                                    border: Border.all(
                                      color: scheme.primary.withValues(alpha: isDark ? 0.45 : 0.28),
                                      width: 2,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    me.displayName.characters.first,
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? Colors.white : scheme.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              me.displayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.w700,
                                                color: isDark ? Colors.white : AppColors.navy,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          StatusPill(me.planName, color: AppColors.warning),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '@${me.username}',
                                        style: TextStyle(fontSize: 13, color: scheme.outline),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            // 三联速览指标栏
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : Colors.white.withValues(alpha: 0.82),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.borderOf(context)),
                              ),
                              child: Row(
                                children: [
                                  _ProfileStat(
                                    value: '${me.quota.remaining}',
                                    label: '剩余 AI 点数',
                                    onTap: () => context.push('/me/member'),
                                  ),
                                  Container(width: 1, height: 28, color: AppColors.borderOf(context)),
                                  _ProfileStat(
                                    value: '$gb GB',
                                    label: '存储额度',
                                    onTap: () => context.push('/me/storage'),
                                  ),
                                  Container(width: 1, height: 28, color: AppColors.borderOf(context)),
                                  _ProfileStat(
                                    value: me.tenant?.name ?? '个人空间',
                                    label: '当前空间',
                                    onTap: () => showSchoolSwitcher(context, ref),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const SchoolsSection(),
                const SizedBox(height: 16),
                if (me.hasPerm('app:plan:view')) ...[
                  const StudyStatsCard(),
                  const SizedBox(height: 16),
                  const _Section('通知与专注提醒', [ReminderSettingsTiles()]),
                  const SizedBox(height: 16),
                ],
                _Section('隐私与 AI 授权', [
                  SwitchListTile(
                    secondary: IconBadge(
                      icon: Icons.auto_awesome_rounded,
                      color: AppColors.aiColorOf(context),
                      boxSize: 34,
                      size: 18,
                    ),
                    title: const Text('允许 AI 分析我的笔记和标记'),
                    subtitle: const Text('用于生成个人笔记、侧重点总结、知识图谱、AI 排课与个性化鼓励'),
                    value: me.allowAiAnalysis,
                    onChanged: (v) => setPrivacy(ai: v),
                  ),
                  const Divider(indent: 62, endIndent: 16),
                  SwitchListTile(
                    secondary: const IconBadge(
                      icon: Icons.recommend_outlined,
                      color: AppColors.sky,
                      boxSize: 34,
                      size: 18,
                    ),
                    title: const Text('接收个性化推荐'),
                    subtitle: const Text('根据学习情况为你推荐匹配的课程与学习方法'),
                    value: me.allowPersonalizedPush,
                    onChanged: (v) => setPrivacy(push: v),
                  ),
                  const Divider(indent: 62, endIndent: 16),
                  ListTile(
                    leading: IconBadge(
                      icon: Icons.privacy_tip_outlined,
                      color: scheme.outline,
                      boxSize: 34,
                      size: 18,
                    ),
                    title: const Text('用户协议与隐私说明'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/agreement'),
                  ),
                ]),
                const SizedBox(height: 16),
                _Section('工具与账号', [
                  Builder(
                    builder: (_) {
                      final counts = ref.watch(aiTasksLiveProvider).value?.counts ?? const UserAiTaskCounts();
                      return ListTile(
                        leading: IconBadge(
                          icon: Icons.auto_awesome_rounded,
                          color: AppColors.aiColorOf(context),
                          boxSize: 34,
                          size: 18,
                        ),
                        title: const Text('AI 任务中心'),
                        subtitle: const Text('查看字幕、笔记、闪卡、图谱与入库的处理进度与重发'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (counts.attention > 0) ...[
                              StatusPill('${counts.attention} 需处理', color: AppColors.coral),
                              const SizedBox(width: 4),
                            ] else if (counts.active > 0) ...[
                              StatusPill('${counts.active} 处理中', color: AppColors.aiColorOf(context)),
                              const SizedBox(width: 4),
                            ],
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                        onTap: () => context.push('/home/ai-tasks'),
                      );
                    },
                  ),
                  const Divider(indent: 62, endIndent: 16),
                  ListTile(
                    leading: const IconBadge(
                      icon: Icons.cloud_download_outlined,
                      color: AppColors.success,
                      boxSize: 34,
                      size: 18,
                    ),
                    title: const Text('离线与下载管理'),
                    subtitle: const Text('管理离线缓存、已下载视频与待同步修改'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/me/offline'),
                  ),
                  const Divider(indent: 62, endIndent: 16),
                  ListTile(
                    leading: const IconBadge(
                      icon: Icons.workspace_premium_outlined,
                      color: AppColors.warning,
                      boxSize: 34,
                      size: 18,
                    ),
                    title: const Text('会员中心与兑换'),
                    subtitle: const Text('查看权益对比、存储用量与兑换码开通'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StatusPill(me.planName, color: AppColors.warning),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () => context.push('/me/member'),
                  ),
                  const Divider(indent: 62, endIndent: 16),
                  ListTile(
                    leading: IconBadge(
                      icon: Icons.key_outlined,
                      color: scheme.primary,
                      boxSize: 34,
                      size: 18,
                    ),
                    title: const Text('修改密码'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/password'),
                  ),
                  const Divider(indent: 62, endIndent: 16),
                  ListTile(
                    leading: IconBadge(
                      icon: Icons.logout_rounded,
                      color: scheme.error,
                      boxSize: 34,
                      size: 18,
                    ),
                    title: Text('退出登录', style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600)),
                    onTap: handleLogout,
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.value, required this.label, required this.onTap});

  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          hapticSelect();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Column(
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : AppColors.navy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: cs.outline),
              ),
            ],
          ),
        ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              color: Theme.of(context).colorScheme.outline,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
        ),
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: children),
        ),
      ],
    );
  }
}
