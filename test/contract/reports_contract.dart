import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/reports/correction_data.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:guards_security_system/features/reports/outbox.dart';
import 'package:guards_security_system/features/reports/outbox_store.dart';
import 'package:guards_security_system/features/reports/report_data.dart';

// בדיקות החוזה של הדיווחים, התמונות, התיקונים והצ'ק ליסט. דיווחים לא נמחקים,
// ולכן כל בדיקה כותבת ללילה מומצא משלה.

typedef Log = ({
  AuthRepository auth,
  ReportsRepository reports,
  ChecklistRepository checklist,
});

Log mockLog() {
  final b = MockBackend(latency: Duration.zero);
  return (auth: b, reports: b, checklist: b);
}

const guardProfile = Profile(
  uid: 'u-guard',
  name: 'שומר לדוגמה',
  role: Role.guard,
  active: true,
);
const officerProfile = Profile(
  uid: 'u-officer',
  name: 'קב"ט לדוגמה',
  role: Role.officer,
  active: true,
);

final _random = Random();

/// לילה מומצא, רחוק מהלילות האמיתיים.
String newNight() {
  String two(int n) => '$n'.padLeft(2, '0');
  return '${1000 + _random.nextInt(900)}-'
      '${two(1 + _random.nextInt(12))}-${two(1 + _random.nextInt(28))}';
}

DraftPhoto testPhoto(int n) => DraftPhoto(
  bytes: Uint8List.fromList(List.filled(2000, n)),
  w: 1280,
  h: 960,
);

Future<void> signInAs(AuthRepository auth, String id) async {
  await auth.signOut();
  await auth.signIn(idToEmail(id), idToPassword(id));
  await auth.uidChanges().firstWhere((u) => u != null);
}

const officerId = '000000018';
const guardId = '000000026';
const guard2Id = '000000067';

/// מחכה עד שהיומן של [night] מתאים ל-[ok].
Future<List<Report>> logWhere(
  ReportsRepository reports,
  String night,
  bool Function(List<Report>) ok,
) => reports
    .watchShiftReports(night, night)
    .firstWhere(ok)
    .timeout(const Duration(seconds: 10));

ReportWrite problem(
  ReportsRepository reports,
  String night, {
  String note = 'נורה שרופה',
  Profile by = guardProfile,
}) => ReportWrite(
  id: reports.newReportId(),
  type: ReportType.problem,
  guardUid: by.uid,
  guardName: by.name,
  note: note,
  alarm: null,
  alarmMode: null,
  photos: const [],
  shift: night,
  clientTime: DateTime.now(),
);

