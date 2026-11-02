// מייצר את תמונת המפה המדומה: dart run tool/gen_mock_map.dart
// התמונה מצוירת כולה כאן, ולא מבוססת על שום מקום אמיתי.
import 'dart:io';
import 'dart:math';

import 'package:image/image.dart' as img;

const width = 1600;
const height = 1200;

img.Color rgb(int r, int g, int b) => img.ColorRgb8(r, g, b);

void building(img.Image map, List<List<int>> corners) {
  final shadow = corners.map((c) => img.Point(c[0] + 12, c[1] + 12)).toList();
  final roof = corners.map((c) => img.Point(c[0], c[1])).toList();
  img.fillPolygon(map, vertices: shadow, color: rgb(52, 56, 50));
  img.fillPolygon(map, vertices: roof, color: rgb(158, 164, 168));
  for (var i = 0; i < roof.length; i++) {
    final a = roof[i];
    final b = roof[(i + 1) % roof.length];
    img.drawLine(
      map,
      x1: a.x.toInt(),
      y1: a.y.toInt(),
      x2: b.x.toInt(),
      y2: b.y.toInt(),
      color: rgb(92, 98, 102),
      thickness: 3,
    );
  }
}

void main() {
  final random = Random(7);
  final map = img.Image(width: width, height: height);

  for (final pixel in map) {
    final n = random.nextInt(9);
    pixel
      ..r = 104 + n
      ..g = 116 + n
      ..b = 84 + n;
  }

  // חצר סלולה
  img.fillRect(
    map,
    x1: 150,
    y1: 120,
    x2: 1450,
    y2: 1080,
    color: rgb(126, 128, 122),
  );

  // דרכים
  final road = rgb(70, 74, 78);
  img.fillRect(map, x1: 0, y1: 610, x2: width, y2: 680, color: road);
  img.fillRect(map, x1: 770, y1: 0, x2: 830, y2: height, color: road);

  // עצים
  for (var i = 0; i < 70; i++) {
    final x = random.nextInt(width);
    final y = random.nextInt(height);
    final insideYard = x > 140 && x < 1460 && y > 110 && y < 1090;
    if (insideYard) continue;
    img.fillCircle(
      map,
      x: x,
      y: y,
      radius: 10 + random.nextInt(14),
      color: rgb(52 + random.nextInt(16), 86 + random.nextInt(20), 48),
    );
  }

  // מבנים. הראשון תואם לפוליגון של המערך ב-map_trial_screen.dart.
  building(map, [
    [300, 250],
    [700, 250],
    [700, 450],
    [625, 560],
    [300, 560],
  ]);
  building(map, [
    [900, 220],
    [1370, 220],
    [1370, 540],
    [900, 540],
  ]);
  building(map, [
    [240, 740],
    [700, 740],
    [700, 1010],
    [240, 1010],
  ]);
  building(map, [
    [900, 760],
    [1200, 760],
    [1200, 1020],
    [900, 1020],
  ]);

  img.drawString(
    map,
    'MOCK MAP',
    font: img.arial48,
    x: 24,
    y: height - 72,
    color: rgb(255, 255, 255),
  );

  final bytes = img.encodeJpg(map, quality: 70);
  File('assets/mock/site-mock.jpg').writeAsBytesSync(bytes);
  stdout.writeln('assets/mock/site-mock.jpg: ${bytes.length} bytes');
}
