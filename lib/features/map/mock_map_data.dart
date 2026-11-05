import 'map_coords.dart';
import 'models.dart';

// נתוני מפה מדומים, עד שיהיה Firestore. השכבות כמו בטבלה בחלק 4 של המפרט.
// הפוליגונים והשערים תואמים לתמונה ב-tool/gen_mock_map.dart. שאר הנקודות מומצאות.

// הקואורדינטות למטה הן של האתר (2400×1800), כמו ב-tool/gen_mock_map.dart.
// התמונה גדולה יותר, עם שוליים של שטח פתוח מכל צד (`marginX`, `marginY` שם).
const _dx = 400;
const _dy = 600;

const _site = SiteMap(
  name: 'בית האריזה',
  image: 'assets/mock/site-mock.jpg',
  width: 2400 + 2 * _dx,
  height: 1800 + 2 * _dy,
  focus: (x1: 420 + _dx, y1: 320 + _dy, x2: 2010 + _dx, y2: 1650 + _dy),
);

List<XY> _poly(List<List<int>> c) => [
  for (final p in c) XY(p[0] + _dx, p[1] + _dy),
];

final _areas = [
  const Area(id: 'out', name: 'שטח חיצוני', order: 0),
  Area(
    id: 'b1',
    name: 'מבנה 1',
    order: 1,
    poly: _poly(const [
      [835, 846],
      [986, 830],
      [1009, 744],
      [1327, 744],
      [1331, 823],
      [1474, 823],
      [1474, 1049],
      [835, 1068],
    ]),
  ),
  Area(
    id: 'b2',
    name: 'מבנה 2',
    order: 2,
    poly: _poly(const [
      [835, 1068],
      [1474, 1049],
      [1474, 1340],
      [1164, 1354],
      [835, 1354],
    ]),
  ),
  Area(
    id: 'b3',
    name: 'מבנה 3',
    order: 3,
    poly: _poly(const [
      [866, 429],
      [1045, 441],
      [986, 830],
      [835, 839],
    ]),
  ),
  Area(
    id: 'b4',
    name: 'מבנה 4',
    order: 4,
    poly: _poly(const [
      [516, 715],
      [835, 715],
      [835, 1459],
      [516, 1459],
    ]),
  ),
  Area(
    id: 'oshra',
    name: 'אושרה',
    order: 5,
    poly: _poly(const [
      [1479, 887],
      [1916, 887],
      [1916, 1090],
      [1479, 1078],
    ]),
  ),
  Area(
    id: 'east',
    name: 'מסדרון מזרחי',
    order: 6,
    poly: _poly(const [
      [1522, 1104],
      [1868, 1104],
      [1856, 1323],
      [1756, 1421],
      [1522, 1421],
    ]),
  ),
  Area(
    id: 'chill',
    name: 'צילרים',
    order: 7,
    poly: _poly(const [
      [1336, 1388],
      [1479, 1388],
      [1479, 1486],
      [1336, 1486],
    ]),
  ),
];

const _layers = [
  Layer(
    id: 'equip',
    name: 'ציוד כיבוי אש',
    color: '#D93A3F',
    icon: 'ext',
    order: 0,
    subs: [
      SubLayer(
        id: 'cabinet',
        name: 'ארון ציוד כיבוי אש',
        group: 'ארונות אדומים',
        color: '#D93A3F',
        fill: '#D93A3F',
      ),
      SubLayer(
        id: 'hose',
        name: 'גלגלון כיבוי אש',
        group: 'ארונות אדומים',
        color: '#D93A3F',
        fill: '#111111',
      ),
      SubLayer(
        id: 'cart',
        name: 'עגלות צהובות',
        color: '#E0A800',
        icon: 'cart',
      ),
      SubLayer(id: 'cannon', name: 'תותחים', color: '#C2410C', icon: 'cannon'),
    ],
  ),
  Layer(
    id: 'alarm',
    name: 'אזעקה',
    color: '#7A5AE0',
    icon: 'bell',
    order: 1,
    subs: [
      SubLayer(id: 'magnet', name: 'מגנט (דלת)', icon: 'magnet'),
      SubLayer(id: 'volume', name: 'גלאי נפח', icon: 'bell'),
      SubLayer(id: 'laser', name: 'קרן לייזר', icon: 'laser'),
    ],
  ),
  Layer(
    id: 'cam',
    name: 'מצלמות ושופרים',
    color: '#55687A',
    icon: 'cam',
    order: 2,
  ),
  Layer(
    id: 'smoke',
    name: 'גלאי עשן',
    color: '#B07800',
    icon: 'flame',
    order: 3,
  ),
  Layer(
    id: 'gate',
    name: 'שערים ודלתות',
    color: '#2B74D0',
    icon: 'gate',
    order: 4,
  ),
];

const _todo = 'יעודכן';

/// `FIELDS` של PointForm: הפרטים לפי סוג, עם ערך זמני.
List<({String k, String v})> _details(String key) {
  final names = switch (key) {
    'cabinet' || 'hose' || 'cart' || 'cannon' => ['בדיקה אחרונה', 'בדיקה הבאה'],
    'magnet' || 'volume' || 'laser' => ['אזור כיסוי', 'שיוך ללוח אזעקה'],
    'cam' => ['סוג', 'כיסוי', 'מקליט ב'],
    'smoke' => ['מחובר לרכזת', 'בדיקה אחרונה'],
    'gate' => ['סוג', 'הפעלה', 'פתיחה בחירום ובהפסקת חשמל', 'מצלמה / אינטרקום'],
    _ => const <String>[],
  };
  return [for (final k in names) (k: k, v: _todo)];
}

