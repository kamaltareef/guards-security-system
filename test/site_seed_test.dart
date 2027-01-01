import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/map/models.dart';

import '../tool/site_seed.dart';

// נתוני ההתחלה של Firestore מול `mock_map_data.dart`.

void main() {
  test('the exported file is up to date', () {
    expect(
      File(seedPath).readAsStringSync().replaceAll('\r\n', '\n'),
      siteSeedJson(),
      reason: 'flutter test tool/export_seed.dart',
    );
  });

  test('the models read the documents back as the same site', () {
    final seed = jsonDecode(siteSeedJson()) as Map<String, Object?>;
    final docs = (seed['docs']! as Map<String, Object?>)
        .cast<String, Map<String, Object?>>();
    Map<String, Map<String, Object?>> of(String collection) => {
      for (final e in docs.entries)
        if (e.key.startsWith('$collection/')) e.key.split('/').last: e.value,
    };

    final site = SiteMap.fromDoc(docs['maps/site']!);
    expect(site.image, 'mapImages/site');
    expect(
      (site.name, site.width, site.height, site.focus),
      (
        mockMapData.site.name,
        mockMapData.site.width,
        mockMapData.site.height,
        mockMapData.site.focus,
      ),
    );

    final areas = of('areas');
    expect(areas.keys, mockMapData.areas.map((a) => a.id));
    for (final a in mockMapData.areas) {
      final b = Area.fromDoc(a.id, areas[a.id]!);
      expect((b.name, b.order), (a.name, a.order));
      expect(b.poly?.map((p) => (p.x, p.y)), a.poly?.map((p) => (p.x, p.y)));
    }

    final layers = of('layers');
    expect(layers.keys, mockMapData.layers.map((l) => l.id));
    for (final l in mockMapData.layers) {
      final b = Layer.fromDoc(l.id, layers[l.id]!);
      expect(
        (b.name, b.color, b.icon, b.order),
        (l.name, l.color, l.icon, l.order),
      );
      Object sub(SubLayer s) =>
          (s.id, s.name, s.group, s.color, s.icon, s.fill);
      expect(b.subs.map(sub), l.subs.map(sub));
    }

    final points = of('points');
    expect(points, hasLength(mockMapData.points.length));
    Object point(MapPoint p) => (
      (p.id, p.areaId, p.layerId, p.subId, p.x, p.y),
      (p.name, p.desc, p.status),
    );
    for (final p in mockMapData.points) {
      final b = MapPoint.fromDoc(p.id, points[p.id]!);
      expect(point(b), point(p));
      expect(b.details, p.details);
    }
  });

  test('every checkpoint is a point, and the seed fits one batch', () {
    final seed = siteSeed();
    final ids = mockMapData.points.map((p) => p.id).toSet();
    final checkpoints = seed['checkpoints']! as List<Map<String, Object?>>;
    expect(ids, containsAll(checkpoints.map((c) => c['id'])));
    // עד 500 כתיבות ב-batch: המסמכים, התמונה, ושני מסמכים לכל קוד.
    final writes =
        (seed['docs']! as Map).length + 1 + 2 * (checkpoints.length + 2);
    expect(writes, lessThanOrEqualTo(500));
  });
}
