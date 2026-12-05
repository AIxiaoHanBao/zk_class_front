// 笔记里的数学公式（LaTeX）：$行内$、$$独立成行$$，也认大模型常写的 \( … \)、\[ … \]。
// - 阅读：AppMarkdown 用这里的语法把公式交给 flutter_math_fork 排版
// - 编辑：所见即所得编辑器会把 \ _ * { } 当 Markdown 符号转义，存回去公式就坏了；
//   打开前把公式包成行内代码（编辑器原样保留），保存时再拆掉
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

/// 一段公式：display = 独立成行
typedef MathSpan = ({String tex, bool display});

// $$…$$ | \[…\] | \(…\) | $…$（$ 后面不能是空格、前面不能是空格，免得把「5$ 和 10$」当公式）
final mathPattern = RegExp(
  r'\$\$([\s\S]+?)\$\$|\\\[([\s\S]+?)\\\]|\\\(([\s\S]+?)\\\)|(?<![\\$\w])\$(?![\s$])([^$\n]+?)(?<!\s)\$(?![\w$])',
);

MathSpan mathOf(Match m) => (
      tex: (m[1] ?? m[2] ?? m[3] ?? m[4] ?? '').trim(),
      display: m[1] != null || m[2] != null,
    );

bool hasMath(String markdown) => mathPattern.hasMatch(markdown);

// ---------------- 编辑器：保护公式 ----------------

final _fence = RegExp(r'^\s*(```|~~~)');

/// 打开编辑器前：公式包成行内代码 `$…$` / `$$…$$`（独立公式合成一行；代码块里的不动）
String protectMath(String markdown) {
  final out = StringBuffer();
  var fence = false;
  // 按代码块切开，只处理代码块外面的文字（独立公式可能跨行，所以不能逐行处理）
  final chunk = StringBuffer();
  void flush() {
    out.write(chunk.toString().replaceAllMapped(mathPattern, (m) {
      final s = mathOf(m);
      if (s.tex.contains('`')) return m[0]!; // 公式里有反引号：包不住，原样留着
      final tex = s.tex.replaceAll(RegExp(r'\s*\n\s*'), ' ');
      return s.display ? '`\$\$$tex\$\$`' : '`\$$tex\$`';
    }));
    chunk.clear();
  }

  final lines = markdown.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i] + (i < lines.length - 1 ? '\n' : '');
    if (_fence.hasMatch(lines[i])) {
      if (!fence) flush();
      fence = !fence;
      out.write(line);
      continue;
    }
    if (fence) {
      out.write(line);
    } else {
      chunk.write(line);
    }
  }
  flush();
  return out.toString();
}

/// 保存时：行内代码里的公式还原成 $…$ / $$…$$（独立公式单独成段）
String restoreMath(String markdown) => markdown
    .replaceAllMapped(RegExp(r'`(\$\$[^`]+?\$\$)`'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'`(\$[^`$]+?\$)`'), (m) => m[1]!);

// ---------------- 阅读：Markdown 里的公式 ----------------

class _MathSyntax extends md.InlineSyntax {
  _MathSyntax() : super(mathPattern.pattern, startCharacter: null);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final s = mathOf(match);
    parser.addNode(md.Element.text(s.display ? 'mathblock' : 'math', s.tex));
    return true;
  }
}

class _MathBuilder extends MarkdownElementBuilder {
  _MathBuilder(this.display);
  final bool display;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final tex = element.textContent;
    final style = (parentStyle ?? preferredStyle ?? const TextStyle()).copyWith(
      fontSize: ((parentStyle ?? preferredStyle)?.fontSize ?? 15) * (display ? 1.15 : 1.05),
    );
    final math = Math.tex(
      tex,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: style,
      // 写错的公式显示原文，不显示一片红
      onErrorFallback: (e) => Text(display ? '\$\$$tex\$\$' : '\$$tex\$', style: style),
    );
    if (!display) return math;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: math),
    );
  }
}

final mathInlineSyntaxes = <md.InlineSyntax>[_MathSyntax()];
final mathBuilders = <String, MarkdownElementBuilder>{
  'math': _MathBuilder(false),
  'mathblock': _MathBuilder(true),
};
