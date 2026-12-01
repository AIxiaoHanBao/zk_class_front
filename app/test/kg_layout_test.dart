import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/courses/kg_view.dart';

void main() {
  test('力导向布局：节点都在画布内、互不重叠，相连的比不相连的近', () {
    final ids = [1, 2, 3, 4, 5, 6];
    final edges = [KgEdge(1, 2, 'prereq'), KgEdge(2, 3, 'prereq'), KgEdge(4, 5, 'related')];
    const side = 500.0;
    final pos = layoutGraph(ids, edges, side);
    expect(pos.keys.toSet(), ids.toSet());
    for (final p in pos.values) {
      expect(p.dx, inInclusiveRange(60, side - 60));
      expect(p.dy, inInclusiveRange(60, side - 60));
    }
    for (final a in ids) {
      for (final b in ids) {
        if (a < b) expect((pos[a]! - pos[b]!).distance, greaterThan(95));
      }
    }
    expect((pos[1]! - pos[2]!).distance, lessThan((pos[1]! - pos[6]!).distance));
    expect(layoutGraph([7], const [], side)[7], const Offset(250, 250));
  });
}
