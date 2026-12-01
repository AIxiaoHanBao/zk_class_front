import 'package:flutter/services.dart' show TextSelection;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/notes/note_images.dart';
import 'package:kc_app/features/notes/notes_api.dart';
import 'package:kc_app/features/notes/rich_editor.dart';

void main() {
  test('kcfile 引用解析', () {
    expect(kcFileId('kcfile:123'), 123);
    expect(kcFileId('https://x/a.jpg'), isNull);
    expect(kcFileId('kcfile:abc'), isNull);
  });

  test('列表摘要里图片显示成 [图片]', () {
    expect(plainText('![](kcfile:5)\n这里很关键 [▶ 01:02](t:62)'), '[图片]\n这里很关键 ▶ 01:02');
  });

  test('截帧图片在富文本和 Markdown 之间来回转换不丢', () {
    const md = '![](kcfile:42)\n\n这一步的受力分析';
    final doc = markdownToDocument(md);
    final hasImage = doc.toDelta().toList().any((op) => op.data is Map && (op.data as Map)['image'] == 'kcfile:42');
    expect(hasImage, isTrue);
    final back = documentToMarkdown(doc);
    expect(back, contains('![](kcfile:42)'));
    expect(back, contains('这一步的受力分析'));
  });

  test('在光标处插入图片后，后面另起一行', () {
    final c = QuillController.basic();
    c.document.insert(0, '开头');
    c.updateSelection(const TextSelection.collapsed(offset: 2), ChangeSource.local);
    insertImage(c, 'kcfile:7');
    expect(documentToMarkdown(c.document), contains('![](kcfile:7)'));
  });

  test('图片和文字挤在一行时拆开，各自成段', () {
    expect(imagesOnOwnLine('![](kcfile:1)这一帧很关键'), '![](kcfile:1)\n\n这一帧很关键');
    expect(imagesOnOwnLine('看这里 ![](kcfile:1)'), '看这里\n\n![](kcfile:1)');
    expect(imagesOnOwnLine('![](kcfile:1)\n\n说明'), '![](kcfile:1)\n\n说明');
    final md = roundTrip('![](kcfile:9)这一帧的色块布局很关键');
    expect(md, '![](kcfile:9)\n\n这一帧的色块布局很关键');
  });
}
