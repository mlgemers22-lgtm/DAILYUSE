import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';

/// Quick sun/moon toggle button for switching between Warm Paper Light & Dark Journal.
class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;

    return IconButton(
      tooltip: isDark ? 'Ganti ke Mode Terang (Kertas)' : 'Ganti ke Mode Gelap',
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: Icon(
          isDark ? Icons.wb_sunny_rounded : Icons.dark_mode_rounded,
          key: ValueKey(isDark),
          color: isDark ? AppTheme.warningAmber : context.inkSecondary,
          size: 20,
        ),
      ),
      onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
    );
  }
}
