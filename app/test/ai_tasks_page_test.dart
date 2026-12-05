import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/core/theme.dart';
import 'package:kc_app/features/engagement/ai_tasks_page.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAiTasksApi implements AiTasksApi {
  _FakeAiTasksApi(this._items);

  final List<Map<String, Object?>> _items;
  final List<(String, int)> retried = [];

  @override
  Future<UserAiTasksPageData> list({String? status, String? kind, int page = 1, int size = 30}) async {
    var active = 0, stuck = 0, failed = 0, ready = 0, attention = 0;
    for (final m in _items) {
      final st = m['status'] as String;
      final isStuck = m['stuck'] as bool? ?? false;
      if (st == 'ready') {
        ready++;
      } else if (st == 'failed') {
        failed++;
        attention++;
      } else {
        active++;
        if (isStuck) {
          stuck++;
          attention++;
        }
      }
    }
    final filtered = _items.where((m) {
      final st = m['status'] as String;
      final isStuck = m['stuck'] as bool? ?? false;
      if (status == 'active') return st == 'pending' || st == 'processing';
      if (status == 'attention') return st == 'failed' || isStuck;
      if (status == 'ready') return st == 'ready';
      return true;
    }).toList();
    return UserAiTasksPageData(
      counts: UserAiTaskCounts(
        active: active,
        stuck: stuck,
        failed: failed,
        ready: ready,
        attention: attention,
        total: _items.length,
      ),
      items: [for (final m in filtered) UserAiTask(m)],
      total: filtered.length,
    );
  }

  @override
  Future<void> retry(String kind, int id) async {
    retried.add((kind, id));
    for (final m in _items) {
      if (m['kind'] == kind && m['id'] == id) {
        m['status'] = 'pending';
        m['stuck'] = false;
        m['can_retry'] = false;
        m['error'] = '';
        m['retry_hint'] = '正在排队等待处理，暂无需重新发送';
      }
    }
  }
}

void main() {
  testWidgets('AiTasksPage：展示各类 AI 任务状态、重发建议，并支持失败任务一键重新发送', (tester) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final fake = _FakeAiTasksApi([
      {
        'kind': 'report',
        'kind_name': 'AI 个人笔记',
        'sub': 'lesson_note',
        'id': 11,
        'status': 'failed',
        'stuck': false,
        'can_retry': true,
        'retry_hint': '上次执行失败（预扣点数已自动退回），可点击重新发送',
        'error': '请先生成视频字幕',
        'title': '高等数学 · 第2讲 导数',
        'route': '/courses/1/items/2',
        'result_route': '/courses/1/items/2',
        'created_at': now,
        'updated_at': now,
      },
      {
        'kind': 'report',
        'kind_name': 'AI 复习闪卡',
        'sub': 'cards',
        'id': 12,
        'status': 'ready',
        'stuck': false,
        'can_retry': false,
        'retry_hint': '已完成，可直接查看结果',
        'error': '',
        'title': '高等数学 · 第1讲 极限',
        'route': '/courses/1/items/1',
        'result_route': '/home/cards?course=1&item=1',
        'created_at': now,
        'updated_at': now,
      },
    ]);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [aiTasksApiProvider.overrideWithValue(fake)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AiTasksPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI 个人笔记'), findsOneWidget);
    expect(find.text('失败原因：请先生成视频字幕'), findsOneWidget);
    expect(find.text('重新发送'), findsOneWidget);
    expect(find.text('查看结果'), findsOneWidget);

    // 点击重新发送后，状态转为排队中（带持续旋转进度指示器）且不再显示重发按钮
    await tester.tap(find.text('重新发送'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(fake.retried, [('report', 11)]);
    expect(find.text('重新发送'), findsNothing);
    expect(find.text('排队中'), findsOneWidget);

    // 卸载页面清理轮询 Timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
