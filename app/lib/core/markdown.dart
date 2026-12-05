// flutter_markdown_plus 还在用 package:flutter/material.dart 的 Theme 生成样式，
// 而 App 的主题在 material_ui 里，它取不到，会退回默认字体（Web 上中文显示成方框）。
// 这里单独给它包一层旧版 Theme，带上内置字体和品牌色。等它迁到 material_ui 后可以删掉。
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../features/notes/note_images.dart';
import 'math_markdown.dart';
import 'theme.dart';

class AppMarkdown extends StatelessWidget {
  const AppMarkdown({super.key, required this.data, this.onTapLink});

  final String data;
  final void Function(String? href)? onTapLink;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return legacy.Theme(
      data: legacy.ThemeData(
        useMaterial3: true,
        brightness: dark ? Brightness.dark : Brightness.light,
        colorSchemeSeed: AppColors.blue,
        fontFamily: AppTheme.fontFamily,
        fontFamilyFallback: AppTheme.fontFallback,
      ),
      child: MarkdownBody(
        data: data,
        selectable: true,
        // 数学公式（$…$ / $$…$$）
        inlineSyntaxes: mathInlineSyntaxes,
        builders: mathBuilders,
        onTapLink: onTapLink == null ? null : (_, href, _) => onTapLink!(href),
        // 笔记里的截帧 / 图片（kcfile:文件id 换成下载地址）
        imageBuilder: (uri, _, _) => NoteImage(src: uri.toString()),
      ),
    );
  }
}
