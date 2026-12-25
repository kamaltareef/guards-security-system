import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// `.brand-mark`: פסים של 7 פיקסלים ב-‎-45°. 34×34 בכותרת, 56×56 בכניסה וב-splash.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key}) : size = 34, radius = 8;
  const BrandMark.large({super.key}) : size = 56, radius = 12;

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CustomPaint(
        size: Size.square(size),
        painter: const _StripesPainter(),
      ),
    );
  }
}

class _StripesPainter extends CustomPainter {
  const _StripesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppTokens.signalInk);
    final stripe = Paint()
      ..color = AppTokens.signal
      ..strokeWidth = 7;
    // הגרדיאנט מתחיל בפינה הימנית התחתונה ומתקדם לשמאלית העליונה.
    final unit = math.sqrt1_2;
    final length = size.width * 2;
    for (var t = 3.5; t < length; t += 14) {
      final center = Offset(size.width - unit * t, size.height - unit * t);
      final along = Offset(unit * length, -unit * length);
      canvas.drawLine(center - along, center + along, stripe);
    }
  }

  @override
  bool shouldRepaint(_StripesPainter oldDelegate) => false;
}
