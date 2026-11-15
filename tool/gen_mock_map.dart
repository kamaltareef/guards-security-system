// מייצר את תמונת המפה המדומה: dart run tool/gen_mock_map.dart
// קודם: flutter test tool/render_map_labels.dart (מייצר את התוויות בעברית).
// התמונה מצוירת כולה כאן. הפריסה, הדרכים והשערים דומים לאתר בקירוב, בלי
// פיקסלים מהצילום האמיתי ובלי קואורדינטות אמיתיות (ראו CLAUDE.md).
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

// האתר מצויר בקואורדינטות של 2400×1800, וסביבו שוליים של שטח פתוח, כדי שבטלפון
// צר ובזום הכי רחוק לא ייראה רקע ריק מסביב לתמונה. כל הציור הוא בקואורדינטות
// של האתר, והשוליים הם ערכים שליליים או מעבר ל-2400×1800.
const innerWidth = 2400;
const innerHeight = 1800;
const marginX = 400;
const marginY = 600;
const width = innerWidth + 2 * marginX;
const height = innerHeight + 2 * marginY;
const left = -marginX;
const top = -marginY;
const right = innerWidth + marginX;
const bottom = innerHeight + marginY;

int idx(int x, int y) => (y + marginY) * width + x + marginX;
bool outside(int x, int y) => x < left || y < top || x >= right || y >= bottom;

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
  if (outside(x, y)) return;
  final i = idx(x, y) * 3;
  buffer[i] = c.$1;
  buffer[i + 1] = c.$2;
  buffer[i + 2] = c.$3;
}

void blendPixel(int x, int y, Rgb c, double a) {
  if (outside(x, y)) return;
  final i = idx(x, y) * 3;
  buffer[i] = buffer[i] * (1 - a) + c.$1 * a;
  buffer[i + 1] = buffer[i + 1] * (1 - a) + c.$2 * a;
  buffer[i + 2] = buffer[i + 2] * (1 - a) + c.$3 * a;
}

