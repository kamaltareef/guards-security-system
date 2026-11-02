// מייצר את תמונת המפה המדומה: dart run tool/gen_mock_map.dart
// התמונה נראית כמו צילום אווירי, אבל היא מצוירת כולה כאן ולא מבוססת על שום מקום
// אמיתי. אסור להחליף אותה בצילום של האתר האמיתי (ראו CLAUDE.md).
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

const width = 2400;
const height = 1800;

typedef Rgb = (double, double, double);
typedef Corners = List<List<int>>;

final random = Random(7);
final buffer = Float32List(width * height * 3);
final shadow = Float32List(width * height);

// ---- רעש ----

final _lattice = Float64List.fromList(
  List.generate(1 << 16, (_) => random.nextDouble()),
);

double _at(int x, int y) => _lattice[(x & 255) << 8 | (y & 255)];

double _smooth(double t) => t * t * (3 - 2 * t);

double valueNoise(double x, double y) {
  final ix = x.floor();
  final iy = y.floor();
  final fx = _smooth(x - ix);
  final fy = _smooth(y - iy);
  final top = _at(ix, iy) * (1 - fx) + _at(ix + 1, iy) * fx;
  final bottom = _at(ix, iy + 1) * (1 - fx) + _at(ix + 1, iy + 1) * fx;
  return top * (1 - fy) + bottom * fy;
}

double fbm(double x, double y, [int octaves = 4]) {
  var sum = 0.0;
  var amplitude = 0.5;
  var total = 0.0;
  for (var i = 0; i < octaves; i++) {
    sum += valueNoise(x, y) * amplitude;
    total += amplitude;
    x = x * 2 + 17;
    y = y * 2 + 31;
    amplitude /= 2;
  }
  return sum / total;
}

// ---- ציור ----

void put(int x, int y, Rgb c) {
  if (x < 0 || y < 0 || x >= width || y >= height) return;
  final i = (y * width + x) * 3;
  buffer[i] = c.$1;
  buffer[i + 1] = c.$2;
  buffer[i + 2] = c.$3;
}

void blendPixel(int x, int y, Rgb c, double a) {
  if (x < 0 || y < 0 || x >= width || y >= height) return;
  final i = (y * width + x) * 3;
  buffer[i] = buffer[i] * (1 - a) + c.$1 * a;
  buffer[i + 1] = buffer[i + 1] * (1 - a) + c.$2 * a;
  buffer[i + 2] = buffer[i + 2] * (1 - a) + c.$3 * a;
}

void rect(int x1, int y1, int x2, int y2, Rgb Function(int x, int y) color) {
  for (var y = max(y1, 0); y < min(y2, height); y++) {
    for (var x = max(x1, 0); x < min(x2, width); x++) {
      put(x, y, color(x, y));
    }
  }
}

bool inside(int x, int y, Corners poly) {
  var hit = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final a = poly[i];
    final b = poly[j];
    if ((a[1] > y) != (b[1] > y) &&
        x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]) {
      hit = !hit;
    }
  }
  return hit;
}

void castShadow(int x1, int y1, int x2, int y2, bool Function(int, int) hit) {
  for (var y = max(y1, 0); y < min(y2, height); y++) {
    for (var x = max(x1, 0); x < min(x2, width); x++) {
      if (hit(x, y)) shadow[y * width + x] = 1;
    }
  }
}

void applyShadows() {
  var mask = shadow;
  for (var pass = 0; pass < 2; pass++) {
    final next = Float32List(mask.length);
    const r = 2;
    for (var y = r; y < height - r; y++) {
      for (var x = r; x < width - r; x++) {
        var sum = 0.0;
        for (var d = -r; d <= r; d++) {
          sum += mask[y * width + x + d] + mask[(y + d) * width + x];
        }
        next[y * width + x] = sum / (4 * r + 2);
      }
    }
    mask = next;
  }
  for (var i = 0; i < mask.length; i++) {
    final k = 1 - 0.58 * mask[i];
    buffer[i * 3] *= k;
    buffer[i * 3 + 1] *= k * 1.01;
    buffer[i * 3 + 2] *= k * 1.04;
  }
  shadow.fillRange(0, shadow.length, 0);
}

