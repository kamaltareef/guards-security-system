import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/patrol/mock_checkpoints.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/reports/models.dart';

// מעקב בשטח (FR-43, FR-44) בשרת המדומה, מול הכללים החדשים של
// `firestore.rules`: `checkpoints`, `checkpointCodes`, `patrols`, ו-`patrolId`
// בדיווח.

const _guard = '000000026';
const _guard2 = '000000067';
const _officer = '000000018';
const _shift = '2026-12-08';

class _World {
  _World() {
    backend = MockBackend(
      latency: Duration.zero,
      network: network,
      clock: () => now,
    );
  }

  final network = MockNetwork();
  late final MockBackend backend;
  DateTime now = DateTime(2026, 12, 8, 23);

  Future<void> as(String id) async {
    await backend.signOut();
    await backend.signIn(idToEmail(id), idToPassword(id));
  }
}

final _ids = [for (final c in mockCheckpoints) c.id];

String _nameOf(String id) => mockCheckpoints.firstWhere((c) => c.id == id).name;

PatrolScan _scan(String id, DateTime t) =>
    PatrolScan(checkpointId: id, name: _nameOf(id), time: t);

PatrolStart _start(
  _World w,
  String id, {
  String uid = 'u-guard',
  String name = 'שומר לדוגמה',
  List<String>? expected,
  bool route = true,
  String? itemId,
}) => PatrolStart(
  id: id,
  guardUid: uid,
  guardName: name,
  shift: _shift,
  clientStart: w.now,
  route: route,
  expected: expected ?? _ids,
  itemId: itemId,
);

List<PatrolScan> _all(_World w, [List<String>? ids]) => [
  for (final id in ids ?? _ids) _scan(id, w.now),
];

ReportWrite _report(
  _World w,
  String id, {
  String? patrolId,
  ReportType type = ReportType.patrol,
  String uid = 'u-guard',
  String name = 'שומר לדוגמה',
}) => ReportWrite(
  id: id,
  type: type,
  guardUid: uid,
  guardName: name,
  note: type == ReportType.patrol ? '' : 'משהו',
  alarm: null,
  alarmMode: null,
  photos: const [],
  shift: _shift,
  clientTime: w.now,
  patrolId: patrolId,
);

PatrolFinish _finish(
  _World w,
  String patrolId,
  String reportId, {
  List<PatrolScan>? scans,
  List<RoutePoint> points = const [],
}) => PatrolFinish(
  patrolId: patrolId,
  reportId: reportId,
  scans: scans ?? _all(w),
  points: points,
  distanceM: 420,
  clientEnd: w.now,
);

Matcher get _denied => throwsA(
  isA<DataFailure>().having((e) => e.code, 'code', 'permission-denied'),
);

/// סיור פעיל של השומר, בשרת.
Future<String> _active(_World w, {bool route = true}) async {
  await w.as(_guard);
  final id = w.backend.newPatrolId();
  await w.backend.startPatrol(_start(w, id, route: route));
  return id;
}

