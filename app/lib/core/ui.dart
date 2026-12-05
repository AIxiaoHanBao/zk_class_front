import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 轻量触觉反馈（Web 上静默跳过，移动端提供细腻确认手感）
void hapticTap() {
  if (!kIsWeb) {
    HapticFeedback.lightImpact();
  }
}

void hapticSelect() {
  if (!kIsWeb) {
    HapticFeedback.selectionClick();
  }
}

/// 宽屏自适应居中内容容器，避免 Web / 平板端卡片过度拉伸
class PageContent extends StatelessWidget {
  const PageContent({
    super.key,
    required this.child,
    this.maxWidth = 1040,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// 响应式列表/网格：宽屏自动双列排布，手机端保持舒适单列
class ResponsiveCards extends StatelessWidget {
  const ResponsiveCards({
    super.key,
    required this.children,
    this.breakpoint = 720,
    this.spacing = 12,
  });

  final List<Widget> children;
  final double breakpoint;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint || children.length == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < children.length; i++) ...[
                children[i],
                if (i + 1 < children.length) SizedBox(height: spacing),
              ],
            ],
          );
        }
        final cols = constraints.maxWidth >= 1160 ? 3 : 2;
        final rows = <Widget>[];
        for (int i = 0; i < children.length; i += cols) {
          final slice = children.sublist(i, (i + cols).clamp(0, children.length));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int j = 0; j < cols; j++) ...[
                    Expanded(
                      child: j < slice.length ? slice[j] : const SizedBox.shrink(),
                    ),
                    if (j + 1 < cols) SizedBox(width: spacing),
                  ],
                ],
              ),
            ),
          );
          if (i + cols < children.length) rows.add(SizedBox(height: spacing));
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
      },
    );
  }
}

/// 带轻阴影、柔和描边与圆角的高质感卡片
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.gradient,
    this.color,
    this.borderColor,
    this.radius = AppTheme.cardRadius,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final br = BorderRadius.circular(radius);
    final box = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? scheme.surface) : null,
        gradient: gradient,
        borderRadius: br,
        border: Border.all(
          color: borderColor ?? AppColors.borderOf(context),
          width: 1,
        ),
        boxShadow: shadow ? AppColors.softShadow(context) : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                onTap: () {
                  hapticSelect();
                  onTap!();
                },
                borderRadius: br,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
    return box;
  }
}

/// 统一图标徽章：柔和浅底或渐变圆角方块
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    this.color,
    this.size = 20,
    this.boxSize = 38,
    this.radius = 12,
    this.gradient,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final double boxSize;
  final double radius;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: boxSize,
      height: boxSize,
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null ? c.withValues(alpha: isDark ? 0.22 : 0.12) : null,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size, color: gradient != null ? Colors.white : c),
    );
  }
}

/// 精致胶囊状态标签
class StatusPill extends StatelessWidget {
  const StatusPill(
    this.text, {
    super.key,
    required this.color,
    this.icon,
    this.filled = false,
  });

  final String text;
  final Color color;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = filled ? color : color.withValues(alpha: isDark ? 0.22 : 0.11);
    final fg = filled ? Colors.white : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg, height: 1.2),
          ),
        ],
      ),
    );
  }
}

/// 分组标题行（带图标徽章 + 可选右侧操作）
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.icon,
    this.iconColor,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final IconData? icon;
  final Color? iconColor;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        if (icon != null) ...[
          IconBadge(icon: icon!, color: iconColor, size: 18, boxSize: 34, radius: 10),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              if (subtitle != null)
                Text(subtitle!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// 唯美空态引导组件：浅光晕圆形图标底 + 标题 + 副标 + 行动按钮
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.secondaryAction,
    this.color,
    this.topPadding = 56,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final Widget? secondaryAction;
  final Color? color;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = color ?? cs.primary;
    final isDark = theme.brightness == Brightness.dark;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: EdgeInsets.fromLTRB(28, topPadding, 28, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      c.withValues(alpha: isDark ? 0.28 : 0.16),
                      c.withValues(alpha: 0.02),
                    ],
                  ),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: isDark ? 0.22 : 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 30, color: c),
                ),
              ),
              const SizedBox(height: 18),
              Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: cs.outline, height: 1.55),
              ),
              if (action != null) ...[
                const SizedBox(height: 22),
                action!,
              ],
              if (secondaryAction != null) ...[
                const SizedBox(height: 10),
                secondaryAction!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 统一错误恢复视图
class ErrorStateView extends StatelessWidget {
  const ErrorStateView({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyStateView(
      icon: Icons.cloud_off_rounded,
      color: Theme.of(context).colorScheme.error,
      title: '加载遇到一点问题',
      message: message,
      action: FilledButton.tonalIcon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: const Text('重新加载'),
      ),
    );
  }
}

/// 用户友好搜索框：带实时清除按钮与明确搜索提交体验
class ClearableSearchBar extends StatefulWidget {
  const ClearableSearchBar({
    super.key,
    required this.hintText,
    required this.onSearch,
    this.initialValue = '',
  });

  final String hintText;
  final ValueChanged<String> onSearch;
  final String initialValue;

  @override
  State<ClearableSearchBar> createState() => _ClearableSearchBarState();
}

class _ClearableSearchBarState extends State<ClearableSearchBar> {
  late final TextEditingController _ctl = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _clear() {
    _ctl.clear();
    widget.onSearch('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SearchBar(
      controller: _ctl,
      hintText: widget.hintText,
      leading: Icon(Icons.search_rounded, color: cs.outline),
      onChanged: (_) => setState(() {}),
      onSubmitted: (v) => widget.onSearch(v.trim()),
      trailing: [
        if (_ctl.text.isNotEmpty) ...[
          IconButton(
            tooltip: '清空',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 18, color: cs.outline),
            onPressed: _clear,
          ),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              minimumSize: const Size(52, 34),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => widget.onSearch(_ctl.text.trim()),
            child: const Text('搜索', style: TextStyle(fontSize: 13)),
          ),
        ],
      ],
    );
  }
}

/// 统一二次确认弹窗（危险操作使用警示色按钮，防止误触）
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool destructive = false,
}) async {
  final cs = Theme.of(context).colorScheme;
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(cancelLabel)),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError)
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(confirmLabel),
            ),
          ],
        ),
      ) ??
      false;
}
