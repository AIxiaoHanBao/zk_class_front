import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/courses/subtitles.dart';

void main() {
  test('按时间找当前字幕（二分查找），两句之间的空白返回 null', () {
    final segs = [SubSeg(0, 1800, '一'), SubSeg(2000, 3800, '二'), SubSeg(4000, 5000, '三')];
    expect(segAt(segs, 0)?.text, '一');
    expect(segAt(segs, 1900), isNull);
    expect(segAt(segs, 3800)?.text, '二');
    expect(segAt(segs, 4500)?.text, '三');
    expect(segAt(segs, 9000), isNull);
    expect(segAt(const [], 10), isNull);
  });

  test('字幕显示方式比较', () {
    expect(CaptionMode.single('zh'), CaptionMode.single('zh'));
    expect(CaptionMode.single('zh') == CaptionMode.bilingual, isFalse);
    expect(CaptionMode.off.isOff, isTrue);
  });
}