// ---- שטח ----

const yardLeft = 225;
const yardTop = 180;
const yardRight = 2175;
const yardBottom = 1620;
const roadTop = 915;
const roadBottom = 1020;
const roadLeft = 1155;
const roadRight = 1245;

bool inYard(int x, int y) =>
    x > yardLeft - 12 &&
    x < yardRight + 12 &&
    y > yardTop - 12 &&
    y < yardBottom + 12;

bool onRoad(int x, int y) =>
    (y > roadTop - 24 && y < roadBottom + 24) ||
    (x > roadLeft - 24 && x < roadRight + 24);

void drawGround() {
  rect(0, 0, width, height, (x, y) {
    final patch = fbm(x / 210, y / 210);
    final detail = fbm(x / 9, y / 9, 3) - 0.5;
    final green = ((patch - 0.42) * 3.2).clamp(0.0, 1.0);
    return (
      150 - green * 58 + detail * 34,
      132 - green * 22 + detail * 32,
      96 - green * 34 + detail * 26,
    );
  });
}

void drawYard() {
  rect(yardLeft, yardTop, yardRight, yardBottom, (x, y) {
    final slab = fbm(x / 120, y / 120);
    final fine = fbm(x / 5, y / 5, 2) - 0.5;
    final stain = ((fbm(x / 46, y / 46) - 0.6) * 5).clamp(0.0, 1.0);
    final v = 120 + (slab - 0.5) * 34 + fine * 15 - stain * 24;
    return (v + 2, v, v - 4);
  });
  // תפרי יציקה
  for (var x = yardLeft; x < yardRight; x += 150) {
    for (var y = yardTop; y < yardBottom; y++) {
      blendPixel(x, y, (70, 70, 68), 0.22);
    }
  }
  for (var y = yardTop; y < yardBottom; y += 150) {
    for (var x = yardLeft; x < yardRight; x++) {
      blendPixel(x, y, (70, 70, 68), 0.22);
    }
  }
}

Rgb asphalt(int x, int y) {
  final wear = fbm(x / 70, y / 70) - 0.5;
  final fine = fbm(x / 3, y / 3, 2) - 0.5;
  final v = 66 + wear * 22 + fine * 13;
  return (v, v + 1, v + 4);
}

void drawRoads() {
  rect(0, roadTop, width, roadBottom, asphalt);
  rect(roadLeft, 0, roadRight, height, asphalt);
  const paint = (205.0, 205.0, 196.0);
  // קווי שוליים וקו מרוסק במרכז
  for (var x = 0; x < width; x++) {
    if (x > roadLeft && x < roadRight) continue;
    final worn = 0.45 + fbm(x / 30, 3) * 0.45;
    for (var w = 0; w < 3; w++) {
      blendPixel(x, roadTop + 7 + w, paint, worn);
      blendPixel(x, roadBottom - 10 + w, paint, worn);
      if (x % 66 < 34) {
        blendPixel(x, (roadTop + roadBottom) ~/ 2 + w, paint, worn);
      }
    }
  }
  for (var y = 0; y < height; y++) {
    if (y > roadTop && y < roadBottom) continue;
    final worn = 0.45 + fbm(3, y / 30) * 0.45;
    for (var w = 0; w < 3; w++) {
      blendPixel(roadLeft + 7 + w, y, paint, worn);
      blendPixel(roadRight - 10 + w, y, paint, worn);
    }
  }
}

void drawFence() {
  for (var x = yardLeft - 8; x < yardRight + 8; x++) {
    blendPixel(x, yardTop - 8, (40, 42, 40), 0.65);
    blendPixel(x, yardBottom + 8, (40, 42, 40), 0.65);
  }
  for (var y = yardTop - 8; y < yardBottom + 8; y++) {
    blendPixel(yardLeft - 8, y, (40, 42, 40), 0.65);
    blendPixel(yardRight + 8, y, (40, 42, 40), 0.65);
  }
}

