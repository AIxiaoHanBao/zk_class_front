import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/review/review_api.dart';

void main() {
  test('下次复习间隔的说明', () {
    expect(intervalLabel(10 / (24 * 60)), '10 分钟');
    expect(intervalLabel(1), '1 天');
    expect(intervalLabel(7.5), '7.5 天');
    expect(intervalLabel(75), '2.5 个月');
    expect(intervalLabel(365), '1 年');
  });

  test('卡片回到出处的地址', () {
    final c = Flashcard({'id': 1, 'course_id': 3, 'item_id': 9, 'front': 'q', 'back': 'a', 'anchor_ms': 125000});
    expect(c.route, '/courses/3/items/9?t=125000');
    expect(Flashcard({'id': 1, 'course_id': 3, 'item_id': null, 'front': 'q', 'back': 'a'}).route, isNull);
  });
}
