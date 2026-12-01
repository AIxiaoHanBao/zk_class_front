import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../core/icons.dart';
import '../../router.dart';
import '../auth/agreement.dart';
import '../offline/offline_bar.dart';
import '../offline/outbox.dart';
import '../auth/session.dart';
import '../engagement/engagement_api.dart';

bool _reconsentShowing = false;

/// 主框架：入口由后台菜单配置决定。手机用底部导航，宽屏（Web / 平板）用侧边导航。
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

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
    final menus = (me?.menus ?? const <AppMenu>[])
        .where((m) => appPages.containsKey(m.path))
        .toList();
    ref.watch(outboxSyncProvider); // 离线修改自动同步
    // 离线 / 有没同步的修改时，页面顶部显示提示条
    final child = Column(children: [const OfflineBar(), Expanded(child: this.child)]);
    if (menus.length < 2) return Scaffold(body: child);

    final index = menus
        .indexWhere((m) => location.startsWith(m.path))
        .clamp(0, menus.length - 1);
    void go(int i) => context.go(menus[i].path);
    final wide = MediaQuery.sizeOf(context).width >= 840;

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: index,
              onDestinationSelected: go,
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: BrandMark(size: 40),
              ),
              destinations: [
                for (final m in menus)
                  NavigationRailDestination(
                    icon: Icon(menuIcon(m.icon)),
                    selectedIcon: Icon(menuIcon(m.icon, selected: true)),
                    label: Text(m.name),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      );
    }

    // 手机底栏最多 5 个：入口多时显示前 3 个 +「更多」+「我的」，其余放进「更多」
    final meMenu = menus.where((m) => m.path == '/me').firstOrNull;
    final others = menus.where((m) => m.path != '/me').toList();
    final overflow = menus.length > 5;
    final List<AppMenu> bar = overflow
        ? <AppMenu>[...others.take(3), ?meMenu]
        : menus;
    final more = overflow ? others.skip(3).toList() : const <AppMenu>[];
    final inMore = more.indexWhere((m) => location.startsWith(m.path));
    var barIndex = bar.indexWhere((m) => location.startsWith(m.path));
    if (overflow && barIndex >= 3) barIndex += 1; // 「我的」排在「更多」后面
    if (overflow && inMore >= 0) barIndex = 3; // 当前页在「更多」里：高亮「更多」
    final moreIdx = overflow ? 3 : -1;

    void openMore() => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in more)
              ListTile(
                leading: Icon(menuIcon(m.icon)),
                title: Text(m.name),
                selected: location.startsWith(m.path),
                onTap: () {
                  Navigator.pop(ctx);
                  context.go(m.path);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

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
          icon: Icon(Icons.apps_outlined),
          selectedIcon: Icon(Icons.apps_rounded),
          label: '更多',
        ),
      );
    }
    final barMenus = [...bar];
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: barIndex.clamp(0, destinations.length - 1),
        onDestinationSelected: (i) {
          if (i == moreIdx) return openMore();
          context.go(barMenus[overflow && i > moreIdx ? i - 1 : i].path);
        },
        destinations: destinations,
      ),
    );
  }
}
