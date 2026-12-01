import 'package:cupertino_ui/cupertino_ui.dart';
// Material / Cupertino 的本地化已迁到 material_ui / cupertino_ui，这里只取通用 Widgets 本地化
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_root.dart';
import 'core/brand.dart';
import 'core/theme.dart';
import 'router.dart';

void main() {
  // Web：push 进入的页面（课程详情、学习页、笔记）也更新地址栏，刷新和分享链接不丢页面
  GoRouter.optionURLReflectsImperativeAPIs = true;
  runApp(const AppRoot(child: KcApp()));
}

class KcApp extends ConsumerWidget {
  const KcApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: kBrandName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        FlutterQuillLocalizations.delegate, // 笔记编辑器（链接菜单等）
      ],
    );
  }
}
