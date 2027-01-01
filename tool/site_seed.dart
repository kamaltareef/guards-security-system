import 'dart:convert';

import 'package:guards_security_system/features/map/map_coords.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/map/models.dart';
import 'package:guards_security_system/features/patrol/mock_checkpoints.dart';

// נתוני ההתחלה של האתר, מתוך `mock_map_data.dart`, כדי שלא יהיו שני מקורות.
// `flutter test tool/export_seed.dart` כותב אותם ל-[seedPath], והסקריפט
// `firebase/seed/seed.mjs` טוען אותם. בדיקה שומרת שהקובץ מעודכן.

const seedPath = 'firebase/seed/site_data.json';

Map<String, num> _xy(XY p) => {'x': p.x, 'y': p.y};

Map<String, Object?> _sub(SubLayer s) => {
  'id': s.id,
  'name': s.name,
  'group': ?s.group,
  'color': ?s.color,
  'icon': ?s.icon,
  'fill': ?s.fill,
};

/// המסמכים כמו שהם ב-Firestore, והנקודות שהן נקודות ביקורת.
Map<String, Object?> siteSeed() {
  final MapData(:site, :areas, :layers, :points) = mockMapData;
  final f = site.focus;
  return {
    // הקובץ שנטען ל-`mapImages/site`.
    'image': site.image,
    'docs': {
      'maps/site': {
        'name': site.name,
        'image': 'mapImages/site',
        'width': site.width,
        'height': site.height,
        'focus': {'x1': f.x1, 'y1': f.y1, 'x2': f.x2, 'y2': f.y2},
      },
      for (final a in areas)
        'areas/${a.id}': {
          'name': a.name,
          'order': a.order,
          'poly': a.poly?.map(_xy).toList(),
        },
      for (final l in layers)
        'layers/${l.id}': {
          'name': l.name,
          'color': l.color,
          'icon': l.icon,
          'order': l.order,
          'subs': l.subs.map(_sub).toList(),
        },
      for (final p in points)
        'points/${p.id}': {
          'areaId': p.areaId,
          'layerId': p.layerId,
          'subId': ?p.subId,
          'x': p.x,
          'y': p.y,
          'name': p.name,
          'desc': p.desc,
          'details': [
            for (final d in p.details) {'k': d.k, 'v': d.v},
          ],
          'status': ?p.status,
        },
    },
    // הקודים האלה ציבוריים, ולכן הם לאמולטור בלבד (הסריקה המדומה משתמשת
    // בהם). לפרויקט האמיתי הסקריפט יוצר קודים אקראיים.
    'checkpoints': [
      for (final c in mockCheckpoints)
        {'id': c.id, 'name': c.name, 'demoCode': c.code},
    ],
    'markers': {for (final e in mockMarkerCodes.entries) e.key.value: e.value},
  };
}

String siteSeedJson() =>
    '${const JsonEncoder.withIndent(' ').convert(siteSeed())}\n';