void reportsContract(Log Function() open) {
  late AuthRepository auth;
  late ReportsRepository reports;
  late ChecklistRepository checklist;
  late Outbox outbox;
  late String night;

  final denied = throwsA(
    isA<DataFailure>().having((e) => e.code, 'code', 'permission-denied'),
  );

  setUp(() async {
    (:auth, :reports, :checklist) = open();
    outbox = Outbox(
      store: MemoryOutboxStore(),
      reports: reports,
      network: MockNetwork(),
    );
    await outbox.ready;
    night = newNight();
  });

  Future<CorrectionResult> correct(
    Report server,
    Profile by, {
    String note = 'תוקן',
    String reason = 'טעות',
    List<DraftPhoto> photos = const [],
  }) => sendCorrection(
    reports: reports,
    outbox: outbox,
    network: MockNetwork(),
    profile: by,
    server: server,
    draft: CorrectionDraft.of(server)
        .withNote(note)
        .withReason(reason)
        .withPhotos(photos),
  );

  test('photos, report and check arrive together; everyone sees', () async {
    await signInAs(auth, guardId);
    final time = DateTime.now();
    final id = reports.newReportId();
    await outbox.enqueue(
      OutboxEntry(
        id: id,
        guardUid: 'u-guard',
        type: ReportType.close,
        note: 'הכול סגור',
        alarm: true,
        alarmMode: AlarmMode.house2,
        photos: [
          for (final n in [1, 2])
            OutboxPhoto(bytes: testPhoto(n).bytes, w: 1280, h: 960),
        ],
        shift: night,
        clientTime: time,
        checkItem: defaultTemplate.items.first,
      ),
    );
    await outbox.flush(guardProfile);
    expect(outbox.entries, isEmpty);
    expect(await reports.reportExistsOnServer(id), isTrue);

    await signInAs(auth, officerId);
    final r = (await logWhere(
      reports,
      night,
      (l) => l.isNotEmpty && !l.single.pending,
    )).single;
    expect((r.id, r.type, r.note), (id, ReportType.close, 'הכול סגור'));
    expect((r.alarm, r.alarmMode), (true, AlarmMode.house2));
    expect((r.guardUid, r.guardName), ('u-guard', 'שומר לדוגמה'));
    expect(r.time.difference(time).inSeconds, 0);
    expect(r.createdAt, isNotNull);
    expect(r.edited, isFalse);
    expect(r.photos.map((p) => (p.path, p.w, p.h)), [
      ('reportPhotos/$id-1', 1280, 960),
      ('reportPhotos/$id-2', 1280, 960),
    ]);
    for (final (i, p) in r.photos.indexed) {
      expect(await reports.loadPhoto(p.path), testPhoto(i + 1).bytes);
    }
    await expectLater(
      reports.loadPhoto('reportPhotos/$id-9'),
      throwsA(isA<DataFailure>()),
    );

    final check =
        (await checklist
                .watchChecks(night)
                .firstWhere((l) => l.isNotEmpty && !l.single.pending))
            .single;
    expect((check.itemId, check.reportId), ('close', id));
  });

  test('the log is a range of nights, in order', () async {
    await signInAs(auth, guardId);
    final month = night.substring(0, 8);
    for (final day in ['12', '10', '11', '20']) {
      await reports.commitReport(problem(reports, '$month$day'));
    }
    final list = await reports
        .watchShiftReports('${month}10', '${month}12')
        .firstWhere((l) => l.length >= 3);
    final shifts = [for (final r in list) r.shift];
    expect(shifts, [...shifts]..sort());
    expect(shifts.toSet(), {'${month}10', '${month}11', '${month}12'});
  });

  test('a report that breaks the rules is undone', () async {
    await signInAs(auth, guardId);
    await reports.commitReport(problem(reports, night));
    for (final bad in [
      problem(reports, night, note: '  '),
      problem(reports, night, note: 'א' * 2001),
      problem(reports, night, by: officerProfile),
    ]) {
      await expectLater(reports.commitReport(bad), denied);
      expect(await reports.reportExistsOnServer(bad.id), isFalse);
    }
    expect(await logWhere(reports, night, (l) => l.length == 1), hasLength(1));
  });

  test('a correction keeps the original, and the second one loses', () async {
    await signInAs(auth, guardId);
    final write = problem(reports, night, note: 'מקור');
    await reports.commitReport(write);
    final first = (await reports.fetchReport(write.id))!;

    expect(
      await correct(first, guardProfile, photos: [testPhoto(5)]),
      CorrectionResult.sent,
    );
    final second = (await reports.fetchReport(write.id))!;
    expect((second.version, second.note), (2, 'תוקן'));
    expect((second.editedBy, second.editReason), ('u-guard', 'טעות'));
    expect(second.editedAt, isNotNull);
    expect(
      await reports.loadPhoto(second.photos.single.path),
      testPhoto(5).bytes,
    );

    // הקב"ט פתח את הגרסה הראשונה.
    await signInAs(auth, officerId);
    await expectLater(
      correct(first, officerProfile, note: 'אחר'),
      throwsA(isA<CorrectionConflict>()),
    );
    expect((await reports.fetchReport(write.id))!.note, 'תוקן');

    expect(
      await correct(second, officerProfile, note: 'של הקב"ט', reason: 'דיוק'),
      CorrectionResult.sent,
    );
    final versions = await reports
        .watchVersions(write.id)
        .firstWhere((l) => l.length == 2);
    final third = (await reports.fetchReport(write.id))!;
    final h = history(third, versions);
    expect(h.map((e) => e.version.n), [3, 2, 1]);
    expect(h.map((e) => e.version.content.note), ['של הקב"ט', 'תוקן', 'מקור']);
    expect(h.map((e) => e.version.byName), [
      'קב"ט לדוגמה',
      'שומר לדוגמה',
      'שומר לדוגמה',
    ]);
    expect(h[1].version.at, second.editedAt);
    expect(h[2].version.at, first.createdAt);
  });

  test('a guard does not correct the report of another', () async {
    await signInAs(auth, guardId);
    final write = problem(reports, night);
    await reports.commitReport(write);
    final r = (await reports.fetchReport(write.id))!;
    await signInAs(auth, guard2Id);
    const other = Profile(
      uid: 'u-guard2',
      name: 'שומר שני',
      role: Role.guard,
      active: true,
    );
    await expectLater(correct(r, other), denied);
    expect((await reports.fetchReport(write.id))!.version, 1);
  });

  test('a saved photo is locked', () async {
    await signInAs(auth, guardId);
    final id = reports.newReportId();
    Future<void> put(int n) => reports.setPhoto(
      'reportPhotos/$id-1',
      reportId: id,
      guardUid: 'u-guard',
      data: testPhoto(n).bytes,
    );
    await put(1);
    // שליחה שנקטעה: מותר לכתוב שוב כל עוד אין דיווח.
    await put(2);
    await reports.commitReport(
      ReportWrite(
        id: id,
        type: ReportType.open,
        guardUid: 'u-guard',
        guardName: 'שומר לדוגמה',
        note: '',
        alarm: true,
        alarmMode: null,
        photos: [ReportPhoto(path: 'reportPhotos/$id-1', w: 1, h: 1)],
        shift: night,
        clientTime: DateTime.now(),
      ),
    );
    await expectLater(put(3), denied);
    expect(await reports.loadPhoto('reportPhotos/$id-1'), testPhoto(2).bytes);
  });

  test('the officer saves the checklist, and a guard cannot', () async {
    await signInAs(auth, officerId);
    List<Object?> docs(ChecklistTemplate t) => [
      for (final i in t.items) i.toDoc(),
    ];
    Future<void> shows(List<ChecklistItem> items) => checklist
        .watchTemplate()
        .firstWhere(
          (t) =>
              docs(t).toString() == docs(ChecklistTemplate(items)).toString(),
        )
        .timeout(const Duration(seconds: 10));

    await shows(defaultTemplate.items);
    const mine = [
      ChecklistItem(id: 'a', title: 'בדיקת גדר', time: '23:15', link: null),
      ChecklistItem(
        id: 'b',
        title: 'סיור',
        time: '1:00',
        link: ReportType.patrol,
      ),
    ];
    await checklist.saveTemplate(mine, by: 'u-officer');
    await shows(mine);

    await signInAs(auth, guardId);
    await expectLater(
      checklist.saveTemplate(defaultTemplate.items, by: 'u-guard'),
      denied,
    );
    await shows(mine);

    await signInAs(auth, officerId);
    await checklist.saveTemplate(defaultTemplate.items, by: 'u-officer');
    await shows(defaultTemplate.items);
  });

  test('checks of the night, by time; not in the name of another', () async {
    await signInAs(auth, guardId);
    final now = DateTime.now();
    CheckWrite at(int minutesAgo, ChecklistItem item, [String? uid]) =>
        CheckWrite(
          shift: night,
          item: item,
          guardUid: uid ?? 'u-guard',
          guardName: 'שומר לדוגמה',
          clientTime: now.subtract(Duration(minutes: minutesAgo)),
        );
    await checklist.commitCheck(at(1, defaultTemplate.items.last));
    await checklist.commitCheck(at(9, defaultTemplate.items.first));
    await expectLater(
      checklist.commitCheck(at(5, defaultTemplate.items[1], 'u-guard2')),
      denied,
    );
    final list = await checklist
        .watchChecks(night)
        .firstWhere((l) => l.length == 2 && l.every((c) => !c.pending))
        .timeout(const Duration(seconds: 10));
    expect(list.map((c) => c.itemId), ['close', 'open']);
  });
}
