import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/map/models.dart';

// הנקודות בשרת המדומה, מול `validPoint` ב-`firestore.rules` ומול ההתנהגות של
// Firestore בלי קליטה. קב"ט לדוגמה: `u-officer`.

final _now = DateTime(2026, 11, 4, 22);

Future<(MockBackend, MockNetwork)> _signedIn([
  String idNumber = '000000018',
]) async {
  final network = MockNetwork();
  final b = MockBackend(
    latency: Duration.zero,
    network: network,
    clock: () => _now,
  );
  await b.signIn(idToEmail(idNumber), idToPassword(idNumber));
  return (b, network);
}

PointWrite _write({
  String areaId = 'b1',
  String layerId = 'gate',
  String? subId,
  int x = 1500,
  int y = 1500,
  String name = 'שער חדש',
  String desc = '',
  List<({String k, String v})> details = const [],
  String updatedBy = 'u-officer',
}) => PointWrite(
  areaId: areaId,
  layerId: layerId,
  subId: subId,
  x: x,
  y: y,
  name: name,
  desc: desc,
  details: details,
  updatedBy: updatedBy,
);

Future<MapData> _map(MockBackend b) => b.watchMap().first;

Future<void> _rejected(Future<void> f) =>
    expectLater(f, throwsA(isA<DataFailure>()));

void main() {
  test('point ids are 20 letters and digits', () async {
    final (b, _) = await _signedIn();
    expect(b.newPointId(), matches(RegExp(r'^[A-Za-z0-9]{20}$')));
  });

  test('an officer saves a new point, with the server time', () async {
    final (b, _) = await _signedIn();
    final id = b.newPointId();
    await b.setPoint(
      id,
      _write(details: const [(k: 'סוג', v: 'חשמלי')], desc: 'ליד המשרד'),
    );
    final p = b.pointsOnServer[id]!;
    expect(
      (p.name, p.areaId, p.x, p.y, p.desc),
      ('שער חדש', 'b1', 1500, 1500, 'ליד המשרד'),
    );
    expect(p.details, [(k: 'סוג', v: 'חשמלי')]);
    expect(b.pointStamps[id], (by: 'u-officer', at: _now));
    expect((await _map(b)).points.where((p) => p.id == id), hasLength(1));
  });

  test('saving a demo point drops its status', () async {
    final (b, _) = await _signedIn();
    final demo = (await _map(b)).points.first;
    expect(demo.status, 'demo');
    await b.setPoint(demo.id, _write(areaId: demo.areaId, name: demo.name));
    expect(b.pointsOnServer[demo.id]!.status, isNull);
  });

  test(
    'a guard cannot save or delete, and the local write is undone',
    () async {
      final (b, _) = await _signedIn('000000026');
      final id = b.newPointId();
      final save = b.setPoint(id, _write(updatedBy: 'u-guard'));
      expect((await _map(b)).points.any((p) => p.id == id), isTrue);
      await _rejected(save);
      expect((await _map(b)).points.any((p) => p.id == id), isFalse);

      final demo = (await _map(b)).points.first;
      await _rejected(b.deletePoint(demo.id));
      expect((await _map(b)).points.any((p) => p.id == demo.id), isTrue);
    },
  );

  group('validPoint', () {
    final cases = <String, PointWrite>{
      'an unknown area': _write(areaId: 'nowhere'),
      'an unknown layer': _write(layerId: 'nothing'),
      'x below 0': _write(x: -1),
      'y above 10000': _write(y: 10001),
      'a blank name': _write(name: '   '),
      'a name over 100': _write(name: 'א' * 101),
      'a description over 1000': _write(desc: 'א' * 1001),
      'more than 30 details': _write(
        details: [for (var i = 0; i < 31; i++) (k: 'k$i', v: 'v')],
      ),
      'someone else as updatedBy': _write(updatedBy: 'u-guard'),
    };
    for (final c in cases.entries) {
      test('rejects ${c.key}', () async {
        final (b, _) = await _signedIn();
        final id = b.newPointId();
        await _rejected(b.setPoint(id, c.value));
        expect(b.pointsOnServer.containsKey(id), isFalse);
      });
    }

    test('accepts the limits', () async {
      final (b, _) = await _signedIn();
      await b.setPoint(
        b.newPointId(),
        _write(
          x: 10000,
          y: 0,
          name: 'א' * 100,
          desc: 'ב' * 1000,
          details: [for (var i = 0; i < 30; i++) (k: 'k$i', v: 'v')],
        ),
      );
    });

    test(
      'like the rules, a sub-layer of another layer passes (bug 8)',
      () async {
        final (b, _) = await _signedIn();
        await b.setPoint(b.newPointId(), _write(subId: 'cabinet'));
      },
    );
  });

  test('an officer deletes a point', () async {
    final (b, _) = await _signedIn();
    final demo = (await _map(b)).points.first;
    await b.deletePoint(demo.id);
    expect(b.pointsOnServer.containsKey(demo.id), isFalse);
    expect((await _map(b)).points.any((p) => p.id == demo.id), isFalse);
  });

  test('without signal the write shows at once and arrives later', () async {
    final (b, network) = await _signedIn();
    network.online = false;
    final id = b.newPointId();
    var done = false;
    b.setPoint(id, _write()).then((_) => done = true);
    final demo = (await _map(b)).points.first;
    b.deletePoint(demo.id).ignore();
    await pumpEventQueue();
    final local = await _map(b);
    expect(local.points.any((p) => p.id == id), isTrue);
    expect(local.points.any((p) => p.id == demo.id), isFalse);
    expect(b.pointsOnServer.containsKey(id), isFalse);
    expect(done, isFalse);

    network.online = true;
    await pumpEventQueue();
    expect(done, isTrue);
    expect(b.pointsOnServer.containsKey(id), isTrue);
    expect(b.pointsOnServer.containsKey(demo.id), isFalse);
  });

  test(
    'two saves of one point: the second stays visible until it arrives',
    () async {
      final (b, network) = await _signedIn();
      network.online = false;
      final id = b.newPointId();
      b.setPoint(id, _write(name: 'ראשון')).ignore();
      b.setPoint(id, _write(name: 'שני')).ignore();
      final names = (await _map(b)).points.where((p) => p.id == id);
      expect(names.single.name, 'שני');
      network.online = true;
      await pumpEventQueue();
      expect(b.pointsOnServer[id]!.name, 'שני');
    },
  );

  test('listeners hear every change', () async {
    final (b, _) = await _signedIn();
    final counts = <int>[];
    final sub = b.watchMap().listen((m) => counts.add(m.points.length));
    final n = (await _map(b)).points.length;
    await b.setPoint(b.newPointId(), _write());
    await pumpEventQueue();
    await sub.cancel();
    expect(counts.first, n);
    expect(counts.last, n + 1);
  });
}