void main() {
  group('start and end barcodes (FR-44.13)', () {
    test('everyone sees the hashes; only an officer the codes', () async {
      final w = _World();
      await w.as(_guard);
      final markers = await w.backend.watchMarkers().first;
      expect(markers.map((m) => m.kind), MarkerKind.values);
      for (final m in markers) {
        expect(m.matches(mockMarkerCodes[m.kind]!), isTrue);
        expect(isCheckpointCode(mockMarkerCodes[m.kind]!), isTrue);
      }
      await expectLater(w.backend.loadMarkerCode(MarkerKind.end), _denied);
      await w.as(_officer);
      expect(
        await w.backend.loadMarkerCode(MarkerKind.end),
        mockMarkerCodes[MarkerKind.end],
      );
    });

    test('an officer replaces a code; a guard cannot', () async {
      final w = _World();
      await w.as(_guard);
      await expectLater(
        w.backend.setMarker(
          const MarkerWrite(
            kind: MarkerKind.start,
            updatedBy: 'u-guard',
            code: 'NG1:GuardTriesThis000001',
          ),
        ),
        _denied,
      );
      await w.as(_officer);
      const code = 'NG1:NewStartCode00000001';
      await w.backend.setMarker(
        const MarkerWrite(
          kind: MarkerKind.start,
          updatedBy: 'u-officer',
          code: code,
        ),
      );
      expect(w.backend.markerCodesOnServer[MarkerKind.start], code);
      final start = (await w.backend.watchMarkers().first).first;
      expect(start.matches(code), isTrue);
      expect(start.matches(mockMarkerCodes[MarkerKind.start]!), isFalse);
      // קוד של מדבקה קיימת נשמר כפי שנסרק, בלי פורמט (FR-44.3).
      await w.backend.setMarker(
        const MarkerWrite(
          kind: MarkerKind.end,
          updatedBy: 'u-officer',
          code: 'short',
        ),
      );
      expect(w.backend.markerCodesOnServer[MarkerKind.end], 'short');
      // ריק, או ארוך מ-200 תווים, נדחה.
      for (final bad in ['', 'x' * (maxCodeLength + 1)]) {
        await expectLater(
          w.backend.setMarker(
            MarkerWrite(
              kind: MarkerKind.end,
              updatedBy: 'u-officer',
              code: bad,
            ),
          ),
          _denied,
        );
      }
      expect(w.backend.markerCodesOnServer[MarkerKind.end], 'short');
    });
  });

  group('checkpoints', () {
    test(
      'the mock site has six active checkpoints on real map points',
      () async {
        final w = _World();
        await w.as(_guard);
        final list = await w.backend.watchCheckpoints().first;
        expect(list.map((c) => c.name), mockCheckpointCodes.keys);
        for (final c in list) {
          expect(c.active, isTrue);
          expect(mockMapData.points.any((p) => p.id == c.pointId), isTrue);
          expect(c.matches(mockCheckpointCodes[c.name]!), isTrue);
          expect(isCheckpointCode(mockCheckpointCodes[c.name]!), isTrue);
        }
      },
    );

    test('only an officer reads a code', () async {
      final w = _World();
      await w.as(_guard);
      await expectLater(w.backend.loadCode(_ids.first), _denied);
      await w.as(_officer);
      expect(
        await w.backend.loadCode(_ids.first),
        mockCheckpointCodes['שער ראשי'],
      );
    });

    test(
      'an officer turns a point into a checkpoint, with a new code',
      () async {
        final w = _World();
        await w.as(_officer);
        final point = mockMapData.points.firstWhere(
          (p) => p.name == 'ארון כיבוי 3-א',
        );
        final code = newCheckpointCode();
        await w.backend.setCheckpoint(
          CheckpointWrite.withCode(
            pointId: point.id,
            name: point.name,
            active: true,
            updatedBy: 'u-officer',
            code: code,
          ),
        );
        final doc = w.backend.checkpointsOnServer[point.id]!;
        expect(doc['codeHash'], checkpointCodeHash(code));
        expect(doc['updatedAt'], w.now);
        expect(w.backend.codesOnServer[point.id], code);
        expect(await w.backend.loadCode(point.id), code);
      },
    );

    test('replacing the code: the old one stops matching', () async {
      final w = _World();
      await w.as(_officer);
      final id = _ids.first;
      final old = mockCheckpointCodes['שער ראשי']!;
      await w.backend.setCheckpoint(
        CheckpointWrite.withCode(
          pointId: id,
          name: 'שער ראשי',
          active: true,
          updatedBy: 'u-officer',
          code: newCheckpointCode(),
        ),
      );
      final c = (await w.backend.watchCheckpoints().first).firstWhere(
        (c) => c.id == id,
      );
      expect(c.matches(old), isFalse);
      expect(c.matches(w.backend.codesOnServer[id]!), isTrue);
    });

    test('turning a checkpoint off keeps its code', () async {
      final w = _World();
      await w.as(_officer);
      final id = _ids.first;
      final hash = w.backend.checkpointsOnServer[id]!['codeHash'] as String;
      await w.backend.setCheckpoint(
        CheckpointWrite(
          pointId: id,
          name: 'שער ראשי',
          active: false,
          updatedBy: 'u-officer',
          codeHash: hash,
        ),
      );
      expect(w.backend.checkpointsOnServer[id]!['active'], isFalse);
      expect(w.backend.codesOnServer[id], mockCheckpointCodes['שער ראשי']);
    });

    test(
      'rejected: a guard, a missing point, a bad code, a hash of nothing',
      () async {
        final w = _World();
        final point = mockMapData.points.firstWhere(
          (p) => p.name == 'מצלמה 2-א',
        );
        CheckpointWrite write({
          String pointId = '',
          String? code,
          String? hash,
          String by = 'u-officer',
        }) => CheckpointWrite(
          pointId: pointId.isEmpty ? point.id : pointId,
          name: point.name,
          active: true,
          updatedBy: by,
          code: code,
          codeHash: hash ?? (code == null ? null : checkpointCodeHash(code)),
        );

        await w.as(_guard);
        await expectLater(
          w.backend.setCheckpoint(
            write(code: newCheckpointCode(), by: 'u-guard'),
          ),
          _denied,
        );
        await w.as(_officer);
        await expectLater(
          w.backend.setCheckpoint(
            write(pointId: 'nope', code: newCheckpointCode()),
          ),
          _denied,
        );
        await expectLater(
          w.backend.setCheckpoint(write(code: 'x' * (maxCodeLength + 1))),
          _denied,
        );
        // נקודה חדשה בלי קוד: אין קוד בשרת שה-hash שלו יתאים.
        await expectLater(
          w.backend.setCheckpoint(write(hash: checkpointCodeHash('x'))),
          _denied,
        );
        // hash שלא של הקוד שנשלח.
        await expectLater(
          w.backend.setCheckpoint(
            write(code: newCheckpointCode(), hash: checkpointCodeHash('x')),
          ),
          _denied,
        );
        expect(w.backend.checkpointsOnServer.containsKey(point.id), isFalse);
        expect(w.backend.codesOnServer.containsKey(point.id), isFalse);
      },
    );

    test('a write is seen at once, pending, without reception', () async {
      final w = _World();
      await w.as(_officer);
      final id = _ids.first;
      final hash = w.backend.checkpointsOnServer[id]!['codeHash'] as String;
      w.network.online = false;
      final done = w.backend.setCheckpoint(
        CheckpointWrite(
          pointId: id,
          name: 'שער ראשי',
          active: false,
          updatedBy: 'u-officer',
          codeHash: hash,
        ),
      );
      var c = (await w.backend.watchCheckpoints().first).firstWhere(
        (c) => c.id == id,
      );
      expect(c.active, isFalse);
      expect(c.pending, isTrue);
      w.network.online = true;
      await done;
      c = (await w.backend.watchCheckpoints().first).firstWhere(
        (c) => c.id == id,
      );
      expect(c.pending, isFalse);
      expect(c.active, isFalse);
    });
  });

  group('patrols', () {
    test(
      'US-TRK-1: start, scan all, save: patrol, report and task in one batch',
      () async {
        final w = _World();
        final id = await _active(w);
        final p0 = w.backend.patrolsOnServer[id]!;
        expect(p0['status'], 'active');
        expect(p0['startedAt'], w.now);
        expect(p0['expected'], _ids);

        await w.backend.recordScans(id, _all(w, _ids.take(2).toList()));
        expect(w.backend.patrolsOnServer[id]!['scannedIds'], _ids.take(2));

        final reportId = w.backend.newReportId();
        await w.backend.finishPatrol(
          _finish(w, id, reportId, points: [RoutePoint(10, 20, w.now)]),
          report: _report(w, reportId, patrolId: id),
          check: CheckWrite(
            shift: _shift,
            item: defaultTemplate.items[1],
            guardUid: 'u-guard',
            guardName: 'שומר לדוגמה',
            clientTime: w.now,
            reportId: reportId,
          ),
        );
        final p = w.backend.patrolsOnServer[id]!;
        expect(p['status'], 'done');
        expect(p['reportId'], reportId);
        expect(p['endedAt'], w.now);
        expect(w.backend.reportsOnServer[reportId]!['patrolId'], id);
        expect(w.backend.checksOnServer.values.single['reportId'], reportId);

        final read = await w.backend.watchPatrol(id).first;
        expect(read!.complete, isTrue);
        expect(read.points.single.x, 10);
        expect(read.scans.map((s) => s.name), mockCheckpointCodes.keys);
      },
    );

    test('FR-44.16: a scan with method nfc is saved and read back', () async {
      final w = _World();
      final id = await _active(w);
      final scans = [
        PatrolScan(
          checkpointId: _ids[0],
          name: _nameOf(_ids[0]),
          time: w.now,
          method: ScanMethod.nfc,
        ),
        _scan(_ids[1], w.now),
      ];
      await w.backend.recordScans(id, scans);
      final doc = w.backend.patrolsOnServer[id]!['scans'] as List;
      expect([for (final s in doc) (s as Map)['method']], ['nfc', 'qr']);
      final read = await w.backend.watchPatrol(id).first;
      expect(read!.scans.map((s) => s.method), [ScanMethod.nfc, ScanMethod.qr]);

      // וגם אחרי השמירה בסוף (הסריקות הקודמות נשארות כמו שהן).
      final reportId = w.backend.newReportId();
      await w.backend.finishPatrol(
        _finish(
          w,
          id,
          reportId,
          scans: [
            ...scans,
            for (final c in _ids.skip(2))
              PatrolScan(
                checkpointId: c,
                name: _nameOf(c),
                time: w.now,
                method: ScanMethod.nfc,
              ),
          ],
        ),
        report: _report(w, reportId, patrolId: id),
      );
      final done = await w.backend.watchPatrol(id).first;
      expect(done!.complete, isTrue);
      expect(done.scans.map((s) => s.method), [
        ScanMethod.nfc,
        ScanMethod.qr,
        for (final _ in _ids.skip(2)) ScanMethod.nfc,
      ]);
    });

    test(
      'starting: rejected for someone else, with no checkpoints, or scans',
      () async {
        final w = _World();
        await w.as(_guard);
        final b = w.backend;
        await expectLater(
          b.startPatrol(_start(w, b.newPatrolId(), uid: 'u-guard2')),
          _denied,
        );
        await expectLater(
          b.startPatrol(_start(w, b.newPatrolId(), name: 'אחר')),
          _denied,
        );
        await expectLater(
          b.startPatrol(_start(w, b.newPatrolId(), expected: const [])),
          _denied,
        );
        await expectLater(
          b.startPatrol(_start(w, b.newPatrolId(), itemId: 'x' * 61)),
          _denied,
        );
        expect(b.patrolsOnServer, isEmpty);
      },
    );

    test(
      'scans: only expected checkpoints, once each, never removed',
      () async {
        final w = _World();
        final id = await _active(w);
        final b = w.backend;
        await expectLater(
          b.recordScans(id, [
            PatrolScan(checkpointId: 'other', name: 'x', time: w.now),
          ]),
          _denied,
        );
        await expectLater(
          b.recordScans(id, [_scan(_ids[0], w.now), _scan(_ids[0], w.now)]),
          _denied,
        );
        await b.recordScans(id, [_scan(_ids[0], w.now), _scan(_ids[1], w.now)]);
        await expectLater(b.recordScans(id, [_scan(_ids[1], w.now)]), _denied);
        // סריקה שנרשמה לא משתנה.
        await expectLater(
          b.recordScans(id, [
            _scan(_ids[0], w.now.add(const Duration(minutes: 1))),
            _scan(_ids[1], w.now),
          ]),
          _denied,
        );
        expect(b.patrolsOnServer[id]!['scannedIds'], _ids.take(2));
      },
    );

    test(
      'FR-43.18: no save while a checkpoint is missing; nothing is written',
      () async {
        final w = _World();
        final id = await _active(w);
        final reportId = w.backend.newReportId();
        await expectLater(
          w.backend.finishPatrol(
            _finish(w, id, reportId, scans: _all(w, _ids.skip(1).toList())),
            report: _report(w, reportId, patrolId: id),
          ),
          _denied,
        );
        expect(w.backend.patrolsOnServer[id]!['status'], 'active');
        expect(w.backend.reportsOnServer, isEmpty);
      },
    );

    test('without a route there are no route points', () async {
      final w = _World();
      final id = await _active(w, route: false);
      final reportId = w.backend.newReportId();
      await expectLater(
        w.backend.finishPatrol(
          _finish(w, id, reportId, points: [RoutePoint(1, 1, w.now)]),
          report: _report(w, reportId, patrolId: id),
        ),
        _denied,
      );
      await w.backend.finishPatrol(
        _finish(w, id, reportId),
        report: _report(w, reportId, patrolId: id),
      );
      expect(w.backend.patrolsOnServer[id]!['status'], 'done');
    });

    test('cancelling: no report, and the patrol is final', () async {
      final w = _World();
      final id = await _active(w);
      await w.backend.cancelPatrol(id, clientEnd: w.now);
      expect(w.backend.patrolsOnServer[id]!['status'], 'cancelled');
      expect(w.backend.reportsOnServer, isEmpty);
      await expectLater(w.backend.recordScans(id, _all(w)), _denied);
      final reportId = w.backend.newReportId();
      await expectLater(
        w.backend.finishPatrol(
          _finish(w, id, reportId),
          report: _report(w, reportId, patrolId: id),
        ),
        _denied,
      );
    });

    test('a saved patrol is final', () async {
      final w = _World();
      final id = await _active(w);
      final reportId = w.backend.newReportId();
      await w.backend.finishPatrol(
        _finish(w, id, reportId),
        report: _report(w, reportId, patrolId: id),
      );
      await expectLater(w.backend.cancelPatrol(id, clientEnd: w.now), _denied);
      await expectLater(w.backend.recordScans(id, _all(w)), _denied);
    });

    test(
      'a report with patrolId needs a saved patrol that points back at it',
      () async {
        final w = _World();
        final id = await _active(w);
        final b = w.backend;
        // הסיור עוד פעיל.
        await expectLater(
          b.commitReport(_report(w, b.newReportId(), patrolId: id)),
          _denied,
        );
        // סיור שלא קיים.
        await expectLater(
          b.commitReport(_report(w, b.newReportId(), patrolId: 'nope')),
          _denied,
        );
        final reportId = b.newReportId();
        await b.finishPatrol(
          _finish(w, id, reportId),
          report: _report(w, reportId, patrolId: id),
        );
        // דיווח נוסף על אותו סיור: הסיור מצביע על דיווח אחר.
        await expectLater(
          b.commitReport(_report(w, b.newReportId(), patrolId: id)),
          _denied,
        );
        // patrolId רק בדיווח סיור.
        final other = b.newReportId();
        await expectLater(
          b.finishPatrol(
            _finish(w, id, other),
            report: _report(w, other, patrolId: id, type: ReportType.problem),
          ),
          _denied,
        );
        expect(b.reportsOnServer.keys, [reportId]);
      },
    );

    test('the report in the batch must point at the patrol', () async {
      final w = _World();
      final id = await _active(w);
      final reportId = w.backend.newReportId();
      await expectLater(
        w.backend.finishPatrol(
          _finish(w, id, reportId),
          report: _report(w, reportId),
        ),
        _denied,
      );
      expect(w.backend.patrolsOnServer[id]!['status'], 'active');
    });

    test(
      'only the officer and the guard read a patrol; only the guard writes',
      () async {
        final w = _World();
        final id = await _active(w);
        expect((await w.backend.watchPatrol(id).first)!.guardUid, 'u-guard');

        await w.as(_guard2);
        await expectLater(w.backend.watchPatrol(id).first, _denied);
        await expectLater(w.backend.recordScans(id, _all(w)), _denied);
        await expectLater(
          w.backend.cancelPatrol(id, clientEnd: w.now),
          _denied,
        );

        await w.as(_officer);
        expect(
          (await w.backend.watchPatrol(id).first)!.status,
          PatrolStatus.active,
        );
        await expectLater(
          w.backend.cancelPatrol(id, clientEnd: w.now),
          _denied,
        );
      },
    );

    test(
      'US-TRK-4: without reception the whole patrol waits, and then arrives',
      () async {
        final w = _World();
        await w.as(_guard);
        final b = w.backend;
        w.network.online = false;
        final id = b.newPatrolId();
        final reportId = b.newReportId();
        final writes = [
          b.startPatrol(_start(w, id)),
          b.recordScans(id, _all(w, _ids.take(3).toList())),
          b.finishPatrol(
            _finish(w, id, reportId),
            report: _report(w, reportId, patrolId: id),
          ),
        ];
        final local = (await b.watchPatrol(id).first)!;
        expect(local.pending, isTrue);
        expect(local.status, PatrolStatus.done);
        final reports = await b.watchShiftReports(_shift, _shift).first;
        expect(reports.single.pending, isTrue);
        expect(reports.single.patrolId, id);
        expect(b.patrolsOnServer, isEmpty);

        w.network.online = true;
        await Future.wait(writes);
        expect(b.patrolsOnServer[id]!['status'], 'done');
        expect(b.reportsOnServer[reportId]!['patrolId'], id);
        expect((await b.watchPatrol(id).first)!.pending, isFalse);
      },
    );
  });

  group('codes', () {
    test('NG1: and 20 letters or digits, random', () {
      final a = newCheckpointCode();
      expect(isCheckpointCode(a), isTrue);
      expect(a, startsWith(checkpointCodePrefix));
      expect(a.length, 24);
      expect(newCheckpointCode(), isNot(a));
      expect(isCheckpointCode('NG1:abc'), isFalse);
      expect(isCheckpointCode('NG2:${'a' * 20}'), isFalse);
    });

    test('the server takes any non-empty code up to 200 characters', () {
      expect(isStoredCode('12345'), isTrue);
      expect(isStoredCode('ארון כיבוי 3'), isTrue);
      expect(isStoredCode('x' * 200), isTrue);
      expect(isStoredCode(''), isFalse);
      expect(isStoredCode('x' * 201), isFalse);
    });

    test('the hash is SHA-256 in lower-case hex', () {
      expect(
        checkpointCodeHash('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });
  });
}
