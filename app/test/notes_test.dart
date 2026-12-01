import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/courses/lesson_page.dart';
import 'package:kc_app/features/notes/notes_api.dart';
import 'package:video_player/video_player.dart';

Note _note({String title = '', String content = ''}) => Note.fromJson({
      'id': 1,
      'title': title,
      'content_md': content,
      'version': 1,
      'updated_at': '2026-11-30T08:00:00+00:00',
    });

void main() {
  test('formatMs', () {
    expect(formatMs(0), '00:00');
    expect(formatMs(754000), '12:34');
    expect(formatMs(3723000), '1:02:03');
  });

  test('笔记标题：有标题用标题，没有用正文第一行（去掉 # 号）', () {
    expect(_note(title: ' 导数 ', content: 'x').displayTitle, '导数');
    expect(_note(content: '## 要点\n内容').displayTitle, '要点');
    expect(_note().displayTitle, '无标题笔记');
  });

  test('时长未知（web 上是很大的负数）不算已知时长', () {
    const unknown = VideoPlayerValue(duration: Duration(milliseconds: -9007199254740990), isInitialized: true);
    const known = VideoPlayerValue(duration: Duration(seconds: 30), isInitialized: true);
    expect(hasKnownDuration(unknown), isFalse);
    expect(hasKnownDuration(known), isTrue);
    expect(hasKnownDuration(const VideoPlayerValue(duration: Duration(seconds: 30))), isFalse); // 未初始化
  });

  test('笔记摘要去掉 Markdown 符号', () {
    expect(plainText('## 导数的定义'), '导数的定义');
    expect(plainText('**【没懂】** 链式法则 [▶ 03:35](t:215)'), '【没懂】 链式法则 ▶ 03:35');
    expect(plainText('- [ ] 复习\n- [x] 做完\n- 普通\n> 引用'), '☐ 复习\n☑ 做完\n• 普通\n引用');
    expect(plainText('_斜体_ 和 ~~删掉~~ 和 `代码` a_b_c'), '斜体 和 删掉 和 代码 a_b_c');
  });
}
