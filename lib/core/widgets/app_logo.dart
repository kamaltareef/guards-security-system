import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// הלוגו של המערכת (אייקון האפליקציה): מגן שהמסגרת שלו מפוספסת כמו מחסום,
/// ובתוכו חור מנעול. מצויר על משטח של 100×100, כמו `docs/logo.svg`.
///
/// `background` ריק = רק הצורות הצהובות על רקע שקוף (השכבה הקדמית של האייקון
/// המתאים באנדרואיד). `radius` הוא רדיוס הפינות של הרקע, ביחידות של 100.
class AppLogoPainter extends CustomPainter {
  const AppLogoPainter({
    this.background = logoBackground,
    this.radius = 22,
  });

  /// `ink` של המצב הבהיר.
  static const logoBackground = Color(0xFF14202A);

  final Color? background;
  final double radius;

  static const _stroke = 9.0;
  static const _period = 8.0;
  static const _edge = 1.5;

  /// המגן, מורד ב-2.5 כדי שיהיה במרכז האנכי (כולל עובי המסגרת).
  static Path shield() => Path()
    ..moveTo(50, 14.5)
    ..lineTo(78, 24.5)
    ..lineTo(78, 47.5)
    ..cubicTo(78, 65.5, 66, 77.5, 50, 85.5)
    ..cubicTo(34, 77.5, 22, 65.5, 22, 47.5)
    ..lineTo(22, 24.5)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    const area = Rect.fromLTWH(0, 0, 100, 100);

    if (background case final bg?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(area, Radius.circular(radius)),
        Paint()..color = bg,
      );
    }

    // המסגרת: קו המגן הוא מסכה, ושכבת הפסים מורכבת עליו ב-srcIn. מצב מיזוג
    // חל רק איפה שמציירים, ולכן הפסים בשכבה משלה: היא מכסה את כל המשטח, כך
    // שגם הרווחים השקופים שבין הפסים מוחקים את המסכה.
    canvas.saveLayer(area, Paint());
    canvas.drawPath(
      shield(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFFFFFFF),
    );
    canvas.saveLayer(area, Paint()..blendMode = BlendMode.srcIn);
    final stripe = Paint()
      ..color = AppTokens.signal
      ..strokeWidth = _period / 2;
    // פסים ב-45° ("/"), במרווח של 8 בניצב להם, כמו ה-pattern ב-SVG.
    final n = Offset(math.sqrt1_2, math.sqrt1_2);
    final along = Offset(math.sqrt1_2, -math.sqrt1_2) * 160;
    for (var t = _period / 4; t < 150; t += _period) {
      final center = n * t;
      canvas.drawLine(center - along, center + along, stripe);
    }
    canvas.restore();
    canvas.restore();

    // שוליים דקים משני צדי המסגרת, כמו סרט מחסום. בלעדיהם, איפה שהקו מקביל
    // לפסים (הצד הימני התחתון) צורת המגן נעלמת.
    canvas.saveLayer(area, Paint());
    canvas.drawPath(
      shield(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeJoin = StrokeJoin.round
        ..color = AppTokens.signal,
    );
    canvas.drawPath(
      shield(),
      Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke - 2 * _edge
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();

    // חור המנעול.
    final keyhole = Paint()..color = AppTokens.signal;
    canvas.drawCircle(const Offset(50, 42.5), 7, keyhole);
    canvas.drawPath(
      Path()
        ..moveTo(46, 45.5)
        ..lineTo(44, 58.5)
        ..lineTo(56, 58.5)
        ..lineTo(54, 45.5)
        ..close(),
      keyhole,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(AppLogoPainter oldDelegate) =>
      oldDelegate.background != background || oldDelegate.radius != radius;
}
