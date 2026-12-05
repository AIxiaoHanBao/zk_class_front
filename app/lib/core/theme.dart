import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

/// 知序品牌视觉色板：清雅柔和的静蓝与暖玉白画布，辅以温润多色语义点缀，久看不累。
class AppColors {
  static const navy = Color(0xFF1F2F4D); // 柔墨藏青，用于标题与深色文字
  static const blue = Color(0xFF3B6FD8); // 柔和知序蓝（降饱和，告别刺眼浓蓝）
  static const sky = Color(0xFF5FA8F5); // 轻盈晴蓝
  static const cyan = Color(0xFF3CC7D6); // 清澈湖青，AI 能力与智能生成内容标识
  static const cyanDeep = Color(0xFF0E8FA3); // 浅底上更易读的青色文字
  static const mark = Color(0xFFF5A63B); // 视频标记点，温润琥珀暖色
  static const success = Color(0xFF1A9E72); // 鼠尾草翡翠绿：完成 / 已掌握 / 自律
  static const warning = Color(0xFFE8931E); // 柔琥珀：提醒 / 模糊
  static const danger = Color(0xFFDF5258); // 柔和珊瑚红：疑问 / 逾期 / 警示
  static const indigo = Color(0xFF6B6CE8); // 柔和鸢尾紫：复习 / 扩展能力
  static const coral = Color(0xFFE66D57); // 温暖番茄珊瑚：番茄专注主色

  static const page = Color(0xFFF7F8FC); // 轻盈暖雾白画布（更透气）
  static const surfaceSoft = Color(0xFFF1F4FA); // 浅色次级浮层/输入框底
  static const borderLight = Color(0xFFE5EBF5); // 细腻浅灰蓝描边

  static const nightPage = Color(0xFF0D1422); // 深色星夜画布
  static const nightSurface = Color(0xFF151F33); // 深色卡片底
  static const nightSurfaceSoft = Color(0xFF1C2942); // 深色次级浮层/输入框底
  static const borderDark = Color(0xFF253554); // 深色细描边

  /// 轻盈品牌渐变：柔蓝 → 晴蓝 → 清青
  static const brandGradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFF3E6ED4), Color(0xFF5995EB), Color(0xFF4CC6D8)],
  );

  /// 浅色柔和晨曦瓷白渐变：用于首页迎宾卡与个人名片，清透不厚重
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFFFFF), Color(0xFFF3F7FF), Color(0xFFEFF8F6)],
  );

  /// 深色模式下的柔和星夜渐变
  static const heroDarkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF162238), Color(0xFF1A2B48), Color(0xFF15303F)],
  );

  /// AI 特性柔和浅渐变底
  static LinearGradient aiTintGradient(bool isDark) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? [const Color(0xFF14273F), const Color(0xFF132E3E)]
            : [const Color(0xFFF4FAFF), const Color(0xFFEEFAF8)],
      );

  static Color borderOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? borderDark : borderLight;

  static Color softSurfaceOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? nightSurfaceSoft : surfaceSoft;

  static Color aiColorOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? cyan : cyanDeep;

  static List<BoxShadow> softShadow(BuildContext context, {Color? tint}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ];
    }
    return [
      BoxShadow(
        color: (tint ?? navy).withValues(alpha: 0.06),
        blurRadius: 20,
        offset: const Offset(0, 6),
      ),
      BoxShadow(
        color: (tint ?? navy).withValues(alpha: 0.025),
        blurRadius: 4,
        offset: const Offset(0, 1),
      ),
    ];
  }
}

