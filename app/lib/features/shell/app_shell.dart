import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/brand.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../router.dart';
import '../auth/agreement.dart';
import '../auth/session.dart';
import '../engagement/engagement_api.dart';
import '../engagement/focus_controller.dart';
import '../me/schools.dart';
import '../offline/offline_bar.dart';
import '../offline/outbox.dart';

bool _reconsentShowing = false;

/// 主框架：入口由后台菜单配置决定。手机用柔和底部导航 + 宫格「更多」抽屉，宽屏（Web / 平板）用精致侧边导航栏。
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  String _subtitleOf(String path) => switch (path) {
        '/home' => '今日进度与快捷入口',
        '/courses' => '个人课程与广场资源',
        '/notes' => '随手速记与 AI 整理',
        '/plan' => '日程排课与番茄专注',
        '/classes' => '班级课件、群聊与作业',
        '/kb' => '个人资料库溯源问答',
        '/me' => '学习统计、会员与设置',
        _ => '进入功能模块',
      };

  Color _accentOf(String path, ColorScheme cs) => switch (path) {
        '/kb' => AppColors.cyanDeep,
        '/plan' => AppColors.success,
        '/notes' => AppColors.indigo,
        '/classes' => AppColors.warning,
        _ => cs.primary,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    if (me != null) ref.read(eventReporterProvider).appOpen(); // 每次启动记一次（拖延检测用）
    if (me != null && !me.agreementAgreed && !_reconsentShowing) {
      // 老账号或协议更新后：请用户确认新版协议
      _reconsentShowing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (context.mounted) await showReconsent(context, ref, me);
        _reconsentShowing = false;
      });
    }
    final menus = (me?.menus ?? const <AppMenu>[]).where((m) => appPages.containsKey(m.path)).toList();
    ref.watch(outboxSyncProvider); // 离线修改自动同步
    final offlineVisible = !ref.watch(networkStatusProvider) || ref.watch(outboxProvider).isNotEmpty;
    final focusActive = ref.watch(focusProvider.select((s) => s.isActive));
    final showFocusBar = focusActive && !location.startsWith('/plan/focus');
    // 离线提示 + 全局常驻番茄专注计时条（切到任意页面持续显示，不中断计时）
    final bodyChild = Column(
      children: [
        const OfflineBar(),
        if (showFocusBar)
          MediaQuery.removePadding(
            context: context,
            removeTop: offlineVisible,
            child: GlobalFocusBar(location: location),
          ),
        Expanded(
          child: (showFocusBar || offlineVisible)
              ? MediaQuery.removePadding(context: context, removeTop: true, child: child)
              : child,
        ),
      ],
    );
    if (menus.length < 2) return Scaffold(body: bodyChild);

    final index = menus.indexWhere((m) => location.startsWith(m.path)).clamp(0, menus.length - 1);
    void go(int i) {
      hapticSelect();
      context.go(menus[i].path);
    }

    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 840;
    final extended = width >= 1120;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            Container(
              width: extended ? 216 : 86,
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(right: BorderSide(color: AppColors.borderOf(context))),
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    // 品牌标志区
                    Padding(
                      padding: EdgeInsets.fromLTRB(extended ? 18 : 12, 18, extended ? 16 : 12, 16),
                      child: extended
                          ? Row(
                              children: [
                                const BrandMark(size: 36),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        kBrandName,
                                        style: theme.textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 3,
                                          color: isDark ? Colors.white : AppColors.navy,
                                        ),
                                      ),
                                      Text(
                                        'AI 学习空间',
                                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 11, color: cs.outline),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : const Center(child: BrandMark(size: 38)),
                    ),
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.symmetric(horizontal: extended ? 12 : 10, vertical: 4),
                        children: [
                          for (int i = 0; i < menus.length; i++)
                            _SidebarItem(
                              label: menus[i].name,
                              icon: menuIcon(menus[i].icon),
                              selectedIcon: menuIcon(menus[i].icon, selected: true),
                              selected: i == index,
                              extended: extended,
                              onTap: () => go(i),
                            ),
                        ],
                      ),
                    ),
                    // 底部空间 / 账号快捷入口
                    if (me != null)
                      Padding(
                        padding: EdgeInsets.fromLTRB(extended ? 12 : 10, 8, extended ? 12 : 10, 14),
                        child: Material(
                          color: AppColors.softSurfaceOf(context),
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: me.tenants.isNotEmpty
                                ? () => showSchoolSwitcher(context, ref)
                                : () => context.go('/me'),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: extended ? 12 : 8,
                                vertical: 10,
                              ),
                              child: extended
                                  ? Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 16,
                                          backgroundColor: cs.primary.withValues(alpha: 0.16),
                                          child: Text(
                                            me.displayName.characters.first,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: cs.primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                me.displayName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                              ),
                                              Text(
                                                me.tenant?.name ?? me.planName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 11, color: cs.outline),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (me.tenants.isNotEmpty)
                                          Icon(Icons.unfold_more_rounded, size: 18, color: cs.outline),
                                      ],
                                    )
                                  : Center(
                                      child: CircleAvatar(
                                        radius: 16,
                                        backgroundColor: cs.primary.withValues(alpha: 0.16),
                                        child: Text(
                                          me.displayName.characters.first,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: cs.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(child: bodyChild),
          ],
        ),
      );
    }

    // 手机底栏最多 5 个：入口多时显示前 3 个 +「更多」+「我的」，其余放进「更多」宫格面板
    final meMenu = menus.where((m) => m.path == '/me').firstOrNull;
    final others = menus.where((m) => m.path != '/me').toList();
    final overflow = menus.length > 5;
    final List<AppMenu> bar = overflow ? <AppMenu>[...others.take(3), ?meMenu] : menus;
    final more = overflow ? others.skip(3).toList() : const <AppMenu>[];
    final inMore = more.indexWhere((m) => location.startsWith(m.path));
    var barIndex = bar.indexWhere((m) => location.startsWith(m.path));
    if (overflow && barIndex >= 3) barIndex += 1; // 「我的」排在「更多」后面
    if (overflow && inMore >= 0) barIndex = 3; // 当前页在「更多」里：高亮「更多」
    final moreIdx = overflow ? 3 : -1;

    void openMore() {
      hapticSelect();
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('更多学习功能', style: theme.textTheme.titleMedium),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.15,
                  children: [
                    for (final m in more)
                      SoftCard(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        radius: 16,
                        shadow: false,
                        color: location.startsWith(m.path)
                            ? cs.primary.withValues(alpha: isDark ? 0.22 : 0.08)
                            : AppColors.softSurfaceOf(ctx),
                        borderColor: location.startsWith(m.path)
                            ? cs.primary.withValues(alpha: 0.4)
                            : AppColors.borderOf(ctx),
                        onTap: () {
                          Navigator.pop(ctx);
                          context.go(m.path);
                        },
                        child: Row(
                          children: [
                            IconBadge(
                              icon: menuIcon(m.icon, selected: location.startsWith(m.path)),
                              color: _accentOf(m.path, cs),
                              boxSize: 38,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    _subtitleOf(m.path),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, color: cs.outline),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final destinations = [
      for (final m in bar)
        NavigationDestination(
          icon: Icon(menuIcon(m.icon)),
          selectedIcon: Icon(menuIcon(m.icon, selected: true)),
          label: m.name,
        ),
    ];
    if (overflow) {
      destinations.insert(
        moreIdx,
        const NavigationDestination(
          icon: Icon(Icons.grid_view_rounded),
          selectedIcon: Icon(Icons.grid_view_rounded),
          label: '更多',
        ),
      );
    }
    final barMenus = [...bar];
    return Scaffold(
      body: bodyChild,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.borderOf(context))),
        ),
        child: NavigationBar(
          selectedIndex: barIndex.clamp(0, destinations.length - 1),
          onDestinationSelected: (i) {
            if (i == moreIdx) return openMore();
            hapticSelect();
            context.go(barMenus[overflow && i > moreIdx ? i - 1 : i].path);
          },
          destinations: destinations,
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = selected ? cs.primary.withValues(alpha: isDark ? 0.22 : 0.11) : Colors.transparent;
    final fg = selected ? cs.primary : cs.outline;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: extended ? 14 : 8,
              vertical: extended ? 12 : 10,
            ),
            child: extended
                ? Row(
                    children: [
                      Icon(selected ? selectedIcon : icon, size: 21, color: fg),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? cs.primary : cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(selected ? selectedIcon : icon, size: 22, color: fg),
                      const SizedBox(height: 3),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: fg,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
