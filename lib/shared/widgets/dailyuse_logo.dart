import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Vector brand mark matching the exact DailyUse SVG logo (Light & Dark variants).
class DailyUseLogo extends StatelessWidget {
  final double size;
  const DailyUseLogo({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DailyUseLogoPainter(isDark: isDark),
      ),
    );
  }
}

class _DailyUseLogoPainter extends CustomPainter {
  final bool isDark;
  const _DailyUseLogoPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 104.0;
    final sy = size.height / 104.0;
    canvas.save();
    canvas.scale(sx, sy);

    final bgColor = isDark ? const Color(0xFFA9FFD6) : const Color(0xFF087F68);
    final dColor = isDark ? const Color(0xFF102F29) : Colors.white;
    final checkColor =
        isDark ? const Color(0xFF087F68) : const Color(0xFFA9FFD6);

    // Rounded background square
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 104, 104),
        const Radius.circular(25.35),
      ),
      Paint()..color = bgColor,
    );

    // Geometric "D" (even-odd)
    final dPath = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(20.8, 15.6)
      ..lineTo(49.4, 15.6)
      ..cubicTo(73.45, 15.6, 88.4, 29.25, 88.4, 52.0)
      ..cubicTo(88.4, 74.75, 73.45, 88.4, 49.4, 88.4)
      ..lineTo(20.8, 88.4)
      ..cubicTo(17.94, 88.4, 15.6, 86.06, 15.6, 83.2)
      ..lineTo(15.6, 20.8)
      ..cubicTo(15.6, 17.94, 17.94, 15.6, 20.8, 15.6)
      ..close()
      ..moveTo(35.1, 33.8)
      ..lineTo(35.1, 70.2)
      ..lineTo(48.75, 70.2)
      ..cubicTo(61.75, 70.2, 70.2, 63.7, 70.2, 52.0)
      ..cubicTo(70.2, 40.3, 61.75, 33.8, 48.75, 33.8)
      ..lineTo(35.1, 33.8)
      ..close();
    canvas.drawPath(dPath, Paint()..color = dColor);

    // Checkmark inside the "D"
    final checkPath = Path()
      ..moveTo(40.95, 51.35)
      ..lineTo(42.9, 49.4)
      ..cubicTo(43.68, 48.62, 44.85, 48.62, 45.63, 49.4)
      ..lineTo(50.7, 54.47)
      ..lineTo(62.27, 42.9)
      ..cubicTo(63.05, 42.12, 64.22, 42.12, 65.0, 42.9)
      ..lineTo(66.95, 44.85)
      ..cubicTo(67.73, 45.63, 67.73, 46.8, 66.95, 47.58)
      ..lineTo(52.065, 62.465)
      ..cubicTo(51.285, 63.245, 50.115, 63.245, 49.335, 62.465)
      ..lineTo(40.95, 54.08)
      ..cubicTo(40.17, 53.3, 40.17, 52.13, 40.95, 51.35)
      ..close();
    canvas.drawPath(checkPath, Paint()..color = checkColor);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DailyUseLogoPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
