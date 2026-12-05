import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/core/app_fab.dart';
import 'package:kc_app/core/theme.dart';
import 'package:kc_app/features/engagement/focus_controller.dart';
import 'package:kc_app/features/plan/plan_api.dart';
import 'package:kc_app/features/plan/plan_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('FocusController：持久化番茄计时，重建容器后继续按真实时钟保留进度不重置', () async {
    SharedPreferences.setMockInitialValues({});

    final c1 = ProviderContainer();
    addTearDown(c1.dispose);
    final ctrl1 = c1.read(focusProvider.notifier);

    ctrl1.prepare(minutes: 25, courseId: 7, title: '高等数学 · 第2讲');
    ctrl1.startOrResume();
    final s1 = c1.read(focusProvider);
    expect(s1.isRunning, isTrue);
    expect(s1.targetMinutes, 25);
    expect(s1.endAtMs, isNotNull);

    // 模拟切页/重启后在新的容器里恢复状态，不会被静默重置
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final c2 = ProviderContainer();
    addTearDown(c2.dispose);
    c2.read(focusProvider); // 触发 build 与微任务恢复
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final restored = c2.read(focusProvider);
    expect(restored.isRunning, isTrue);
    expect(restored.title, '高等数学 · 第2讲');
    expect(restored.remainingSec, inInclusiveRange(24 * 60 + 50, 25 * 60));

    // 再次 prepare(force: false) 不应打断正在进行的计时
    c2.read(focusProvider.notifier).prepare(minutes: 10, title: '别的任务');
    expect(c2.read(focusProvider).isRunning, isTrue);
    expect(c2.read(focusProvider).title, '高等数学 · 第2讲');

    // 暂停后停止重置
    c2.read(focusProvider.notifier).pause();
    expect(c2.read(focusProvider).isPaused, isTrue);
    c2.read(focusProvider.notifier).stopAndReset();
    expect(c2.read(focusProvider).phase, FocusPhase.idle);
  });

  testWidgets('AppFab：手机端小巧胶囊样式并支持一键收起与展开', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AppFab.collapsed.value = false;
    var tapped = 0;

    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: const Center(child: Text('内容区')),
          floatingActionButton: AppFab(
            icon: const Icon(Icons.edit_rounded),
            label: '快速笔记',
            onPressed: () => tapped++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 手机窄屏不显示长文字标签，避免遮挡内容
    expect(find.text('快速笔记'), findsNothing);
    await tester.tap(find.byIcon(Icons.edit_rounded));
    expect(tapped, 1);

    // 点击收起按钮后折叠成极简小拉手
    await tester.tap(find.byTooltip('收起快捷按钮'));
    await tester.pumpAndSettle();
    expect(AppFab.collapsed.value, isTrue);
    expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);

    // 再次点击小拉手恢复展开
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(AppFab.collapsed.value, isFalse);
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
  });

  testWidgets('WeekGrid：手机窄屏 360px 下无溢出且支持点击日期进入日程', (tester) async {
    final week = weekStart(DateTime(2026, 12, 7));
    DateTime? picked;
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: WeekGrid(
            week: week,
            slots: [
              PlanSlot({
                'id': 1,
                'course_id': 1,
                'item_id': 10,
                'title': '高等数学 · 导数与微分',
                'start': DateTime(2026, 12, 7, 19, 0).toUtc().toIso8601String(),
                'end': DateTime(2026, 12, 7, 20, 0).toUtc().toIso8601String(),
                'minutes': 60,
                'status': 'planned',
              }),
              PlanSlot({
                'id': 2,
                'course_id': 2,
                'item_id': 11,
                'title': '线性代数 · 矩阵乘法',
                'start': DateTime(2026, 12, 8, 9, 0).toUtc().toIso8601String(),
                'end': DateTime(2026, 12, 8, 10, 0).toUtc().toIso8601String(),
                'minutes': 60,
                'status': 'done',
              }),
            ],
            constraints: const {},
            canDrag: true,
            onTap: (_) {},
            onMove: (_, _) async {},
            onSelectDay: (d) => picked = d,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('导数与微分'), findsOneWidget);
    await tester.tap(find.text('7'));
    await tester.pump();
    expect(picked, DateTime(2026, 12, 7));
  });
}
