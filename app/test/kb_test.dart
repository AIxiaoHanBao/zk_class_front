import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/kb/kb_api.dart';

Citation _c(Map<String, dynamic> anchor, {String kind = 'item'}) =>
    Citation({'n': 1, 'kind': kind, 'title': 't', 'anchor': anchor});

void main() {
  test('引用跳转：视频时间点、教案页码、笔记；上传的文件没有地址', () {
    expect(_c({'course_id': 8, 'item_id': 20, 'time_ms': 113920}).route, '/courses/8/items/20?t=113920');
    expect(_c({'course_id': 8, 'item_id': 20, 'time_ms': 113920}).where, '01:53');
    expect(_c({'course_id': 8, 'item_id': 42, 'page': 3}).route, '/courses/8/items/42?p=3');
    expect(_c({'course_id': 8, 'item_id': 42, 'page': 3}).where, '第 3 页');
    expect(_c({'note_id': 5}, kind: 'note').route, '/notes/5');
    expect(_c({}, kind: 'file').route, isNull);
  });
}