class AppTheme {
  static const radius = 16.0;
  static const cardRadius = 20.0;
  static const fontFamily = 'NotoSansSC';
  static const fontFallback = ['PingFang SC', 'HarmonyOS Sans SC', 'MiSans', 'Noto Sans CJK SC'];

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static TextStyle _ts({double? size, FontWeight? weight, Color? color, double? height, double? letterSpacing}) =>
      TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFallback,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  static ThemeData _build(Brightness b) {
    final isDark = b == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final softFill = isDark ? AppColors.nightSurfaceSoft : AppColors.surfaceSoft;

    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.blue,
      brightness: b,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      primary: isDark ? const Color(0xFF6EA8FF) : AppColors.blue,
      onPrimary: isDark ? AppColors.nightPage : Colors.white,
      surface: isDark ? AppColors.nightSurface : Colors.white,
      outline: isDark ? const Color(0xFF8396B5) : const Color(0xFF6B7D99),
      outlineVariant: borderColor,
    );

    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(cardRadius),
      side: BorderSide(color: borderColor.withValues(alpha: isDark ? 0.8 : 0.9), width: 1),
    );

    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
    final bodyColor = isDark ? const Color(0xFFE8EFFA) : const Color(0xFF17223B);
    final displayColor = isDark ? const Color(0xFFF3F7FF) : AppColors.navy;
    // 先调整字号与字重，再统一 apply 字体与颜色，确保所有 TextStyle 的 color 均非空（兼容 flutter_quill 等组件）
    final textTheme = base.textTheme
        .copyWith(
          headlineMedium: base.textTheme.headlineMedium?.copyWith(fontSize: 26, fontWeight: FontWeight.w700, height: 1.25),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(fontSize: 22, fontWeight: FontWeight.w700, height: 1.3),
          titleLarge: base.textTheme.titleLarge?.copyWith(fontSize: 19, fontWeight: FontWeight.w600, height: 1.35),
          titleMedium: base.textTheme.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 1.35),
          titleSmall: base.textTheme.titleSmall?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.35),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w400, height: 1.55),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.w400, height: 1.5),
          bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w400, height: 1.4),
          labelLarge: base.textTheme.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
          labelMedium: base.textTheme.labelMedium?.copyWith(fontSize: 12, fontWeight: FontWeight.w500),
        )
        .apply(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          bodyColor: bodyColor,
          displayColor: displayColor,
        );

    return base.copyWith(
      scaffoldBackgroundColor: isDark ? AppColors.nightPage : AppColors.page,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        iconTheme: IconThemeData(color: scheme.onSurface),
        titleTextStyle: _ts(
          size: 20,
          weight: FontWeight.w700,
          color: isDark ? const Color(0xFFF3F7FF) : AppColors.navy,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: cardShape,
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(
        color: borderColor.withValues(alpha: 0.75),
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        iconColor: scheme.primary,
        titleTextStyle: _ts(
          size: 15,
          weight: FontWeight.w500,
          color: isDark ? const Color(0xFFE8EFFA) : const Color(0xFF17223B),
        ),
        subtitleTextStyle: _ts(
          size: 12.5,
          color: scheme.outline,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: softFill,
        hintStyle: _ts(size: 14, color: scheme.outline.withValues(alpha: 0.85)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor.withValues(alpha: 0.6)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor.withValues(alpha: 0.6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.error),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          // 不用 Size.fromHeight（最小宽度无限）：放在列表行尾等位置会撑爆布局
          minimumSize: const Size(64, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: buttonShape,
          elevation: 0,
          textStyle: _ts(size: 15, weight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: buttonShape,
          side: BorderSide(color: borderColor, width: 1.2),
          textStyle: _ts(size: 14.5, weight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: _ts(size: 14, weight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 3,
        highlightElevation: 5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        extendedTextStyle: _ts(size: 14.5, weight: FontWeight.w600),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surface,
        selectedColor: scheme.primary.withValues(alpha: isDark ? 0.25 : 0.13),
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: _ts(size: 13, weight: FontWeight.w500, color: scheme.onSurface),
        secondaryLabelStyle: _ts(size: 13, weight: FontWeight.w600, color: scheme.primary),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: scheme.surface,
          selectedBackgroundColor: scheme.primary.withValues(alpha: isDark ? 0.28 : 0.14),
          selectedForegroundColor: scheme.primary,
          foregroundColor: scheme.outline,
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: _ts(size: 13.5, weight: FontWeight.w600),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(scheme.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: borderColor)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
        hintStyle: WidgetStatePropertyAll(_ts(size: 14, color: scheme.outline)),
        textStyle: WidgetStatePropertyAll(_ts(size: 14, color: scheme.onSurface)),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: scheme.primary, width: 3),
          borderRadius: const BorderRadius.all(Radius.circular(3)),
        ),
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.outline,
        labelStyle: _ts(size: 15, weight: FontWeight.w700),
        unselectedLabelStyle: _ts(size: 15, weight: FontWeight.w500),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primary.withValues(alpha: isDark ? 0.16 : 0.11),
        circularTrackColor: scheme.primary.withValues(alpha: isDark ? 0.16 : 0.11),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: _ts(size: 18, weight: FontWeight.w700, color: scheme.onSurface),
        contentTextStyle: _ts(size: 14.5, color: scheme.onSurfaceVariant, height: 1.55),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        dragHandleColor: scheme.outline.withValues(alpha: 0.35),
        dragHandleSize: const Size(40, 4),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1F2F4F) : const Color(0xFF15223B),
        contentTextStyle: _ts(size: 13.5, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 4,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.24 : 0.13),
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? scheme.primary : scheme.outline,
            size: selected ? 24 : 22,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return _ts(
            size: 11.5,
            weight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.outline,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.24 : 0.13),
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        selectedIconTheme: IconThemeData(color: scheme.primary, size: 22),
        unselectedIconTheme: IconThemeData(color: scheme.outline, size: 21),
        selectedLabelTextStyle: _ts(size: 12.5, weight: FontWeight.w700, color: scheme.primary),
        unselectedLabelTextStyle: _ts(size: 12.5, weight: FontWeight.w500, color: scheme.outline),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );
  }
}
