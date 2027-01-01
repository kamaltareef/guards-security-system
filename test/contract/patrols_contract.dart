import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/patrol/mock_checkpoints.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/reports/models.dart';

import 'reports_contract.dart';

// בדיקות החוזה של הסיורים. סיורים לא נמחקים, ולכן כל בדיקה יוצרת סיור חדש,
// בלילה מומצא משלה.

typedef Patrols = ({
  AuthRepository auth,
  PatrolRepository patrols,
  ReportsRepository reports,
  ChecklistRepository checklist,
});

Patrols mockPatrols() {
  final b = MockBackend(latency: Duration.zero);
  return (auth: b, patrols: b, reports: b, checklist: b);
}

final patrolPoints = [for (final c in mockCheckpoints) c.id];

DateTime _ms(DateTime t) =>
    DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch);

List<PatrolScan> scansOf(Iterable<String> ids) => [
  for (final (i, id) in ids.indexed)
    PatrolScan(
      checkpointId: id,
      name: mockCheckpoints.firstWhere((c) => c.id == id).name,
      time: _ms(DateTime.now()).add(Duration(milliseconds: i)),
    ),
];

PatrolStart startOf(String id, String night) => PatrolStart(
  id: id,
  guardUid: guardProfile.uid,
  guardName: guardProfile.name,
  shift: night,
  clientStart: _ms(DateTime.now()),
  route: false,
  expected: patrolPoints,
  itemId: 'patrol',
);

/// סיום הסיור, עם הדיווח (אותו מזהה) והסימון.
Future<void> finishOf(
  PatrolRepository patrols,
  String id,
  String night,
  List<PatrolScan> scans,
) {
  final now = DateTime.now();
  return patrols.finishPatrol(
    PatrolFinish(
      patrolId: id,
      reportId: id,
      scans: scans,
      points: const [],
      distanceM: 0,
      clientEnd: now,
    ),
    report: ReportWrite(
      id: id,
      type: ReportType.patrol,
      guardUid: guardProfile.uid,
      guardName: guardProfile.name,
      note: '',
      alarm: null,
      alarmMode: null,
      photos: const [],
      shift: night,
      clientTime: now,
      patrolId: id,
    ),
    check: CheckWrite(
      shift: night,
      item: defaultTemplate.items.firstWhere((i) => i.id == 'patrol'),
      guardUid: guardProfile.uid,
      guardName: guardProfile.name,
      clientTime: now,
      reportId: id,
    ),
  );
}

void patrolsContract(Patrols Function() open) {
  late AuthRepository auth;
  late PatrolRepository patrols;
  late ReportsRepository reports;
  late ChecklistRepository checklist;
  late String night;
  late String id;

  final denied = throwsA(
    isA<DataFailure>().having((e) => e.code, 'code', 'permission-denied'),
  );

  Future<Patrol> settled(String id) async => (await patrols
      .watchPatrol(id)
      .firstWhere((p) => p != null && !p.pending)
      .timeout(const Duration(seconds: 10)))!;

  setUp(() async {
    (:auth, :patrols, :reports, :checklist) = open();
    night = newNight();
    await signInAs(auth, guardId);
    id = patrols.newPatrolId();
  });

  test('a whole patrol: scan by scan, and all saved together', () async {
    expect(await patrols.watchPatrol(id).first, isNull);
    final start = startOf(id, night);
    await patrols.startPatrol(start);
    var p = await settled(id);
    expect((p.status, p.itemId), (PatrolStatus.active, 'patrol'));
    expect(p.scans, isEmpty);
    expect(p.expected, patrolPoints);
    expect(p.clientStart, start.clientStart);
    expect(p.startedAt, isNotNull);

    final scans = scansOf(patrolPoints.reversed);
    for (var i = 1; i <= scans.length; i++) {
      await patrols.recordScans(id, scans.sublist(0, i));
    }
    await finishOf(patrols, id, night, scans);
    p = await settled(id);
    expect((p.status, p.reportId, p.complete), (PatrolStatus.done, id, true));
    expect(p.scans.map((s) => (s.checkpointId, s.time, s.method)), [
      for (final s in scans) (s.checkpointId, s.time, ScanMethod.qr),
    ]);
    expect(p.endedAt, isNotNull);

    final r = (await logWhere(reports, night, (l) => l.length == 1)).single;
    expect((r.id, r.type, r.patrolId), (id, ReportType.patrol, id));
    final checks = await checklist
        .watchChecks(night)
        .firstWhere((l) => l.length == 1);
    expect((checks.single.itemId, checks.single.reportId), ('patrol', id));

    // הקב"ט רואה את הסריקות, ושומר אחר לא.
    await signInAs(auth, officerId);
    expect((await settled(id)).scans, hasLength(patrolPoints.length));
    await signInAs(auth, guard2Id);
    // כאן המטמון לא נמחק כמו ביציאה, ולכן קודם יכול להגיע ממנו ערך.
    await expectLater(
      patrols
          .watchPatrol(id)
          .firstWhere((_) => false)
          .timeout(const Duration(seconds: 10)),
      denied,
    );
  });

  test('a missing point: nothing is saved, and the patrol goes on', () async {
    await patrols.startPatrol(startOf(id, night));
    final scans = scansOf(patrolPoints);
    await expectLater(finishOf(patrols, id, night, scans.sublist(1)), denied);
    expect((await settled(id)).status, PatrolStatus.active);
    expect(await reports.reportExistsOnServer(id), isFalse);
    await finishOf(patrols, id, night, scans);
    expect((await settled(id)).status, PatrolStatus.done);
  });

  test('a scan is not removed and its time does not change', () async {
    await patrols.startPatrol(startOf(id, night));
    final scans = scansOf(patrolPoints.take(2));
    await patrols.recordScans(id, scans);
    await expectLater(patrols.recordScans(id, scans.sublist(0, 1)), denied);
    await expectLater(
      patrols.recordScans(id, [
        scans.first,
        PatrolScan(
          checkpointId: scans[1].checkpointId,
          name: scans[1].name,
          time: scans[1].time.add(const Duration(microseconds: 1)),
        ),
      ]),
      denied,
    );
    expect((await settled(id)).scans, hasLength(2));
  });

  test('saving again is refused, and the report is there once', () async {
    await patrols.startPatrol(startOf(id, night));
    final scans = scansOf(patrolPoints);
    await finishOf(patrols, id, night, scans);
    await expectLater(finishOf(patrols, id, night, scans), denied);
    expect(await reports.reportExistsOnServer(id), isTrue);
    expect(await logWhere(reports, night, (l) => l.isNotEmpty), hasLength(1));
    final checks = await checklist
        .watchChecks(night)
        .firstWhere((l) => l.every((c) => !c.pending));
    expect(checks, hasLength(1));
  });

  test('cancelled: no report, and it is final', () async {
    await patrols.startPatrol(startOf(id, night));
    await patrols.cancelPatrol(id, clientEnd: DateTime.now());
    expect((await settled(id)).status, PatrolStatus.cancelled);
    await expectLater(
      patrols.recordScans(id, scansOf(patrolPoints.take(1))),
      denied,
    );
    expect(await reports.reportExistsOnServer(id), isFalse);
  });
}
