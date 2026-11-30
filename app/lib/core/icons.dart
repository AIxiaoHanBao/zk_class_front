import 'package:material_ui/material_ui.dart';

/// 后台「菜单管理」里 App 入口的 icon 字段 → Material 图标。新增入口时在这里补充映射。
const _icons = <String, (IconData, IconData)>{
  'home': (Icons.home_outlined, Icons.home_rounded),
  'school': (Icons.school_outlined, Icons.school_rounded),
  'edit_note': (Icons.edit_note_outlined, Icons.edit_note_rounded),
  'event': (Icons.event_outlined, Icons.event_rounded),
  'person': (Icons.person_outline_rounded, Icons.person_rounded),
  'groups': (Icons.groups_outlined, Icons.groups_rounded),
  'psychology': (Icons.psychology_outlined, Icons.psychology_rounded),
};

IconData menuIcon(String name, {bool selected = false}) {
  final pair = _icons[name] ?? (Icons.circle_outlined, Icons.circle);
  return selected ? pair.$2 : pair.$1;
}
