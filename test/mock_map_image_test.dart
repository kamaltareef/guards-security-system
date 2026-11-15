import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:image/image.dart' as img;

import '../tool/gen_mock_map.dart' as gen;

// התמונה המדומה (`tool/gen_mock_map.dart`) מול הנתונים שמעליה
// (`mock_map_data.dart`): שערים, מבנים, מידות וגודל הקובץ.

void main() {
  final site = mockMapData.site;

  test('the image has the size the data says, and fits in a document', () {
    final file = File('assets/mock/site-mock.jpg');
    // `mapImages/{id}.data` חייב להיות פחות מ-1MB.
    expect(file.lengthSync(), lessThan(1000000));
    final info = img.JpegDecoder().startDecode(file.readAsBytesSync())!;
    expect((info.width, info.height), (site.width, site.height));
    expect((site.width, site.height), (gen.width, gen.height));
    expect((gen.width, gen.height), (3200, 3000));
  });

  test('every gate in the image has its point, in the same place', () {
    final gates = [
      for (final p in mockMapData.points)
        if (p.layerId == 'gate' && p.areaId == 'out') p,
    ];
    expect(gates.map((p) => p.name), [
      'שער ראשי',
      'שער אושרה',
      'שער 1',
      'שער 2',
      'שער 3',
    ]);
    expect(
      [for (final p in gates) (p.x, p.y)],
      [for (final (x, y, _) in gen.gates) (x + gen.marginX, y + gen.marginY)],
    );
  });

  test('gate 3 is on the west road, north of the south-west junction', () {
    final (x, y, across) = gen.gates.last;
    // הכביש המערבי רץ צפון-דרום ב-x≈430, והצומת ב-(432, 1572).
    expect(x, closeTo(430, 5));
    expect(y, lessThan(1572));
    expect(y, greaterThan(1459)); // מדרום למבנה 4
    expect(across, isTrue);
  });

  test('the area outlines are the buildings drawn in the image', () {
    final drawn = {
      'b1': gen.building1,
      'b2': gen.building2,
      'b3': gen.building3,
      'b4': gen.building4,
      'oshra': gen.oshra,
      'east': gen.eastWing,
      'chill': gen.chillers,
    };
    final withPoly = [
      for (final a in mockMapData.areas)
        if (a.poly != null) a,
    ];
    expect(withPoly.map((a) => a.id).toSet(), drawn.keys.toSet());
    for (final a in withPoly) {
      expect(
        [for (final p in a.poly!) (p.x, p.y)],
        [
          for (final c in drawn[a.id]!)
            (c[0] + gen.marginX, c[1] + gen.marginY),
        ],
        reason: a.id,
      );
    }
  });

  test('every point is inside the image, on a known area and layer', () {
    final areas = {for (final a in mockMapData.areas) a.id: a};
    final layers = {for (final l in mockMapData.layers) l.id: l};
    expect(
      mockMapData.points.map((p) => p.id).toSet().length,
      mockMapData.points.length,
    );
    for (final p in mockMapData.points) {
      expect(p.x, inInclusiveRange(0, site.width), reason: p.name);
      expect(p.y, inInclusiveRange(0, site.height), reason: p.name);
      expect(areas, contains(p.areaId), reason: p.name);
      final layer = layers[p.layerId];
      expect(layer, isNotNull, reason: p.name);
      if (p.subId != null) {
        expect(layer!.sub(p.subId), isNotNull, reason: p.name);
      }
      // נתונים מדומים בלבד.
      expect(p.status, 'demo', reason: p.name);
      expect(p.name.trim(), isNotEmpty);
    }
  });

  test('the focus rectangle is inside the image and holds the site', () {
    final f = site.focus;
    expect(f.x1, greaterThanOrEqualTo(0));
    expect(f.y1, greaterThanOrEqualTo(0));
    expect(f.x2, lessThanOrEqualTo(site.width));
    expect(f.y2, lessThanOrEqualTo(site.height));
    for (final a in mockMapData.areas) {
      for (final p in a.poly ?? const []) {
        expect(p.x, inInclusiveRange(f.x1, f.x2), reason: a.id);
        expect(p.y, inInclusiveRange(f.y1, f.y2), reason: a.id);
      }
    }
  });
}
