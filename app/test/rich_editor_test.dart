import 'package:flutter/services.dart' show TextSelection;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/notes/rich_editor.dart';

void main() {
  test('AI 笔记、时间 / 页码链接、列表、待办来回转换不丢', () {
    const src = '''## 导数的定义

导数 = **瞬时变化率** [▶ 03:35](t:215)，见 [📄 P12](p:12)

- 积的导数：_前导后不导_
- ~~删掉~~ 和 `代码`

1. 第一步
2. 第二步

- [ ] 复习链式法则
- [x] 做完习题''';
    final once = roundTrip(src);
    expect(once, contains('[▶ 03:35](t:215)'));
    expect(once, contains('[📄 P12](p:12)'));
    expect(once, contains('**瞬时变化率**'));
    expect(once, contains('- [ ] 复习链式法则'));
    expect(once, contains('- [x] 做完习题'));
    expect(once, contains('1. 第一步'));
    expect(once, contains('## 导数的定义'));
    expect(roundTrip(once), once); // 再转一次不变（不会越存越乱）
  });

  test('以前纯文本写的笔记：一行一行的分行保留', () {
    const src = '第一行\n第二行\n第三行';
    final doc = markdownToDocument(src);
    expect(doc.toPlainText(), '第一行\n第二行\n第三行\n');
    expect(roundTrip(roundTrip(src)), roundTrip(src));
    expect(markdownToDocument(roundTrip(src)).toPlainText(), '第一行\n第二行\n第三行\n');
  });

  test('引用后面的段落不会被并进引用', () {
    final doc = Document()
      ..insert(0, '后面的段落\n')
      ..insert(0, '引用\n');
    doc.format(0, 1, Attribute.blockQuote);
    final mdText = documentToMarkdown(doc);
    expect(mdText, '> 引用\n\n后面的段落');
    final again = markdownToDocument(mdText);
    expect(again.toPlainText(), '引用\n后面的段落\n');
    expect(again.toDelta().toList()[1].attributes, {'blockquote': true});
    expect(again.toDelta().toList().last.attributes, isNull);
  });

  test('空笔记', () {
    expect(markdownToDocument('').toPlainText(), '\n');
    expect(documentToMarkdown(Document()), '');
  });

  test('插入时间点链接：链接后面继续打字不带链接', () {
    final c = controllerFromMarkdown('看这里');
    c.updateSelection(const TextSelection.collapsed(offset: 3), ChangeSource.local);
    insertLink(c, '▶ 01:05', 't:65');
    c.replaceText(c.selection.start, 0, '后文', null);
    expect(documentToMarkdown(c.document), '看这里[▶ 01:05](t:65) 后文');
  });

  test('数学公式进出编辑器不被转义', () {
    const src = r"""速度 $v=\frac{s}{t}$，下标 $a_1 * b_2$，价格 5$ 和 10$。

$$
f'(x)=\lim_{h\to 0}\frac{f(x+h)-f(x)}{h}
$$

大模型写的 \(x^2\) 也认。""";
    final once = roundTrip(src);
    expect(once, contains(r'$v=\frac{s}{t}$'));
    expect(once, contains(r'$a_1 * b_2$'));
    expect(once, contains(r"$$f'(x)=\lim_{h\to 0}\frac{f(x+h)-f(x)}{h}$$"));
    expect(once, contains(r'$x^2$'));
    expect(once, contains('价格 5\$ 和 10\$'));
    expect(roundTrip(once), once);
  });

  test('代码块里的 \$ 不当公式', () {
    const src = '```\necho \$HOME \$PATH\n```';
    expect(roundTrip(src), contains(r'echo $HOME $PATH'));
  });
}
