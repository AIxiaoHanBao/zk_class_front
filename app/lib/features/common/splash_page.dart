import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../auth/session.dart';

class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF0A1222), Color(0xFF10203E), Color(0xFF0C1528)]
                : const [Color(0xFFEAF3FF), Color(0xFFF6FAFF), Color(0xFFEBF7FE)],
          ),
        ),
        child: Center(
          child: session.hasError
              ? ErrorStateView(
                  message: '${session.error}',
                  onRetry: () => ref.invalidate(sessionProvider),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: theme.colorScheme.surface.withValues(alpha: isDark ? 0.85 : 0.95),
                        boxShadow: AppColors.softShadow(context, tint: AppColors.blue),
                      ),
                      child: const BrandMark(size: 72),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      kBrandName,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        letterSpacing: 6,
                        color: isDark ? Colors.white : AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '让每一次学习井然有序',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: 110,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: const LinearProgressIndicator(minHeight: 4),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
