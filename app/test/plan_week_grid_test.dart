import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/plan/plan_api.dart';
import 'package:kc_app/features/plan/plan_page.dart';
import 'package:material_ui/material_ui.dart';

PlanSlot _slot(int id, DateTime start, int minutes, {String status = 'planned'}) => PlanSlot({
  'id': id,
  'course_id': 1,
  'item_id': 10 + id,
  'title': '高数 · 第$id课',
  'start': start.toUtc().toIso8601String(),
  'end': start.add(Duration(minutes: minutes)).toUtc().toIso8601String(),
  'minutes': minutes,
  'status': status,
});

void main() {
  testWidgets('周视图：长按拖动一天、一小时，按 15 分钟对齐', (tester) async {
    final week = weekStart(DateTime(2026, 12, 7)); // 周一
    final s = _slot(1, DateTime(2026, 12, 7, 19, 0), 60);
    final moved = <(int, DateTime)>[];
    final tapped = <int>[];
    tester.view.physicalSize = const Size(735, 900); // 时间轴 34 + 7 列 × 100
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeekGrid(
            week: week,
            slots: [s, _slot(2, DateTime(2026, 12, 8, 20, 0), 30, status: 'done')],
            constraints: const {
              'weekday': {
                'windows': [
                  ['18:00', '22:00'],
                ],
              },
            },
            canDrag: true,
            onTap: (x) => tapped.add(x.id),
            onMove: (x, start) async => moved.add((x.id, start)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('第1课'), findsOneWidget);

    await tester.tap(find.text('第1课'));
    expect(tapped, [1]);

    final g = await tester.startGesture(tester.getCenter(find.text('第1课')));
    await tester.pump(const Duration(milliseconds: 700)); // 长按
    await g.moveBy(const Offset(100, 0)); // 一列 = 一天
    await g.moveBy(const Offset(0, 52 + 5)); // 52 像素 = 1 小时；多出的 5 像素（约 6 分钟）按 15 分钟对齐舍掉
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(moved, [(1, DateTime(2026, 12, 8, 20, 0))]);

    // 已完成的不能拖
    final g2 = await tester.startGesture(tester.getCenter(find.text('第2课')));
    await tester.pump(const Duration(milliseconds: 700));
    await g2.moveBy(const Offset(100, 0));
    await g2.up();
    await tester.pumpAndSettle();
    expect(moved.length, 1);
  });
}
