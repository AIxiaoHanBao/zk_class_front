// 笔记的「所见即所得」编辑器：用户看到的是排好版的文字，点工具栏加粗、列表、待办，不用懂 Markdown。
// 存储仍然是 Markdown（AI 笔记、知识库、时间点链接、旧笔记都不用改）：打开时 Markdown → 编辑器，保存时再转回 Markdown。
// flutter_quill 用的是 package:flutter/material.dart 的 Theme，和 AppMarkdown 一样包一层旧版 Theme 带上内置字体。
// ignore_for_file: deprecated_member_use
import 'note_images.dart';
import 'package:flutter/material.dart' as legacy;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:markdown_quill/markdown_quill.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/math_markdown.dart';
import '../../core/theme.dart';

// ---------------- Markdown ⇄ 编辑器 ----------------

final _mdToDelta = MarkdownToDelta(
  markdownDocument: md.Document(encodeHtml: false, extensionSet: md.ExtensionSet.gitHubFlavored),
);
final _deltaToMd = DeltaToMarkdown();

final _blockStart = RegExp(r'^(#{1,6}\s|>|[-*+]\s|\d+[.)]\s|```|~~~|\|)');

bool _plain(String line) {
  final t = line.trimLeft();
  return t.isNotEmpty && !_blockStart.hasMatch(t);
}

