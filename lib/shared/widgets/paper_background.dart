import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Subtle dot-grid paper notebook canvas that adapts cleanly to Light & Dark modes.
class PaperBackground extends StatelessWidget {
  final Widget child;
  const PaperBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final dotColor = isDark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.055)
        : const Color(0xFF7B6F5C).withValues(alpha: 0.14);

    return CustomPaint(
      painter: _DotGridPainter(dotColor: dotColor),
      child: child,
    );
  }
}

class _DotGridPainter extends CustomPainter {
  final Color dotColor;
  const _DotGridPainter({required this.dotColor});

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 22.0;
    final paint = Paint()..color = dotColor;
    for (double y = spacing / 2; y < size.height; y += spacing) {
      for (double x = spacing / 2; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor;
}
