import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../core/icons.dart';
import '../../router.dart';
import '../auth/session.dart';

/// 主框架：入口由后台菜单配置决定。手机用底部导航，宽屏（Web / 平板）用侧边导航。
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value;
    final menus = (me?.menus ?? const <AppMenu>[]).where((m) => appPages.containsKey(m.path)).toList();
    if (menus.length < 2) return Scaffold(body: child);

    final index = menus.indexWhere((m) => location.startsWith(m.path)).clamp(0, menus.length - 1);
    void go(int i) => context.go(menus[i].path);
    final wide = MediaQuery.sizeOf(context).width >= 840;

    if (wide) {
      return Scaffold(
        body: Row(children: [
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
        ]),
      );
    }

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: go,
        destinations: [
          for (final m in menus)
            NavigationDestination(
              icon: Icon(menuIcon(m.icon)),
              selectedIcon: Icon(menuIcon(m.icon, selected: true)),
              label: m.name,
            ),
        ],
      ),
    );
  }
}