/// 以前在纯文本框里写的笔记，一行一行直接回车分隔；Markdown 会把单个换行当成空格。
/// 打开前把普通文字行之间的单个换行改成「硬换行」，保住原来的分行。
String preserveLineBreaks(String src) {
  final lines = src.split('\n');
  var fence = false;
  for (var i = 0; i < lines.length - 1; i++) {
    final t = lines[i].trimLeft();
    if (t.startsWith('```') || t.startsWith('~~~')) fence = !fence;
    if (fence) continue;
    if (_plain(lines[i]) && _plain(lines[i + 1]) && !lines[i].endsWith('  ') && !lines[i].endsWith(r'\')) {
      lines[i] = '${lines[i]}  ';
    }
  }
  return lines.join('\n');
}

/// 转出来的 Markdown 里，引用后面紧跟普通段落会被下次当成同一段引用；中间补一个空行。
String fixBlockSeparation(String src) {
  final out = <String>[];
  for (final line in src.split('\n')) {
    if (out.isNotEmpty) {
      final prev = out.last.trimLeft();
      final cur = line.trimLeft();
      if (prev.startsWith('>') && cur.isNotEmpty && !cur.startsWith('>')) out.add('');
    }
    out.add(line);
  }
  return out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// 图片单独成段：前后的文字挪到新段落（和图片挤在一行时，编辑器会把图缩成很小的一块）
String imagesOnOwnLine(String markdown) => markdown
    .replaceAllMapped(RegExp(r'([^\n])[ \t]*(!\[[^\]]*\]\([^)]*\))'), (m) => '${m[1]}\n\n${m[2]}')
    .replaceAllMapped(RegExp(r'(!\[[^\]]*\]\([^)]*\))[ \t]*([^\n])'), (m) => '${m[1]}\n\n${m[2]}');

Document markdownToDocument(String markdown) {
  if (markdown.trim().isEmpty) return Document();
  final delta = _mdToDelta.convert(preserveLineBreaks(imagesOnOwnLine(protectMath(markdown))));
  if (delta.isEmpty) return Document();
  // Document 要求最后一个字符是换行
  final last = delta.last;
  if (last.data is! String || !(last.data as String).endsWith('\n')) delta.insert('\n');
  return Document.fromDelta(delta);
}

String documentToMarkdown(Document doc) {
  if (doc.toPlainText().trim().isEmpty) return '';
  return restoreMath(fixBlockSeparation(imagesOnOwnLine(_deltaToMd.convert(doc.toDelta()))));
}

QuillController controllerFromMarkdown(String markdown, {bool readOnly = false}) => QuillController(
  document: markdownToDocument(markdown),
  selection: const TextSelection.collapsed(offset: 0),
  readOnly: readOnly,
);

/// 在光标处插入一个链接（如视频时间点），链接后面的文字不带链接
void insertLink(QuillController c, String text, String href) {
  final sel = c.selection;
  final at = sel.isValid ? sel.start : c.document.length - 1;
  final len = sel.isValid ? sel.end - sel.start : 0;
  c.replaceText(at, len, '$text ', TextSelection.collapsed(offset: at + text.length + 1));
  c.formatText(at, text.length, LinkAttribute(href));
  c.formatText(at + text.length, 1, Attribute.clone(Attribute.link, null));
}

// ---------------- 编辑器 + 工具栏 ----------------

/// 笔记编辑器。[compact] 是视频快速笔记用的小尺寸（工具栏只留常用的）。
class RichNoteEditor extends StatefulWidget {
  const RichNoteEditor({
    super.key,
    required this.controller,
    this.placeholder = '写点什么…',
    this.autofocus = false,
    this.compact = false,
    this.minHeight = 240,
    this.maxHeight,
    this.onLink,
    this.toolbarExtras = const [],
  });

  final QuillController controller;
  final String placeholder;
  final bool autofocus;
  final bool compact;
  final double minHeight;
  final double? maxHeight;

  /// 点了链接（t:秒 / p:页 / 网址）
  final void Function(String href)? onLink;

  /// 工具栏后面附加的按钮（如「插入时间点」）
  final List<Widget> toolbarExtras;

  @override
  State<RichNoteEditor> createState() => _RichNoteEditorState();
}

class _RichNoteEditorState extends State<RichNoteEditor> {
  final _focus = FocusNode();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final editor = legacy.Theme(
      data: legacy.ThemeData(
        useMaterial3: true,
        brightness: dark ? Brightness.dark : Brightness.light,
        colorSchemeSeed: AppColors.blue,
        fontFamily: AppTheme.fontFamily,
        fontFamilyFallback: AppTheme.fontFallback,
      ),
      child: QuillEditor(
        controller: widget.controller,
        focusNode: _focus,
        scrollController: _scroll,
        config: QuillEditorConfig(
          placeholder: widget.placeholder,
          autoFocus: widget.autofocus,
          minHeight: widget.minHeight,
          maxHeight: widget.maxHeight,
          scrollable: widget.maxHeight != null,
          expands: false,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), // 和标题输入框对齐
          customStyles: _noteStyles(context),
          customLinkPrefixes: const ['t:', 'p:'],
          embedBuilders: const [NoteImageEmbedBuilder()], // 截帧 / 插入的图片
          onLaunchUrl: widget.onLink,
        ),
      ),
    );
    if (widget.controller.readOnly) return editor;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(12),
          ),
          child: NoteToolbar(controller: widget.controller, compact: widget.compact, extras: widget.toolbarExtras),
        ),
        editor,
      ],
    );
  }
}

/// 笔记排版：正文 16 号、行距 1.6、段落之间留一点空；标题比默认小（笔记不需要 30 号大标题）
DefaultStyles _noteStyles(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  final base = TextStyle(
    fontSize: 16,
    height: 1.6,
    color: cs.onSurface,
    fontFamily: AppTheme.fontFamily,
    fontFamilyFallback: AppTheme.fontFallback,
    decoration: TextDecoration.none,
  );
  DefaultTextBlockStyle block(TextStyle style, double top, double bottom) =>
      DefaultTextBlockStyle(style, HorizontalSpacing.zero, VerticalSpacing(top, bottom), VerticalSpacing.zero, null);
  final heading = base.copyWith(fontWeight: FontWeight.w700, height: 1.35);
  return DefaultStyles(
    paragraph: block(base, 2, 2),
    h1: block(heading.copyWith(fontSize: 24), 14, 4),
    h2: block(heading.copyWith(fontSize: 21), 12, 4),
    h3: block(heading.copyWith(fontSize: 18), 10, 2),
  );
}

