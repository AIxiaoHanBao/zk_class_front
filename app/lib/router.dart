import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/agreement.dart';
import 'features/offline/offline_page.dart';
import 'features/review/cards_page.dart';
import 'features/review/review_page.dart';
import 'features/auth/login_page.dart';
import 'features/auth/password_page.dart';
import 'features/auth/session.dart';
import 'features/classes/assignment_page.dart';
import 'features/classes/class_detail_page.dart';
import 'features/classes/classes_page.dart';
import 'features/kb/kb_pages.dart';
import 'features/common/splash_page.dart';
import 'features/courses/ai_reports.dart';
import 'features/engagement/ai_tasks_page.dart';
import 'features/engagement/focus_page.dart' as focus;
import 'features/engagement/notifications_page.dart';
import 'features/courses/course_detail_page.dart';
import 'features/courses/courses_page.dart';
import 'features/courses/lesson_page.dart';
import 'features/notes/note_editor_page.dart';
import 'features/plan/plan_chat_page.dart';
import 'features/plan/plan_page.dart';
import 'features/plan/plan_settings_page.dart';
import 'features/notes/notes_page.dart';
import 'features/home/home_page.dart';
import 'features/member/member_page.dart';
import 'features/member/storage_page.dart';
import 'features/me/me_page.dart';
import 'features/shell/app_shell.dart';

/// App 内已经实现的入口页面。后台「菜单管理」配置的入口 path 需要在这里有对应页面才会显示。
final Map<String, WidgetBuilder> appPages = {
  '/home': (_) => const HomePage(),
  '/courses': (_) => const CoursesPage(),
  '/notes': (_) => const NotesPage(),
  '/plan': (_) => const PlanPage(),
  '/classes': (_) => const ClassesPage(),
  '/kb': (_) => const KbListPage(),
  '/me': (_) => const MePage(),
};

/// 入口下的二级页面（仍在主框架里，底部导航保持高亮）
final Map<String, List<RouteBase>> appSubRoutes = {
  '/courses': [
    GoRoute(
      path: ':id',
      builder: (_, s) => CourseDetailPage(id: int.parse(s.pathParameters['id']!)),
      routes: [
        GoRoute(
          path: 'focus',
          builder: (_, s) => FocusPage(
            courseId: int.parse(s.pathParameters['id']!),
            graph: s.uri.queryParameters['tab'] == 'graph',
          ),
        ),
        // 学习页；?t=毫秒 从笔记里的时间链接跳进来
        GoRoute(
          path: 'items/:itemId',
          builder: (_, s) => LessonPage(
            courseId: int.parse(s.pathParameters['id']!),
            itemId: int.parse(s.pathParameters['itemId']!),
            startMs: int.tryParse(s.uri.queryParameters['t'] ?? ''),
            startPage: int.tryParse(s.uri.queryParameters['p'] ?? ''),
          ),
        ),
      ],
    ),
  ],
  '/classes': [
    GoRoute(
      path: ':id',
      builder: (_, s) => ClassDetailPage(id: int.parse(s.pathParameters['id']!)),
      routes: [
        GoRoute(
          path: 'assignments/:aid',
          builder: (_, s) => AssignmentPage(
            classId: int.parse(s.pathParameters['id']!),
            assignmentId: int.parse(s.pathParameters['aid']!),
          ),
        ),
      ],
    ),
  ],
  '/kb': [
    GoRoute(
      path: ':id',
      builder: (_, s) => KbDetailPage(
        id: int.parse(s.pathParameters['id']!),
        initialTab: s.uri.queryParameters['tab'] == 'sources' ? 1 : 0,
      ),
    ),
  ],
  '/home': [
    GoRoute(path: 'notifications', builder: (_, _) => const NotificationsPage()),
    GoRoute(
      path: 'ai-tasks',
      builder: (_, s) => AiTasksPage(initialFilter: s.uri.queryParameters['status']),
    ),
    // 今日复习；?course= 只复习一门课
    GoRoute(
      path: 'review',
      builder: (_, s) => ReviewPage(courseId: int.tryParse(s.uri.queryParameters['course'] ?? '')),
    ),
    GoRoute(
      path: 'cards',
      builder: (_, s) => CardsPage(
        courseId: int.tryParse(s.uri.queryParameters['course'] ?? ''),
        itemId: int.tryParse(s.uri.queryParameters['item'] ?? ''),
      ),
    ),
  ],
  '/me': [
    GoRoute(path: 'member', builder: (_, _) => const MemberPage()),
    GoRoute(path: 'storage', builder: (_, _) => const StoragePage()),
    GoRoute(path: 'offline', builder: (_, _) => const OfflinePage()),
  ],
  '/plan': [
    // 专注 / 番茄钟：?minutes=&course=&item=&slot=&title=（从提醒「只学 10 分钟」进来时带上）
    GoRoute(
      path: 'focus',
      builder: (_, s) {
        final q = s.uri.queryParameters;
        return focus.FocusPage(
          minutes: int.tryParse(q['minutes'] ?? ''),
          courseId: int.tryParse(q['course'] ?? ''),
          itemId: int.tryParse(q['item'] ?? ''),
          slotId: int.tryParse(q['slot'] ?? ''),
          title: q['title'],
        );
      },
    ),
    GoRoute(path: 'chat', builder: (_, _) => const PlanChatPage()),
    GoRoute(path: 'settings', builder: (_, _) => const PlanSettingsPage()),
  ],
  '/notes': [
    GoRoute(path: 'new', builder: (_, _) => const NoteEditorPage()),
    GoRoute(path: ':id', builder: (_, s) => NoteEditorPage(id: int.parse(s.pathParameters['id']!))),
  ],
};

String _firstPage(Me me) {
  for (final m in me.menus) {
    if (appPages.containsKey(m.path)) return m.path;
  }
  return '/me';
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final loc = state.matchedLocation;
      // 启动时先去 splash 等登录状态，把原地址带上，加载完再回去（Web 刷新、深链接不丢页面）
      if (!session.hasValue) {
        if (loc == '/splash') return null;
        return Uri(path: '/splash', queryParameters: {'from': state.uri.toString()}).toString();
      }
      final me = session.value;
      if (loc == '/agreement') return null; // 协议登录前后都能看
      if (me == null) return loc == '/login' ? null : '/login';
      // 初始密码：先改密码，改完再去别的页面
      if (me.mustChangePassword) return loc == '/password' ? null : '/password';
      if (loc == '/password') return null;
      bool allowed(String path) => path == '/me' || me.menus.any((m) => path.startsWith(m.path));
      if (loc == '/login' || loc == '/splash') {
        final from = state.uri.queryParameters['from'];
        return from != null && allowed(Uri.parse(from).path) ? from : _firstPage(me);
      }
      // 没有被授权的入口直接跳走（「我的」始终可用）
      return allowed(loc) ? null : _firstPage(me);
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(path: '/agreement', builder: (_, _) => const AgreementPage()),
      GoRoute(path: '/password', builder: (_, _) => const PasswordPage()),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          for (final e in appPages.entries)
            GoRoute(
              path: e.key,
              pageBuilder: (context, _) => NoTransitionPage(child: Builder(builder: e.value)),
              routes: appSubRoutes[e.key] ?? const [],
            ),
        ],
      ),
    ],
  );
});
