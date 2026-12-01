import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/engagement/engagement_api.dart';

AppNotification _n(Map<String, dynamic> payload) => AppNotification({
  'id': 1,
  'kind': 'reminder',
  'title': 't',
  'payload': payload,
  'created_at': '2026-12-01T00:00:00Z',
});

void main() {
  test('通知点开后去哪', () {
    expect(
      notificationRoute(_n({'course_id': 8, 'item_id': 20, 'slot_id': 3, 'title': '导数', 'focus_minutes': 10})),
      '/plan/focus?minutes=10&course=8&item=20&slot=3&title=%E5%AF%BC%E6%95%B0',
    );
    expect(notificationRoute(_n({'course_id': 8, 'item_id': 20})), '/courses/8/items/20');
    expect(notificationRoute(_n({})), '/plan');
    expect(notificationRoute(_n({'route': '/me/storage'})), '/me/storage');
  });
}
