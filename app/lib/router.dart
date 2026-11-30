import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/login_page.dart';
import 'features/auth/session.dart';
import 'features/common/placeholder_page.dart';
import 'features/common/splash_page.dart';
import 'features/home/home_page.dart';
import 'features/me/me_page.dart';
import 'features/shell/app_shell.dart';

/// App 内已经实现的入口页面。后台「菜单管理」配置的入口 path 需要在这里有对应页面才会显示。
final Map<String, WidgetBuilder> appPages = {
  '/home': (_) => const HomePage(),
  '/courses': (_) => const PlaceholderPage(
        title: '课程',
        icon: Icons.school_outlined,
        message: '我的课程、课程广场、上传课程将在 M1 阶段实现',
      ),
  '/notes': (_) => const PlaceholderPage(
        title: '笔记',
        icon: Icons.edit_note_outlined,
        message: 'Markdown 笔记、快速笔记收件箱将在 M1 阶段实现',
      ),
  '/plan': (_) => const PlaceholderPage(
        title: '计划',
        icon: Icons.event_outlined,
        message: '课程表、AI 排课、番茄钟将在 M2 阶段实现',
      ),
  '/classes': (_) => const PlaceholderPage(
        title: '我的班级',
        icon: Icons.groups_outlined,
        message: '教师的班级与学生管理将在 M3 阶段实现',
      ),
  '/me': (_) => const MePage(),
};

String _firstPage(Me me) {
  for (final m in me.menus) {
    if (appPages.containsKey(m.path)) return m.path;
  }
  return '/me';
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, __) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final loc = state.matchedLocation;
      if (!session.hasValue) return loc == '/splash' ? null : '/splash'; // 加载中或出错
      final me = session.value;
      if (me == null) return loc == '/login' ? null : '/login';
      if (loc == '/login' || loc == '/splash') return _firstPage(me);
      // 没有被授权的入口直接跳走（「我的」始终可用）
      final allowed = loc == '/me' || me.menus.any((m) => loc.startsWith(m.path));
      return allowed ? null : _firstPage(me);
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashPage()),
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          for (final e in appPages.entries)
            GoRoute(
              path: e.key,
              pageBuilder: (context, _) => NoTransitionPage(child: Builder(builder: e.value)),
            ),
        ],
      ),
    ],
  );
});