const _descs = {
  'cabinet': 'ארון אדום עם ציוד כיבוי אש.',
  'hose': 'גלגלון כיבוי אש בארון אדום.',
  'cart': 'עגלת כיבוי צהובה.',
  'cannon': 'תותח מים.',
  'magnet': 'מגנט על דלת, מחובר למערכת האזעקה.',
  'volume': 'גלאי נפח, מחובר למערכת האזעקה.',
  'laser': 'קרן לייזר, מחוברת למערכת האזעקה.',
  'cam': 'מצלמה.',
  'smoke': 'גלאי עשן.',
  'gate': 'שער.',
};

var _next = 0;

MapPoint _p(String area, String layer, String? sub, int x, int y, String name) {
  final key = sub ?? layer;
  return MapPoint(
    id: 'demo-${_next++}',
    areaId: area,
    layerId: layer,
    subId: sub,
    x: x + _dx,
    y: y + _dy,
    name: name,
    desc: _descs[key] ?? '',
    details: _details(key),
    status: 'demo',
  );
}

final mockMapData = MapData(
  site: _site,
  areas: _areas,
  layers: _layers,
  points: [
    // מבנה 1
    _p('b1', 'equip', 'cabinet', 900, 1010, 'ארון כיבוי 1-א'),
    _p('b1', 'equip', 'hose', 1420, 1000, 'גלגלון 1-א'),
    _p('b1', 'equip', 'cart', 1000, 900, 'עגלה צהובה 1-א'),
    _p('b1', 'alarm', 'volume', 880, 950, 'גלאי נפח 1-א'),
    _p('b1', 'alarm', 'volume', 1380, 890, 'גלאי נפח 1-ב'),
    _p('b1', 'alarm', 'magnet', 1450, 880, 'מגנט דלת מזרחית מבנה 1'),
    _p('b1', 'alarm', 'laser', 1100, 1030, 'קרן לייזר 1-א'),
    _p('b1', 'smoke', null, 1060, 790, 'גלאי עשן 1-א'),
    _p('b1', 'smoke', null, 1250, 1010, 'גלאי עשן 1-ב'),
    // מבנה 2
    _p('b2', 'equip', 'cabinet', 880, 1300, 'ארון כיבוי 2-א'),
    _p('b2', 'equip', 'hose', 1440, 1100, 'גלגלון 2-א'),
    _p('b2', 'alarm', 'volume', 960, 1150, 'גלאי נפח 2-א'),
    _p('b2', 'alarm', 'laser', 1100, 1120, 'קרן לייזר 2-א'),
    _p('b2', 'cam', null, 1400, 1300, 'מצלמה 2-א'),
    _p('b2', 'smoke', null, 1200, 1290, 'גלאי עשן 2-א'),
    // מבנה 3
    _p('b3', 'equip', 'cabinet', 930, 700, 'ארון כיבוי 3-א'),
    _p('b3', 'cam', null, 900, 780, 'מצלמה 3-א'),
    _p('b3', 'smoke', null, 960, 520, 'גלאי עשן 3-א'),
    // מבנה 4
    _p('b4', 'equip', 'cabinet', 560, 760, 'ארון כיבוי 4-א'),
    _p('b4', 'equip', 'hose', 790, 1420, 'גלגלון 4-א'),
    _p('b4', 'equip', 'cart', 600, 1300, 'עגלה צהובה 4-א'),
    _p('b4', 'alarm', 'volume', 700, 800, 'גלאי נפח 4-א'),
    _p('b4', 'alarm', 'volume', 700, 1350, 'גלאי נפח 4-ב'),
    _p('b4', 'alarm', 'magnet', 815, 1100, 'מגנט דלת מבנה 4'),
    _p('b4', 'cam', null, 560, 1420, 'מצלמה 4-א'),
    _p('b4', 'smoke', null, 650, 1050, 'גלאי עשן 4-א'),
    // אושרה, מסדרון מזרחי, צילרים
    _p('oshra', 'equip', 'cabinet', 1520, 920, 'ארון כיבוי אושרה'),
    _p('oshra', 'alarm', 'volume', 1850, 1040, 'גלאי נפח אושרה'),
    _p('oshra', 'smoke', null, 1700, 930, 'גלאי עשן אושרה'),
    _p('east', 'equip', 'cabinet', 1560, 1140, 'ארון כיבוי מסדרון'),
    _p('east', 'cam', null, 1820, 1150, 'מצלמה מסדרון'),
    _p('chill', 'alarm', 'volume', 1400, 1440, 'גלאי נפח צילרים'),
    // שטח חיצוני
    _p('out', 'equip', 'cabinet', 640, 1545, 'ארון כיבוי חיצוני'),
    _p('out', 'equip', 'hose', 1440, 700, 'גלגלון חיצוני'),
    _p('out', 'equip', 'cart', 1900, 1180, 'עגלה צהובה חיצונית'),
    _p('out', 'equip', 'cannon', 1000, 620, 'תותח מים צפוני'),
    _p('out', 'cam', null, 520, 560, 'מצלמה חצר צפונית'),
    _p('out', 'cam', null, 1500, 600, 'מצלמה חצר מזרחית'),
    _p('out', 'cam', null, 1650, 1460, 'מצלמה דרומית'),
    // השערים במקומם בתמונה המדומה (`gates` ב-tool/gen_mock_map.dart).
    _p('out', 'gate', null, 1978, 431, 'שער ראשי'),
    _p('out', 'gate', null, 1966, 1048, 'שער אושרה'),
    _p('out', 'gate', null, 1493, 571, 'שער 1'),
    _p('out', 'gate', null, 1467, 376, 'שער 2'),
    _p('out', 'gate', null, 422, 1539, 'שער 3'),
  ],
);
