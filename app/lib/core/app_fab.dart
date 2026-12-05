import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';
import 'ui.dart';

/// 页面右下角的轻量化可收起快捷操作按钮（快速笔记、新建课程、新建笔记、AI 排课…）。
///
/// 设计要点：
/// - 手机上采用紧凑柔和的悬浮微胶囊（高度仅 40px，半透明柔和边框），不遮挡正文；
/// - 支持点右侧小收起箭头或向右轻滑，直接折叠成紧贴右侧边缘的极简半透明小标签，
///   全应用联动记住展开/收起状态，沉浸阅读或看课表时完全不打扰视线；
/// - 宽屏（>= 600px）显示紧凑版「图标 + 文字」微胶囊，同样支持一键收起。
class AppFab extends StatefulWidget {
  const AppFab({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.heroTag,
  });

  final Widget icon;
  final String label;
  final VoidCallback? onPressed;
  final Object? heroTag;

  /// 手机：比这个窄只显示小图标
  static const compactBelow = 600.0;

  /// 全局联动收起状态（持久化到 SharedPreferences）
  static final ValueNotifier<bool> collapsed = ValueNotifier<bool>(false);
  static const _prefKey = 'zhixu.fab.collapsed.v1';
  static bool _loaded = false;

  static Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final sp = await SharedPreferences.getInstance();
      final saved = sp.getBool(_prefKey);
      if (saved != null) collapsed.value = saved;
    } catch (_) {
      // 测试环境或受限环境下忽略持久化失败
    }
  }

  static Future<void> setCollapsed(bool value) async {
    if (collapsed.value == value) return;
    hapticSelect();
    collapsed.value = value;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_prefKey, value);
    } catch (_) {}
  }

  /// 列表底部要留的空白，最后几行不被按钮挡住
  static double bottomGap(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compactBelow ? 64 : 76;

  @override
  State<AppFab> createState() => _AppFabState();
}

class _AppFabState extends State<AppFab> {
  @override
  void initState() {
    super.initState();
    AppFab._ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < AppFab.compactBelow;

    // 柔和毛玻璃质感底色，比传统纯蓝实心 FAB 更轻盈、不抢视线
    final bg = isDark
        ? cs.surfaceContainerHighest.withValues(alpha: 0.92)
        : cs.surface.withValues(alpha: 0.94);
    final accent = cs.primary;
    final borderColor = accent.withValues(alpha: isDark ? 0.42 : 0.26);

    return ValueListenableBuilder<bool>(
      valueListenable: AppFab.collapsed,
      builder: (context, isCollapsed, _) {
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.88, end: 1).animate(anim),
              alignment: Alignment.centerRight,
              child: child,
            ),
          ),
          child: isCollapsed
              ? _CollapsedEdgeTab(
                  key: const ValueKey('fab-collapsed'),
                  label: widget.label,
                  accent: accent,
                  bg: bg,
                  borderColor: borderColor,
                  onExpand: () => AppFab.setCollapsed(false),
                )
              : GestureDetector(
                  key: ValueKey('fab-expanded-$compact'),
                  onHorizontalDragEnd: (d) {
                    if ((d.primaryVelocity ?? 0) > 120) {
                      AppFab.setCollapsed(true);
                    }
                  },
                  child: Container(
                    height: compact ? 40 : 42,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: borderColor, width: 1.1),
                      boxShadow: AppColors.softShadow(context, tint: accent),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Material(
                      color: Colors.transparent,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Tooltip(
                            message: widget.label,
                            child: InkWell(
                              onTap: widget.onPressed,
                              onLongPress: () => AppFab.setCollapsed(true),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  compact ? 11 : 14,
                                  0,
                                  compact ? 9 : 11,
                                  0,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconTheme.merge(
                                      data: IconThemeData(size: compact ? 18 : 19, color: accent),
                                      child: widget.icon,
                                    ),
                                    if (!compact) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        widget.label,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: isDark ? Colors.white : AppColors.navy,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 18,
                            color: AppColors.borderOf(context),
                          ),
                          Tooltip(
                            message: '收起快捷按钮',
                            child: InkWell(
                              onTap: () => AppFab.setCollapsed(true),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
                                child: Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: cs.outline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

/// 收起后的极简半透明贴边小拉手：仅 26×34，完全不遮挡页面内容
class _CollapsedEdgeTab extends StatelessWidget {
  const _CollapsedEdgeTab({
    super.key,
    required this.label,
    required this.accent,
    required this.bg,
    required this.borderColor,
    required this.onExpand,
  });

  final String label;
  final Color accent;
  final Color bg;
  final Color borderColor;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '展开「$label」',
      child: Opacity(
        opacity: 0.72,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(color: borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          elevation: 1,
          child: InkWell(
            onTap: onExpand,
            child: SizedBox(
              width: 28,
              height: 36,
              child: Icon(Icons.chevron_left_rounded, size: 18, color: accent),
            ),
          ),
        ),
      ),
    );
  }
}
