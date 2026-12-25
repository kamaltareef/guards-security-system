// מצייר את התוויות שעל התמונה המדומה, כי לחבילת image אין גופן עברי.
// הרצה: flutter test tool/render_map_labels.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _labels = [
  ('1', 1120.0, 940.0, 170.0),
  ('2', 1120.0, 1200.0, 170.0),
  ('3', 945.0, 640.0, 170.0),
  ('4', 675.0, 1090.0, 170.0),
  ('אושרה', 1700.0, 985.0, 76.0),
  ('מסדרון\nמזרחי', 1690.0, 1255.0, 70.0),
  ('צילרים', 1140.0, 1440.0, 58.0),
];

void main() {
  testWidgets('labels', (tester) async {
    await tester.runAsync(() async {
      final bytes = File('assets/fonts/Rubik[wght].ttf').readAsBytesSync();
      final loader = FontLoader('Rubik')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      for (final (text, x, y, size) in _labels) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: 'Rubik',
              fontSize: size,
              height: 1.1,
              color: const Color(0xFFC01F1C),
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
        )..layout();
        painter.paint(
          canvas,
          Offset(x - painter.width / 2, y - painter.height / 2),
        );
      }
      // חץ מהצילרים לתווית. ב-Rubik אין את התו של החץ.
      final arrow = Paint()
        ..color = const Color(0xFFC01F1C)
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        const Offset(1325, 1440),
        const Offset(1240, 1440),
        arrow,
      );
      canvas.drawLine(
        const Offset(1240, 1440),
        const Offset(1262, 1424),
        arrow,
      );
      canvas.drawLine(
        const Offset(1240, 1440),
        const Offset(1262, 1456),
        arrow,
      );
      final image = await recorder.endRecording().toImage(2400, 1800);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('tool/map_labels.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}