// ---- עצים ----

class Tree {
  Tree(this.x, this.y, this.r);
  final int x;
  final int y;
  final int r;

  bool hit(int px, int py, [int offset = 0]) {
    final dx = px - x - offset;
    final dy = py - y - offset;
    final d = sqrt(dx * dx + dy * dy.toDouble());
    return d < r * (0.74 + 0.52 * fbm(px / 7, py / 7, 3));
  }
}

final trees = <Tree>[];

void plantTrees() {
  // פרדס: שורות צפופות מסביב לחצר
  for (var y = 18; y < height; y += 40) {
    for (var x = 18; x < width; x += 44) {
      final px = x + random.nextInt(9) - 4;
      final py = y + random.nextInt(9) - 4;
      if (inYard(px, py) || onRoad(px, py)) continue;
      if (fbm(px / 300 + 9, py / 300) < 0.36) continue;
      if (random.nextDouble() < 0.05) continue;
      trees.add(Tree(px, py, 15 + random.nextInt(6)));
    }
  }
  // עצי נוי בודדים בתוך החצר
  for (final (x, y) in const [
    (262, 215),
    (1110, 225),
    (1300, 235),
    (2130, 225),
    (262, 1575),
    (1130, 1570),
    (1290, 1590),
    (1120, 840),
    (1300, 1070),
  ]) {
    trees.add(Tree(x, y, 26 + random.nextInt(10)));
  }
}

void treeShadows() {
  for (final t in trees) {
    final s = t.r * 2;
    castShadow(t.x - s, t.y - s, t.x + s + 14, t.y + s + 14, (x, y) {
      return t.hit(x, y, 11);
    });
  }
}

void drawTrees() {
  for (final t in trees) {
    final s = t.r * 2;
    final tone = random.nextDouble() * 14;
    for (var y = t.y - s; y < t.y + s; y++) {
      for (var x = t.x - s; x < t.x + s; x++) {
        if (!t.hit(x, y)) continue;
        // אור מהצפון-מערב
        final light = (-(x - t.x) - (y - t.y)) / (t.r * 2.0);
        final leaf = fbm(x / 3.5, y / 3.5, 3) - 0.5;
        put(x, y, (
          58 + tone * 0.6 + light * 24 + leaf * 42,
          72 + tone * 0.8 + light * 30 + leaf * 50,
          46 + light * 14 + leaf * 26,
        ));
      }
    }
  }
}

// ---- מבנים ----

class Building {
  const Building(this.corners, this.base, {this.ribsAcross = false});

  final Corners corners;
  final Rgb base;

  /// כיוון הצלעות בגג.
  final bool ribsAcross;
}

// הראשון תואם לפוליגון של המערך ב-map_trial_screen.dart.
const buildings = [
  Building(
    [
      [450, 375],
      [1050, 375],
      [1050, 675],
      [937, 840],
      [450, 840],
    ],
    (168, 172, 174),
  ),
  Building(
    [
      [1350, 330],
      [2055, 330],
      [2055, 810],
      [1350, 810],
    ],
    (190, 190, 182),
    ribsAcross: true,
  ),
  Building(
    [
      [360, 1110],
      [1050, 1110],
      [1050, 1515],
      [360, 1515],
    ],
    (150, 158, 164),
  ),
  Building(
    [
      [1350, 1140],
      [1800, 1140],
      [1800, 1530],
      [1350, 1530],
    ],
    (178, 170, 158),
    ribsAcross: true,
  ),
];

(int, int, int, int) boundsOf(Corners c) {
  final xs = c.map((p) => p[0]);
  final ys = c.map((p) => p[1]);
  return (xs.reduce(min), ys.reduce(min), xs.reduce(max), ys.reduce(max));
}

void buildingShadows() {
  for (final b in buildings) {
    final (x1, y1, x2, y2) = boundsOf(b.corners);
    castShadow(x1, y1, x2 + 34, y2 + 34, (x, y) {
      return inside(x - 28, y - 28, b.corners);
    });
  }
}

