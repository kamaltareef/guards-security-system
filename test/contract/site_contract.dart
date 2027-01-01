import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/map/models.dart';
import 'package:guards_security_system/features/patrol/mock_checkpoints.dart';
import 'package:guards_security_system/features/patrol/models.dart';

// בדיקות החוזה של המפה, הנקודות והברקודים. כל תרחיש מחזיר את מה ששינה, כדי
// שאפשר יהיה להריץ שוב על אותו אמולטור.

typedef Site = ({
  AuthRepository auth,
  MapRepository map,
  CheckpointRepository checkpoints,
});

Site mockSite() {
  final b = MockBackend(latency: Duration.zero);
  return (auth: b, map: b, checkpoints: b);
}

final _denied = throwsA(
  isA<DataFailure>().having((e) => e.code, 'code', 'permission-denied'),
);

void siteContract(Site Function() open) {
  late AuthRepository auth;
  late MapRepository map;
  late CheckpointRepository checkpoints;

  Future<void> signIn(String id) async {
    await auth.signIn(idToEmail(id), idToPassword(id));
    await auth.uidChanges().firstWhere((u) => u != null);
  }

  Future<void> officer() => signIn('000000018');
  Future<void> guard() => signIn('000000026');

  Future<MapPoint?> pointWhere(String id, bool Function(MapPoint?) ok) async {
    MapPoint? of(MapData d) => d.points.where((p) => p.id == id).firstOrNull;
    return of(
      await map
          .watchMap()
          .firstWhere((d) => ok(of(d)))
          .timeout(const Duration(seconds: 5)),
    );
  }

  PointWrite write({String name = 'שער בדיקה', String by = 'u-officer'}) =>
      PointWrite(
        areaId: 'out',
        layerId: 'gate',
        x: 1500,
        y: 900,
        name: name,
        desc: 'ליד המשרד',
        details: const [(k: 'סוג', v: 'חשמלי')],
        updatedBy: by,
      );

  setUp(() async {
    (:auth, :map, :checkpoints) = open();
    await auth.signOut();
  });

  test('a guard gets the whole site, in order, and its image', () async {
    await guard();
    final d = await map.watchMap().first;
    expect(d.site.name, mockMapData.site.name);
    expect((d.site.width, d.site.height), (3200, 3000));
    expect(d.areas.map((a) => a.id), mockMapData.areas.map((a) => a.id));
    expect(d.layers.map((l) => l.id), mockMapData.layers.map((l) => l.id));
    expect(
      d.points.map((p) => p.id),
      containsAll(mockMapData.points.map((p) => p.id)),
    );
    expect(await map.loadMapImage(d.site.image), isA<ImageProvider>());
  });

  test('an officer adds, edits and deletes a point', () async {
    await officer();
    final id = map.newPointId();
    expect(id, matches(RegExp(r'^[A-Za-z0-9]{20}$')));
    await map.setPoint(id, write());
    final added = (await pointWhere(id, (p) => p != null))!;
    expect((added.areaId, added.layerId, added.subId), ('out', 'gate', null));
    expect((added.x, added.y, added.desc), (1500, 900, 'ליד המשרד'));
    expect(added.details, [(k: 'סוג', v: 'חשמלי')]);
    expect(added.status, isNull);

    await map.setPoint(id, write(name: 'שם אחר'));
    await pointWhere(id, (p) => p?.name == 'שם אחר');
    await map.deletePoint(id);
    await pointWhere(id, (p) => p == null);
  });

  test('a guard changes no point, and the screen goes back', () async {
    await guard();
    final id = map.newPointId();
    await expectLater(map.setPoint(id, write(by: 'u-guard')), _denied);
    await pointWhere(id, (p) => p == null);
    final gate = mockCheckpoints.first;
    await expectLater(map.deletePoint(gate.id), _denied);
    await pointWhere(gate.id, (p) => p?.name == gate.name);
  });

  test('a guard recognizes every code, and reads none', () async {
    await guard();
    final list = await checkpoints.watchCheckpoints().first;
    expect(list, hasLength(mockCheckpoints.length));
    for (final c in mockCheckpoints) {
      final found = list.singleWhere((p) => p.matches(c.code));
      expect((found.id, found.name, found.active), (c.id, c.name, true));
    }
    final markers = await checkpoints.watchMarkers().first;
    expect(markers.map((m) => m.kind), MarkerKind.values);
    for (final m in markers) {
      expect(m.matches(mockMarkerCodes[m.kind]!), isTrue);
      await expectLater(checkpoints.loadMarkerCode(m.kind), _denied);
    }
    await expectLater(checkpoints.loadCode(mockCheckpoints.first.id), _denied);
  });

  test('an officer replaces the code of a point, and a guard cannot', () async {
    final c = mockCheckpoints.first;
    CheckpointWrite to(String code, String by) => CheckpointWrite.withCode(
      pointId: c.id,
      name: c.name,
      active: true,
      updatedBy: by,
      code: code,
    );
    Future<void> matches(String code) => checkpoints
        .watchCheckpoints()
        .firstWhere((l) => l.any((p) => p.id == c.id && p.matches(code)))
        .timeout(const Duration(seconds: 5));

    await officer();
    expect(await checkpoints.loadCode(c.id), c.code);
    // מדבקה קיימת באתר, לא בפורמט שלנו.
    await checkpoints.setCheckpoint(to('https://old.example/7', 'u-officer'));
    await matches('https://old.example/7');
    expect(await checkpoints.loadCode(c.id), 'https://old.example/7');
    await checkpoints.setCheckpoint(to(c.code, 'u-officer'));
    await matches(c.code);

    await auth.signOut();
    await guard();
    await expectLater(
      checkpoints.setCheckpoint(to('NG1:AAAAAAAAAAAAAAAAAAAA', 'u-guard')),
      _denied,
    );
    await matches(c.code);
  });

  test('a point that is not a checkpoint has no code', () async {
    await officer();
    final other = mockMapData.points.firstWhere(
      (p) => mockCheckpoints.every((c) => c.id != p.id),
    );
    expect(await checkpoints.loadCode(other.id), isNull);
  });

  test('an officer replaces the end code', () async {
    await officer();
    final old = mockMarkerCodes[MarkerKind.end]!;
    for (final code in ['NG1:BBBBBBBBBBBBBBBBBBBB', old]) {
      await checkpoints.setMarker(
        MarkerWrite(kind: MarkerKind.end, updatedBy: 'u-officer', code: code),
      );
      expect(await checkpoints.loadMarkerCode(MarkerKind.end), code);
      await checkpoints
          .watchMarkers()
          .firstWhere((l) => l.last.matches(code))
          .timeout(const Duration(seconds: 5));
    }
  });
}
