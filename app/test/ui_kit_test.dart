import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/core/theme.dart';
import 'package:kc_app/core/ui.dart';
import 'package:kc_app/features/auth/login_page.dart';
import 'package:kc_app/features/notes/rich_editor.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('ClearableSearchBar：输入后显示清空与搜索按钮，点击清空重置', (tester) async {
    String? searched;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: ClearableSearchBar(
              hintText: '搜索课程',
              onSearch: (v) => searched = v,
            ),
          ),
        ),
      ),
    );

    expect(find.byTooltip('清空'), findsNothing);
    await tester.enterText(find.byType(TextField), '高等数学');
    await tester.pump();

    expect(find.byTooltip('清空'), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);

    await tester.tap(find.text('搜索'));
    await tester.pump();
    expect(searched, '高等数学');

    await tester.tap(find.byTooltip('清空'));
    await tester.pump();
    expect(searched, '');
    expect(find.byTooltip('清空'), findsNothing);
  });

  testWidgets('ResponsiveCards：窄屏单列、宽屏多列渲染无溢出（明暗双主题）', (tester) async {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      for (final size in const [Size(390, 844), Size(1280, 800)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  PageContent(
                    child: ResponsiveCards(
                      children: [
                        for (int i = 0; i < 4; i++)
                          SoftCard(
                            child: SectionHeader(
                              icon: Icons.auto_awesome_rounded,
                              title: '示例卡片 $i',
                              subtitle: '副标题内容说明',
                              trailing: const StatusPill('进行中', color: AppColors.blue),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('示例卡片 0'), findsOneWidget);
        expect(find.text('示例卡片 3'), findsOneWidget);
      }
    }
  });

  testWidgets('LoginPage：支持密码登录与注册模式流畅切换且无布局溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const LoginPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('立即登录'), findsOneWidget);

    await tester.tap(find.text('注册账号'));
    await tester.pumpAndSettle();
    expect(find.text('创建账号并开启学习'), findsOneWidget);
    expect(find.text('昵称（可选，用于展示）'), findsOneWidget);
  });

  testWidgets('RichNoteEditor：在明暗双主题下正常渲染无空指针', (tester) async {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final ctrl = controllerFromMarkdown('');
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            FlutterQuillLocalizations.delegate,
          ],
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                RichNoteEditor(controller: ctrl, minHeight: 320),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RichNoteEditor), findsOneWidget);
    }
  });
}