void drawBuilding(Building b) {
  final (x1, y1, x2, y2) = boundsOf(b.corners);
  final midY = (y1 + y2) / 2;
  final midX = (x1 + x2) / 2;
  for (var y = y1; y <= y2; y++) {
    for (var x = x1; x <= x2; x++) {
      if (!inside(x, y, b.corners)) continue;
      final along = b.ribsAcross ? x : y;
      // גג פח: צלעות, שני מדרונות, ולכלוך
      final rib = sin(along * 2 * pi / 11);
      final ribShade = rib > 0.72 ? 12.0 : (rib < -0.72 ? -13.0 : 0.0);
      final slope = b.ribsAcross
          ? (y < midY ? 11.0 : -8.0)
          : (x < midX ? 11.0 : -8.0);
      final grime = (fbm(x / 80, y / 22) - 0.5) * 30;
      final fine = (fbm(x / 4, y / 4, 2) - 0.5) * 7;
      final v = ribShade + slope + grime + fine;
      put(x, y, (b.base.$1 + v, b.base.$2 + v, b.base.$3 + v));
    }
  }
  // רכס, מרזב וחלונות גג
  for (var t = 0; t < 7; t++) {
    if (b.ribsAcross) {
      for (var x = x1; x < x2; x++) {
        if (inside(x, midY.toInt() + t - 3, b.corners)) {
          blendPixel(x, midY.toInt() + t - 3, (232, 232, 226), 0.55);
        }
      }
    } else {
      for (var y = y1; y < y2; y++) {
        if (inside(midX.toInt() + t - 3, y, b.corners)) {
          blendPixel(midX.toInt() + t - 3, y, (232, 232, 226), 0.55);
        }
      }
    }
  }
  for (var y = y1; y <= y2; y++) {
    for (var x = x1; x <= x2; x++) {
      if (!inside(x, y, b.corners)) continue;
      final edge =
          !inside(x - 6, y, b.corners) ||
          !inside(x + 6, y, b.corners) ||
          !inside(x, y - 6, b.corners) ||
          !inside(x, y + 6, b.corners);
      if (edge) blendPixel(x, y, (78, 80, 80), 0.6);
    }
  }
  final w = x2 - x1;
  final h = y2 - y1;
  for (var i = 1; i <= 5; i++) {
    for (var j = 1; j <= 3; j++) {
      final cx = x1 + w * i ~/ 6;
      final cy = y1 + h * j ~/ 4;
      if (!inside(cx - 30, cy - 12, b.corners) ||
          !inside(cx + 30, cy + 12, b.corners)) {
        continue;
      }
      if (j == 2) continue;
      rect(cx - 26, cy - 9, cx + 26, cy + 9, (x, y) {
        final v = fbm(x / 8, y / 8, 2) * 30;
        return (150 + v, 182 + v, 192 + v);
      });
    }
  }
  // יחידות מיזוג על הגג
  for (var i = 0; i < 5; i++) {
    final cx = x1 + 40 + random.nextInt(w - 80);
    final cy = y1 + 40 + random.nextInt(h - 80);
    if (!inside(cx - 16, cy - 16, b.corners) ||
        !inside(cx + 30, cy + 30, b.corners)) {
      continue;
    }
    for (var y = cy - 5; y < cy + 15; y++) {
      for (var x = cx - 5; x < cx + 21; x++) {
        blendPixel(x, y, (40, 42, 44), 0.5);
      }
    }
    rect(cx - 8, cy - 8, cx + 16, cy + 10, (x, y) {
      final fan = sqrt(pow(x - cx - 4, 2) + pow(y - cy - 1, 2));
      final v = fan < 7 ? -38.0 : (fbm(x / 5, y / 5, 2) - 0.5) * 14;
      return (182 + v, 184 + v, 182 + v);
    });
  }
}

// ---- רכבים וחניה ----

const carColors = <Rgb>[
  (226, 226, 222),
  (222, 224, 226),
  (196, 198, 200),
  (150, 152, 156),
  (52, 54, 58),
  (40, 42, 48),
  (150, 34, 34),
  (42, 70, 120),
];

