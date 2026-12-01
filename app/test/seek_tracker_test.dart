import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/engagement/seek_tracker.dart';

void main() {
  final t0 = DateTime(2026, 12, 1, 10);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  late List<(int, int, String)> got;
  late SeekTracker tr;
  setUp(() {
    got = [];
    tr = SeekTracker((a, b, s) => got.add((a, b, s)));
    tr.reset(60000, t0);
  });

  test('正常播放不算跳转', () {
    for (var i = 1; i <= 20; i++) {
      tr.onPosition(60000 + i * 500, at(i * 500), playing: true);
    }
    tr.poll(at(20000));
    expect(got, isEmpty);
  });

  test('拖进度条往回：连续多次跳动合成一次回看', () {
    tr.onPosition(60500, at(500), playing: true);
    tr.onPosition(50000, at(700), playing: true); // 开始拖
    tr.onPosition(40000, at(900), playing: true);
    tr.onPosition(30000, at(1100), playing: true); // 停在 30 秒
    tr.onPosition(30500, at(1600), playing: true);
    tr.onPosition(31000, at(2100), playing: true);
    tr.onPosition(31500, at(2600), playing: true); // 停下 1.5 秒后上报
    expect(got, [(60500, 30000, 'drag')]);
  });

  test('点标记快进，带上来源；暂停时靠 poll 上报', () {
    tr.markSource('marker');
    tr.onPosition(120000, at(300), playing: false);
    expect(got, isEmpty);
    tr.poll(at(2000));
    expect(got, [(60000, 120000, 'marker')]);
  });

  test('缓冲卡住（位置不动）不算回看；跳动不到 3 秒不报', () {
    for (var i = 1; i <= 10; i++) {
      tr.onPosition(60000, at(i * 500), playing: true); // 卡住 5 秒
    }
    tr.onPosition(60500, at(5500), playing: true);
    tr.onPosition(63000, at(5600), playing: true); // 小跳 2.5 秒
    tr.flush();
    expect(got, isEmpty);
  });

  test('2 倍速播放不算快进', () {
    for (var i = 1; i <= 10; i++) {
      tr.onPosition(60000 + i * 1000, at(i * 500), playing: true, speed: 2);
    }
    tr.flush();
    expect(got, isEmpty);
  });
}
