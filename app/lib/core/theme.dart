import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

/// 知序品牌主题：取自 logo 的藏青 + 亮蓝 + 青色，白底、大圆角、轻边框。
class AppColors {
  static const navy = Color(0xFF0B3A8C); // 字标藏青，用于标题和深色强调
  static const blue = Color(0xFF1565E0); // 主色
  static const sky = Color(0xFF3BA5F5); // 辅助蓝
  static const cyan = Color(0xFF33CFF5); // 高光青，AI 生成内容
  static const mark = Color(0xFFFFB547); // 视频标记点，蓝底上的唯一暖色
  static const page = Color(0xFFF5F8FE); // 浅色页面底
  static const nightPage = Color(0xFF0C1424);
  static const nightSurface = Color(0xFF141E33);

  /// logo 同款渐变：藏青 → 亮蓝 → 青
  static const brandGradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [navy, blue, cyan],
  );
}

class AppTheme {
  static const radius = 16.0;
  static const fontFamily = 'NotoSansSC';
  static const fontFallback = ['PingFang SC', 'HarmonyOS Sans SC', 'MiSans', 'Noto Sans CJK SC'];

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final isDark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.blue,
      brightness: b,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      primary: isDark ? const Color(0xFF6FA8FF) : AppColors.blue,
      onPrimary: isDark ? AppColors.nightPage : Colors.white,
      surface: isDark ? AppColors.nightSurface : Colors.white,
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? AppColors.nightPage : AppColors.page,
      // 内置字体（pubspec.yaml 的 NotoSansSC），全平台统一字形；子集外的生僻字交给系统字体
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        shape: shape.copyWith(side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF1B2740) : const Color(0xFFEEF3FC),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(radius), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          // 不用 Size.fromHeight（最小宽度无限）：放在列表行尾等位置会撑爆布局；需要占满一行的地方由父布局拉伸
          minimumSize: const Size(64, 48),
          shape: shape,
          // 按钮的 textStyle 不继承主题字体，必须显式指定，否则 Web 会回退去 Google 下载中文字体
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );
  }
}