/// 常用格式按钮：一排可以横向滑动，按钮大、带中文提示，选中时高亮
class NoteToolbar extends StatelessWidget {
  const NoteToolbar({super.key, required this.controller, this.compact = false, this.extras = const []});
  final QuillController controller;
  final bool compact;
  final List<Widget> extras;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final style = controller.getSelectionStyle();
        final list = style.attributes[Attribute.list.key]?.value;
        final header = style.attributes[Attribute.header.key]?.value;
        bool on(Attribute a) => style.attributes[a.key]?.value == a.value;

        void toggle(Attribute a, {required bool active}) {
          controller.formatSelection(active ? Attribute.clone(a, null) : a);
        }

        final buttons = <Widget>[
          if (!compact) ...[
            _Btn(icon: Icons.undo_rounded, tip: '撤销', onTap: controller.hasUndo ? controller.undo : null),
            _Btn(icon: Icons.redo_rounded, tip: '重做', onTap: controller.hasRedo ? controller.redo : null),
            const _Sep(),
          ],
          _Btn(
            icon: Icons.format_bold_rounded,
            tip: '加粗',
            active: on(Attribute.bold),
            onTap: () => toggle(Attribute.bold, active: on(Attribute.bold)),
          ),
          if (!compact)
            _Btn(
              icon: Icons.format_italic_rounded,
              tip: '斜体',
              active: on(Attribute.italic),
              onTap: () => toggle(Attribute.italic, active: on(Attribute.italic)),
            ),
          _Btn(
            icon: Icons.format_strikethrough_rounded,
            tip: '删除线',
            active: on(Attribute.strikeThrough),
            onTap: () => toggle(Attribute.strikeThrough, active: on(Attribute.strikeThrough)),
          ),
          _Btn(
            icon: Icons.title_rounded,
            tip: '标题',
            active: header != null,
            onTap: () =>
                controller.formatSelection(header == null ? Attribute.h2 : Attribute.clone(Attribute.header, null)),
          ),
          const _Sep(),
          _Btn(
            icon: Icons.format_list_bulleted_rounded,
            tip: '列表',
            active: list == 'bullet',
            onTap: () => toggle(Attribute.ul, active: list == 'bullet'),
          ),
          _Btn(
            icon: Icons.format_list_numbered_rounded,
            tip: '编号',
            active: list == 'ordered',
            onTap: () => toggle(Attribute.ol, active: list == 'ordered'),
          ),
          _Btn(
            icon: Icons.check_box_outlined,
            tip: '待办',
            active: list == 'checked' || list == 'unchecked',
            onTap: () => controller.formatSelection(
              list == 'checked' || list == 'unchecked' ? Attribute.clone(Attribute.list, null) : Attribute.unchecked,
            ),
          ),
          if (!compact)
            _Btn(
              icon: Icons.format_quote_rounded,
              tip: '引用',
              active: on(Attribute.blockQuote),
              onTap: () => toggle(Attribute.blockQuote, active: on(Attribute.blockQuote)),
            ),
          if (extras.isNotEmpty) ...[const _Sep(), ...extras],
        ];
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(children: buttons),
        );
      },
    );
  }
}

class _Btn extends StatelessWidget {
  const _Btn({required this.icon, required this.tip, this.onTap, this.active = false});
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tip,
      onPressed: onTap,
      isSelected: active,
      style: IconButton.styleFrom(
        backgroundColor: active ? cs.primaryContainer : null,
        foregroundColor: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
      ),
      icon: Icon(icon, size: 22),
    );
  }
}

class _Sep extends StatelessWidget {
  const _Sep();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 22,
    margin: const EdgeInsets.symmetric(horizontal: 4),
    color: Theme.of(context).colorScheme.outlineVariant,
  );
}

/// 工具栏里的文字按钮（如「插入时间点」「考点」）
class ToolbarChip extends StatelessWidget {
  const ToolbarChip({super.key, required this.label, required this.onTap, this.icon});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: ActionChip(
      avatar: icon == null ? null : Icon(icon, size: 16),
      label: Text(label),
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
    ),
  );
}

/// 给测试用：Markdown 进出编辑器后的样子
@visibleForTesting
String roundTrip(String markdown) => documentToMarkdown(markdownToDocument(markdown));