void rect(int x1, int y1, int x2, int y2, Rgb Function(int x, int y) color) {
  for (var y = max(y1, top); y < min(y2, bottom); y++) {
    for (var x = max(x1, left); x < min(x2, right); x++) {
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
  for (var y = max(y1, top); y < min(y2, bottom); y++) {
    for (var x = max(x1, left); x < min(x2, right); x++) {
      if (hit(x, y)) shadow[idx(x, y)] = 1;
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

// ---- פריסה: מידות בפיקסלים של התמונה ----

const building1 = <List<int>>[
  [835, 846],
  [986, 830],
  [1009, 744],
  [1327, 744],
  [1331, 823],
  [1474, 823],
  [1474, 1049],
  [835, 1068],
];
const building2 = <List<int>>[
  [835, 1068],
  [1474, 1049],
  [1474, 1340],
  [1164, 1354],
  [835, 1354],
];
const building3 = <List<int>>[
  [866, 429],
  [1045, 441],
  [986, 830],
  [835, 839],
];
const building4 = <List<int>>[
  [516, 715],
  [835, 715],
  [835, 1459],
  [516, 1459],
];
const oshra = <List<int>>[
  [1479, 887],
  [1916, 887],
  [1916, 1090],
  [1479, 1078],
];
const eastWing = <List<int>>[
  [1522, 1104],
  [1868, 1104],
  [1856, 1323],
  [1756, 1421],
  [1522, 1421],
];
const chillers = <List<int>>[
  [1336, 1388],
  [1479, 1388],
  [1479, 1486],
  [1336, 1486],
];
const areas = [
  building1,
  building2,
  building3,
  building4,
  oshra,
  eastWing,
  chillers,
];

final occupied = Uint8List(width * height);

void markOccupied(int x1, int y1, int x2, int y2) {
  for (var y = max(y1, top); y < min(y2, bottom); y++) {
    for (var x = max(x1, left); x < min(x2, right); x++) {
      occupied[idx(x, y)] = 1;
    }
  }
}

(int, int, int, int) boundsOf(Corners c) {
  final xs = c.map((p) => p[0]);
  final ys = c.map((p) => p[1]);
  return (xs.reduce(min), ys.reduce(min), xs.reduce(max), ys.reduce(max));
}

void fillPoly(Corners c, Rgb Function(int x, int y) color) {
  final (x1, y1, x2, y2) = boundsOf(c);
  for (var y = y1; y <= y2; y++) {
    for (var x = x1; x <= x2; x++) {
      if (inside(x, y, c)) put(x, y, color(x, y));
    }
  }
  markOccupied(x1 - 14, y1 - 14, x2 + 14, y2 + 14);
}

// ---- קרקע, דרכים וחצרות ----

void drawGround() {
  rect(left, top, right, bottom, (x, y) {
    final patch = fbm(x / 240, y / 240);
    final detail = fbm(x / 9, y / 9, 3) - 0.5;
    final green = ((patch - 0.46) * 3.4).clamp(0.0, 1.0);
    return (
      128 - green * 56 + detail * 36,
      108 - green * 18 + detail * 32,
      80 - green * 30 + detail * 26,
    );
  });
}

/// מחליק קו בעזרת חיתוך פינות.
List<Point<double>> smooth(List<List<int>> points) {
  var line = [for (final p in points) Point(p[0].toDouble(), p[1].toDouble())];
  for (var pass = 0; pass < 4; pass++) {
    final next = <Point<double>>[line.first];
    for (var i = 0; i < line.length - 1; i++) {
      final a = line[i];
      final b = line[i + 1];
      next.add(Point(a.x * 0.75 + b.x * 0.25, a.y * 0.75 + b.y * 0.25));
      next.add(Point(a.x * 0.25 + b.x * 0.75, a.y * 0.25 + b.y * 0.75));
    }
    next.add(line.last);
    line = next;
  }
  return line;
}

Rgb asphalt(int x, int y) {
  final wear = fbm(x / 70, y / 70) - 0.5;
  final fine = fbm(x / 3, y / 3, 2) - 0.5;
  final v = 92 + wear * 22 + fine * 13;
  return (v, v + 1, v + 3);
}

Rgb concrete(int x, int y) {
  final slab = fbm(x / 120, y / 120);
  final fine = fbm(x / 5, y / 5, 2) - 0.5;
  final stain = ((fbm(x / 46, y / 46) - 0.6) * 5).clamp(0.0, 1.0);
  final v = 112 + (slab - 0.5) * 34 + fine * 15 - stain * 24;
  return (v + 2, v, v - 4);
}

Rgb dirt(int x, int y) {
  final rut = (fbm(x / 30, y / 30) - 0.5) * 26;
  final fine = (fbm(x / 4, y / 4, 2) - 0.5) * 16;
  final v = rut + fine;
  return (170 + v, 150 + v, 116 + v);
}

void road(
  List<List<int>> points,
  int radius, {
  Rgb Function(int x, int y) surface = asphalt,
  bool dashed = true,
}) {
  final line = smooth(points);
  final mask = <int>{};
  var travelled = 0.0;
  const paint = (198.0, 198.0, 188.0);
  final dashes = <(int, int)>[];
  for (var i = 0; i < line.length - 1; i++) {
    final a = line[i];
    final b = line[i + 1];
    final length = a.distanceTo(b);
    for (var d = 0.0; d < length; d += 4) {
      final t = d / length;
      final cx = (a.x + (b.x - a.x) * t).round();
      final cy = (a.y + (b.y - a.y) * t).round();
      for (var y = cy - radius; y <= cy + radius; y++) {
        for (var x = cx - radius; x <= cx + radius; x++) {
          final dx = x - cx;
          final dy = y - cy;
          if (dx * dx + dy * dy <= radius * radius && !outside(x, y)) {
            mask.add(idx(x, y));
          }
        }
      }
      if (dashed && (travelled + d) % 60 < 30) dashes.add((cx, cy));
    }
    travelled += length;
  }
  for (final i in mask) {
    final x = i % width - marginX;
    final y = i ~/ width - marginY;
    put(x, y, surface(x, y));
    occupied[i] = 1;
  }
  for (final (x, y) in dashes) {
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        blendPixel(x + dx, y + dy, paint, 0.5);
      }
    }
  }
}

void drawLayout() {
  // חצרות
  fillPoly(const [
    [455, 430],
    [1460, 380],
    [1470, 780],
    [455, 790],
  ], concrete);
  fillPoly(const [
    [465, 700],
    [530, 700],
    [530, 1500],
    [465, 1500],
  ], concrete);
  fillPoly(const [
    [1480, 610],
    [1925, 610],
    [1925, 880],
    [1480, 880],
  ], concrete);
  // מגרש עפר ממזרח לכביש הגישה
  fillPoly(const [
    [2020, 610],
    [2150, 572],
    [2400, 588],
    [2400, 905],
    [2290, 958],
    [2120, 930],
    [2025, 860],
  ], dirt);
  // כביש ראשי צפוני (רחב), והסתעפות צפונה
  road(const [
    [left, 492],
    [0, 395],
    [289, 294],
    [457, 252],
    [625, 219],
    [734, 206],
    [961, 209],
    [1297, 212],
    [1633, 216],
    [1957, 223],
    [2400, 232],
    [right, 240],
  ], 32);
  road(const [
    [725, top],
    [737, 0],
    [734, 206],
  ], 19);
  // כביש הגישה: מהכביש הראשי דרומה, דרך השער הראשי ושער אושרה
  road(const [
    [1957, 223],
    [1952, 345],
    [1956, 430],
    [1944, 552],
    [1944, 770],
    [1944, 1050],
    [1949, 1110],
  ], 19);
  // הכביש ההיקפי הדרומי: מסביב למסדרון, מתחת לצ'ילרים, ויורד דרום-מערבה
  // אל הצומת שמדרום לשער 3
  road(const [
    [1949, 1110],
    [1952, 1144],
    [1949, 1246],
    [1935, 1331],
    [1910, 1399],
    [1868, 1450],
    [1801, 1487],
    [1717, 1510],
    [1549, 1515],
    [1381, 1515],
    [1213, 1518],
    [1129, 1532],
    [1045, 1549],
    [961, 1572],
    [843, 1600],
    [709, 1608],
    [541, 1600],
    [465, 1586],
    [432, 1572],
  ], 19);
  // הכביש המערבי: מהצומת צפונה דרך שער 3, מתעגל בפינה הצפון-מערבית
  // וממשיך מזרחה עד שער 2
  road(const [
    [432, 1572],
    [432, 1532],
    [428, 1280],
    [428, 1042],
    [432, 770],
    [440, 600],
    [449, 515],
    [465, 447],
    [507, 396],
    [591, 362],
    [709, 338],
    [877, 328],
    [1045, 328],
    [1179, 342],
    [1297, 359],
    [1460, 370],
  ], 18);
  // יציאה דרום-מערבית מהצומת
  road(const [
    [432, 1572],
    [390, 1620],
    [339, 1696],
    [306, 1737],
    [260, 1800],
    [-140, bottom],
  ], 17);
  // מהחצר דרך שער 1 אל כביש הגישה
  road(const [
    [1381, 600],
    [1485, 566],
    [1566, 535],
    [1717, 524],
    [1851, 535],
    [1944, 552],
  ], 17);
  // דרך עפר משער 2 אל כביש הגישה, מדרום לשער הראשי
  road(
    const [
      [1460, 370],
      [1499, 422],
      [1633, 447],
      [1801, 452],
      [1902, 452],
      [1944, 458],
    ],
    13,
    surface: dirt,
    dashed: false,
  );
  // מכביש הגישה מזרחה
  road(const [
    [1944, 552],
    [2220, 540],
    [2400, 545],
    [right, 570],
  ], 16);
}

/// שער על כביש: שני עמודים ומחסום אדום-לבן ביניהם. [across] = המחסום אופקי.
void gate(int cx, int cy, {required bool across, int half = 26}) {
  for (var t = -half; t <= half; t++) {
    final stripe = ((t + half) ~/ 9).isEven
        ? (196.0, 38.0, 32.0)
        : (236.0, 234.0, 228.0);
    for (var w = -3; w <= 3; w++) {
      final x = across ? cx + t : cx + w;
      final y = across ? cy + w : cy + t;
      put(x, y, stripe);
    }
  }
  for (final end in [-half - 5, half + 5]) {
    final px = across ? cx + end : cx;
    final py = across ? cy : cy + end;
    rect(px - 6, py - 6, px + 7, py + 7, (_, _) => (48, 50, 54));
  }
}

const gates = [
  (1956, 430, true), // ראשי
  (1944, 1050, true), // אושרה
  (1485, 566, false), // 1
  (1460, 370, false), // 2
  (432, 1532, true), // 3, על הכביש המערבי, מצפון לצומת
];

// ---- גגות ----

void metalRoof(Corners c, Rgb base, {bool ribsAcross = false}) {
  final (x1, y1, x2, y2) = boundsOf(c);
  final midX = (x1 + x2) / 2;
  final midY = (y1 + y2) / 2;
  fillPoly(c, (x, y) {
    final rib = sin((ribsAcross ? x : y) * 2 * pi / 11);
    final ribShade = rib > 0.72 ? 10.0 : (rib < -0.72 ? -11.0 : 0.0);
    final slope = ribsAcross
        ? (y < midY ? 9.0 : -7.0)
        : (x < midX ? 9.0 : -7.0);
    final grime = (fbm(x / 80, y / 22) - 0.5) * 26;
    final fine = (fbm(x / 4, y / 4, 2) - 0.5) * 7;
    final v = ribShade + slope + grime + fine;
    return (base.$1 + v, base.$2 + v, base.$3 + v);
  });
}

/// גג עם פאנלים סולאריים: שורות אופקיות בחלק המערבי, ושדה אנכי במזרחי.
void solarRoof(Corners c) {
  const split = 1250;
  fillPoly(c, (x, y) {
    final noise = (fbm(x / 5, y / 5, 2) - 0.5) * 8;
    if (x < split) {
      final inRow = y % 46 < 26 && x % 230 > 14;
      if (inRow) {
        final cell = x % 18 < 2 || y % 46 < 2 ? 14.0 : 0.0;
        return (56 + cell + noise, 66 + cell + noise, 78 + cell + noise);
      }
      return (214 + noise, 208 + noise, 186 + noise);
    }
    final bay = x % 62 < 40;
    if (bay) {
      final cell = y % 20 < 2 ? 16.0 : 0.0;
      return (62 + cell + noise, 78 + cell + noise, 104 + cell + noise);
    }
    return (222 + noise, 220 + noise, 210 + noise);
  });
}

void plantRoom(int x1, int y1, int x2, int y2) {
  rect(x1, y1, x2, y2, (x, y) {
    final v = x % 26 < 3 || y % 22 < 3
        ? -44.0
        : (fbm(x / 6, y / 6, 2) - 0.5) * 24;
    return (188 + v, 186 + v, 176 + v);
  });
}

void outbuildings() {
  metalRoof(
    const [
      [1486, 668],
      [1558, 668],
      [1558, 858],
      [1486, 858],
    ],
    (226, 226, 220),
  );
  metalRoof(
    const [
      [1641, 715],
      [1784, 715],
      [1784, 799],
      [1641, 799],
    ],
    (232, 232, 226),
    ribsAcross: true,
  );
  metalRoof(
    const [
      [473, 870],
      [509, 870],
      [509, 1288],
      [473, 1288],
    ],
    (220, 220, 214),
  );
  // סככה סולארית
  fillPoly(
    const [
      [1248, 441],
      [1415, 455],
      [1415, 560],
      [1248, 548],
    ],
    (x, y) {
      final v = x % 22 < 2 ? 18.0 : (fbm(x / 6, y / 6, 2) - 0.5) * 12;
      return (42 + v, 56 + v, 88 + v);
    },
  );
  // משטחים וערימות עץ
  const colors = <Rgb>[
    (196, 170, 62),
    (150, 64, 62),
    (168, 132, 88),
    (206, 196, 92),
  ];
  for (var i = 0; i < 12; i++) {
    final x = 530 + (i % 6) * 42;
    final y = 520 + (i ~/ 6) * 58;
    final c = colors[random.nextInt(colors.length)];
    rect(x, y, x + 34, y + 48, (px, py) {
      final v = py % 8 < 2 ? -30.0 : 0.0;
      return (c.$1 + v, c.$2 + v, c.$3 + v);
    });
  }
  for (var i = 0; i < 7; i++) {
    final x = 1120 + i * 17;
    rect(x, 453, x + 13, 548, (px, py) {
      final v = py % 7 < 2 ? -34.0 : (fbm(px / 5, py / 5, 2) - 0.5) * 18;
      return (150 + v, 112 + v, 74 + v);
    });
  }
}

void outline(Corners c) {
  const red = (176.0, 26.0, 24.0);
  for (var i = 0; i < c.length; i++) {
    final a = c[i];
    final b = c[(i + 1) % c.length];
    final steps = max((b[0] - a[0]).abs(), (b[1] - a[1]).abs());
    for (var s = 0; s <= steps; s++) {
      final x = a[0] + (b[0] - a[0]) * s ~/ max(steps, 1);
      final y = a[1] + (b[1] - a[1]) * s ~/ max(steps, 1);
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          blendPixel(x + dx, y + dy, red, 0.85);
        }
      }
    }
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

bool freeAt(int x, int y) {
  if (outside(x, y)) return false;
  return occupied[idx(x, y)] == 0;
}

void plantTrees() {
  // מטעים צפופים מצפון לכביש הראשי
  for (final (x1, x2) in const [(866, 1460), (1500, 2340)]) {
    for (var y = 12 - 30 * 12; y < 160; y += 30) {
      for (var x = x1; x < x2; x += 18) {
        final px = x + random.nextInt(5) - 2;
        if (freeAt(px, y)) trees.add(Tree(px, y, 12));
      }
    }
  }
  // מטע זיתים דליל בדרום, על קרקע חרושה
  rect(1120, 1570, 1680, 2080, (x, y) {
    final furrow = (x + y) % 18 < 7 ? 16.0 : -6.0;
    final v = (fbm(x / 12, y / 12, 2) - 0.5) * 22 + furrow;
    return (148 + v, 124 + v, 90 + v);
  });
  for (var y = 1590; y < 2070; y += 46) {
    for (var x = 1140; x < 1670; x += 46) {
      trees.add(Tree(x + random.nextInt(9) - 4, y + random.nextInt(9) - 4, 13));
    }
  }
  // שדרת דקלים בין הכביש הראשי לכביש הפנימי, וחורשה ממזרח לשער 2
  for (var x = 780; x < 1900; x += 30) {
    final y = 268 + random.nextInt(8);
    if (freeAt(x, y)) trees.add(Tree(x, y, 15 + random.nextInt(4)));
  }
  for (var y = 305; y < 410; y += 32) {
    for (var x = 1530; x < 1890; x += 32) {
      final px = x + random.nextInt(9) - 4;
      if (freeAt(px, y)) trees.add(Tree(px, y, 15 + random.nextInt(4)));
    }
  }
  // שורות עצים משני צדי הכביש המערבי
  for (var y = 830; y < 1500; y += 30) {
    for (final x in const [396, 462]) {
      final px = x + random.nextInt(5) - 2;
      if (freeAt(px, y)) trees.add(Tree(px, y, 11 + random.nextInt(3)));
    }
  }
  // משוכה מצפון לכביש ההיקפי הדרומי
  for (var x = 560; x < 1320; x += 26) {
    final y =
        (x < 1100 ? 1560 - (1100 - x) * 0.03 : 1482).round() -
        20 +
        random.nextInt(8);
    if (freeAt(x, y)) trees.add(Tree(x, y, 13 + random.nextInt(4)));
  }
  // צמחייה מפוזרת, רק איפה שאין כביש או מבנה
  for (
    var i = 0;
    i < 1400 * width * height ~/ (innerWidth * innerHeight);
    i++
  ) {
    final x = left + random.nextInt(width);
    final y = top + random.nextInt(height);
    if (!freeAt(x, y)) continue;
    if (y < 170 && y > -370 && x > 860) continue; // המטעים
    if (x > 1110 && x < 1690 && y > 1560 && y < 2080) continue;
    if (fbm(x / 170 + 5, y / 170) < 0.5) continue;
    trees.add(Tree(x, y, 13 + random.nextInt(11)));
  }
}

void treeShadows() {
  for (final t in trees) {
    final s = t.r * 2;
    castShadow(t.x - s, t.y - s, t.x + s + 14, t.y + s + 14, (x, y) {
      return t.hit(x, y, 9);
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
        final light = (-(x - t.x) - (y - t.y)) / (t.r * 2.0);
        final leaf = fbm(x / 3.5, y / 3.5, 3) - 0.5;
        put(x, y, (
          46 + tone * 0.6 + light * 22 + leaf * 38,
          62 + tone * 0.8 + light * 28 + leaf * 46,
          38 + light * 12 + leaf * 24,
        ));
      }
    }
  }
}

void buildingShadows() {
  for (final c in areas) {
    final (x1, y1, x2, y2) = boundsOf(c);
    castShadow(x1, y1, x2 + 22, y2 + 22, (x, y) {
      return inside(x - 16, y - 16, c);
    });
  }
}

// ---- תוצאה ----

/// `mapImages/{id}.data` חייב להיות פחות מ-1MB (חלק 4 במפרט).
const quality = 64;

void main() {
  drawGround();
  drawLayout();
  // הגגות מסומנים כתפוסים לפני השתילה
  for (final c in areas) {
    final (x1, y1, x2, y2) = boundsOf(c);
    markOccupied(x1 - 14, y1 - 14, x2 + 14, y2 + 14);
  }
  plantTrees();
  buildingShadows();
  treeShadows();
  applyShadows();

  metalRoof(building4, (214, 208, 188));
  metalRoof(building3, (216, 212, 192), ribsAcross: true);
  solarRoof(building1);
  solarRoof(building2);
  plantRoom(848, 900, 980, 1010);
  metalRoof(oshra, (206, 198, 170), ribsAcross: true);
  metalRoof(eastWing, (216, 208, 184));
  plantRoom(1350, 1400, 1465, 1474);
  outbuildings();
  metalRoof(
    const [
      [2300, 760],
      [2385, 760],
      [2385, 830],
      [2300, 830],
    ],
    (210, 206, 194),
  );
  drawTrees();
  for (final (x, y, across) in gates) {
    gate(x, y, across: across);
  }
  areas.forEach(outline);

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

  final labels = img.decodePng(File('tool/map_labels.png').readAsBytesSync())!;
  img.compositeImage(soft, labels, dstX: marginX, dstY: marginY);
  img.drawString(
    soft,
    'MOCK MAP',
    font: img.arial14,
    x: 12,
    y: height - 26,
    color: img.ColorRgb8(235, 235, 235),
  );

  final bytes = img.encodeJpg(soft, quality: quality);
  File('assets/mock/site-mock.jpg').writeAsBytesSync(bytes);
  stdout.writeln('assets/mock/site-mock.jpg: ${bytes.length} bytes');
}
