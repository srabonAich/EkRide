import 'package:flutter/material.dart';

class ChatWallpaperPainter extends CustomPainter {
  final bool isDark;

  ChatWallpaperPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..color = isDark ? const Color(0xFF0B141A) : const Color(0xFFE5DDD5);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final patternPaint = Paint()
      ..color = isDark
          ? const Color(0xFFFFFFFF).withValues(alpha: 0.03)
          : const Color(0xFF000000).withValues(alpha: 0.035)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    const spacing = 64.0;
    for (double y = 16; y < size.height + spacing; y += spacing) {
      for (double x = 16; x < size.width + spacing; x += spacing) {
        final offsetX = ((y ~/ spacing) % 2 == 0) ? 0.0 : spacing / 2;
        final cx = x + offsetX;
        final cy = y;

        // Subtle geometric doodle tiles (chat bubble, pin, circle, car arc)
        canvas.drawCircle(Offset(cx, cy), 6, patternPaint);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx + 28, cy + 20), width: 14, height: 10),
            const Radius.circular(3),
          ),
          patternPaint,
        );
        canvas.drawLine(
          Offset(cx - 14, cy + 24),
          Offset(cx - 6, cy + 32),
          patternPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant ChatWallpaperPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}