void car(int x, int y, bool upright) {
  final c = carColors[random.nextInt(carColors.length)];
  final w = upright ? 18 : 40;
  final h = upright ? 40 : 18;
  rect(x + 3, y + 3, x + w + 4, y + h + 4, (_, _) => (38, 38, 40));
  rect(x, y, x + w, y + h, (_, _) => c);
  // שמשות
  if (upright) {
    rect(x + 2, y + 9, x + w - 2, y + 15, (_, _) => (30, 40, 50));
    rect(x + 2, y + 29, x + w - 2, y + 33, (_, _) => (30, 40, 50));
  } else {
    rect(x + 9, y + 2, x + 15, y + h - 2, (_, _) => (30, 40, 50));
    rect(x + 29, y + 2, x + 33, y + h - 2, (_, _) => (30, 40, 50));
  }
}

void parkingLot(int x1, int y1, int rows, int columns) {
  const stall = 28;
  const depth = 58;
  const aisle = 62;
  rect(
    x1 - 12,
    y1 - 12,
    x1 + columns * stall + 12,
    y1 + rows * (depth + aisle) + 12,
    asphalt,
  );
  for (var r = 0; r < rows; r++) {
    final y = y1 + r * (depth + aisle);
    for (var c = 0; c <= columns; c++) {
      for (var t = 0; t < depth; t++) {
        blendPixel(x1 + c * stall, y + t, (214, 214, 206), 0.75);
        blendPixel(x1 + c * stall + 1, y + t, (214, 214, 206), 0.75);
      }
      if (c < columns && random.nextDouble() < 0.72) {
        car(x1 + c * stall + 5, y + 8, true);
      }
    }
  }
}

void truck(int x, int y) {
  // תא הנהג למעלה, והקרון צמוד לרמפה בצד הצפוני של המבנה.
  rect(x + 7, y + 7, x + 40, y + 132, (_, _) => (40, 40, 42));
  rect(x + 5, y, x + 29, y + 24, (_, _) => (150, 46, 40));
  rect(x + 8, y + 6, x + 26, y + 12, (_, _) => (30, 40, 50));
  rect(x, y + 28, x + 34, y + 128, (cx, cy) {
    final v = (cy % 12 < 2 ? -9.0 : 0.0) + (fbm(cx / 20, cy / 20) - 0.5) * 12;
    return (216 + v, 216 + v, 210 + v);
  });
}

// ---- תוצאה ----

void main() {
  drawGround();
  drawYard();
  drawRoads();
  drawFence();
  plantTrees();

  buildingShadows();
  treeShadows();
  applyShadows();

  parkingLot(1860, 1130, 3, 10);
  parkingLot(246, 400, 4, 6);
  for (var i = 0; i < 6; i++) {
    truck(1420 + i * 100, 198);
  }
  for (final b in buildings) {
    drawBuilding(b);
  }
  drawTrees();

  // גימור של צילום: מעט חום, גרעיניות, וטשטוש קל
  final image = img.Image(width: width, height: height);
  for (final pixel in image) {
    final i = (pixel.y * width + pixel.x) * 3;
    final grain = random.nextDouble() * 5 - 2.5;
    pixel
      ..r = (buffer[i] * 1.02 + grain).clamp(0, 255).toInt()
      ..g = (buffer[i + 1] + grain).clamp(0, 255).toInt()
      ..b = (buffer[i + 2] * 0.97 + grain).clamp(0, 255).toInt();
  }
  final soft = img.gaussianBlur(image, radius: 1);
  img.drawString(
    soft,
    'MOCK MAP',
    font: img.arial14,
    x: 12,
    y: height - 26,
    color: img.ColorRgb8(235, 235, 235),
  );

  final bytes = img.encodeJpg(soft, quality: 66);
  File('assets/mock/site-mock.jpg').writeAsBytesSync(bytes);
  stdout.writeln('assets/mock/site-mock.jpg: ${bytes.length} bytes');
}
