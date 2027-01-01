import 'package:flutter/painting.dart';

import 'map_coords.dart';

int _int(Object? v) => (v! as num).round();

List<Map<String, Object?>> _maps(Object? v) => [
  for (final e in v as List? ?? const []) e as Map<String, Object?>,
];

// המודלים של המפה, בשמות השדות של המפרט (חלק 4): maps/site, areas, layers, points.

class SiteMap {
  const SiteMap({
    required this.name,
    required this.image,
    required this.width,
    required this.height,
    required this.focus,
  });

  final String name;

  /// נתיב המסמך של התמונה (`mapImages/site`), או קובץ באפליקציה בשרת המדומה.
  final String image;
  final int width;
  final int height;

  /// `{x1,y1,x2,y2}`: אזור האתר בתמונה, אליו מתמקדים ב"כל האתר".
  final ({int x1, int y1, int x2, int y2}) focus;

  factory SiteMap.fromDoc(Map<String, Object?> d) {
    final f = d['focus']! as Map<String, Object?>;
    return SiteMap(
      name: d['name']! as String,
      image: d['image']! as String,
      width: _int(d['width']),
      height: _int(d['height']),
      focus: (
        x1: _int(f['x1']),
        y1: _int(f['y1']),
        x2: _int(f['x2']),
        y2: _int(f['y2']),
      ),
    );
  }
}

class Area {
  const Area({
    required this.id,
    required this.name,
    required this.order,
    this.poly,
  });

  final String id;
  final String name;
  final int order;

  /// `null` בשטח החיצוני.
  final List<XY>? poly;

  factory Area.fromDoc(String id, Map<String, Object?> d) => Area(
    id: id,
    name: d['name']! as String,
    order: _int(d['order']),
    poly: d['poly'] == null
        ? null
        : [
            for (final p in _maps(d['poly']))
              XY(p['x']! as num, p['y']! as num),
          ],
  );
}

class SubLayer {
  const SubLayer({
    required this.id,
    required this.name,
    this.group,
    this.color,
    this.icon,
    this.fill,
  });

  final String id;
  final String name;
  final String? group;
  final String? color;
  final String? icon;
  final String? fill;

  factory SubLayer.fromDoc(Map<String, Object?> d) => SubLayer(
    id: d['id']! as String,
    name: d['name']! as String,
    group: d['group'] as String?,
    color: d['color'] as String?,
    icon: d['icon'] as String?,
    fill: d['fill'] as String?,
  );
}

class Layer {
  const Layer({
    required this.id,
    required this.name,
    required this.color,
    required this.icon,
    required this.order,
    this.subs = const [],
  });

  final String id;
  final String name;
  final String color;
  final String icon;
  final int order;
  final List<SubLayer> subs;

  factory Layer.fromDoc(String id, Map<String, Object?> d) => Layer(
    id: id,
    name: d['name']! as String,
    color: d['color']! as String,
    icon: d['icon']! as String,
    order: _int(d['order']),
    subs: [for (final s in _maps(d['subs'])) SubLayer.fromDoc(s)],
  );

  SubLayer? sub(String? id) {
    for (final s in subs) {
      if (s.id == id) return s;
    }
    return null;
  }
}

class MapPoint {
  const MapPoint({
    required this.id,
    required this.areaId,
    required this.layerId,
    this.subId,
    required this.x,
    required this.y,
    required this.name,
    this.desc = '',
    this.details = const [],
    this.status,
  });

  final String id;
  final String areaId;
  final String layerId;
  final String? subId;
  final int x;
  final int y;
  final String name;
  final String desc;

  /// `{k,v}[]`.
  final List<({String k, String v})> details;

  /// `demo` / `partial`, רק מהסקריפטים.
  final String? status;

  XY get xy => XY(x, y);

  factory MapPoint.fromDoc(String id, Map<String, Object?> d) => MapPoint(
    id: id,
    areaId: d['areaId']! as String,
    layerId: d['layerId']! as String,
    subId: d['subId'] as String?,
    x: _int(d['x']),
    y: _int(d['y']),
    name: d['name']! as String,
    desc: d['desc'] as String? ?? '',
    details: [
      for (final e in _maps(d['details']))
        (k: e['k']! as String, v: e['v']! as String),
    ],
    status: d['status'] as String?,
  );
}

class MapData {
  const MapData({
    required this.site,
    required this.areas,
    required this.layers,
    required this.points,
  });

  final SiteMap site;

  /// ממוינים לפי `order`.
  final List<Area> areas;
  final List<Layer> layers;
  final List<MapPoint> points;

  Area? area(String? id) {
    for (final a in areas) {
      if (a.id == id) return a;
    }
    return null;
  }

  Layer layer(String id) => layers.firstWhere((l) => l.id == id);
}

Color hexColor(String hex) =>
    Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

/// `markerOf`: הסימון לפי תת-השכבה, ואם אין, לפי השכבה.
({Color color, String icon, Color? fill, String? subName}) markerOf(
  Layer layer,
  String? subId,
) {
  final sub = layer.sub(subId);
  return (
    color: hexColor(sub?.color ?? layer.color),
    icon: sub?.icon ?? layer.icon,
    fill: sub?.fill == null ? null : hexColor(sub!.fill!),
    subName: sub?.name,
  );
}

/// סדר נקודות: לפי סדר השכבות, ואז לפי שם.
List<MapPoint> sortPoints(MapData data, Iterable<MapPoint> points) {
  final order = {for (final l in data.layers) l.id: l.order};
  return points.toList()..sort((a, b) {
    final byLayer = (order[a.layerId] ?? 0).compareTo(order[b.layerId] ?? 0);
    return byLayer != 0 ? byLayer : compareNames(a.name, b.name);
  });
}

final _chunks = RegExp(r'\d+|\D+');

/// `localeCompare(b, 'he', { numeric: true })`: מספרים לפי הערך, כך ש"שער 2"
/// לפני "שער 10". במפה ובלשונית "שכבות" אותו מיון (פער 12; במקור במפה בלי
/// `numeric`).
int compareNames(String a, String b) {
  final x = _chunks.allMatches(a).map((m) => m[0]!).toList();
  final y = _chunks.allMatches(b).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final nx = int.tryParse(x[i]);
    final ny = int.tryParse(y[i]);
    final c = nx != null && ny != null
        ? nx.compareTo(ny)
        : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}

/// מה שהאפליקציה כותבת ל-`points/{id}` (`savePoint`): `set` מלא, בלי `status`.
/// `updatedAt` הוא שעת השרת, ולכן הוא לא כאן.
class PointWrite {
  const PointWrite({
    required this.areaId,
    required this.layerId,
    this.subId,
    required this.x,
    required this.y,
    required this.name,
    required this.desc,
    required this.details,
    required this.updatedBy,
  });

  final String areaId;
  final String layerId;
  final String? subId;
  final int x;
  final int y;
  final String name;
  final String desc;
  final List<({String k, String v})> details;
  final String updatedBy;

  /// השדות כמו ב-Firestore. `subId` רק אם יש.
  Map<String, Object?> toDoc() => {
    'areaId': areaId,
    'layerId': layerId,
    'subId': ?subId,
    'x': x,
    'y': y,
    'name': name,
    'desc': desc,
    'details': [
      for (final d in details) {'k': d.k, 'v': d.v},
    ],
    'updatedBy': updatedBy,
  };
}
