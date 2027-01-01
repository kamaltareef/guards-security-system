import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/backend.dart';
import 'package:guards_security_system/data/firebase/firebase_auth_repository.dart';
import 'package:guards_security_system/data/firebase/firebase_start.dart';
import 'package:guards_security_system/data/firebase/firestore_checklist_repository.dart';
import 'package:guards_security_system/data/firebase/firestore_reports_repository.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/reports/correction_data.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:guards_security_system/features/reports/outbox.dart';
import 'package:guards_security_system/features/reports/outbox_store.dart';
import 'package:integration_test/integration_test.dart';

import '../test/contract/reports_contract.dart';

// התור מול המטמון של Firestore (FR-54.13, FR-54.14), באמולטור המקומי: מה
// שנשלח שוב אחרי ניתוק נשמר פעם אחת. השרת המדומה לא יכול לבדוק את זה.

/// הקליטה נופלת בדיוק כשהדיווח או התיקון נכתבים: הכתיבה נשארת במטמון.
class _DropsOnCommit extends FirestoreReportsRepository {
  bool drop = true;

  Future<void> _maybeDrop() async {
    if (drop) await FirebaseFirestore.instance.disableNetwork();
    drop = false;
  }

  @override
  Future<void> commitReport(ReportWrite report, {CheckWrite? check}) async {
    await _maybeDrop();
    return super.commitReport(report, check: check);
  }

  @override
  Future<void> correctReport(CorrectionWrite c) async {
    await _maybeDrop();
    return super.correctReport(c);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late final FirebaseAuthRepository auth;
  late final FirestoreChecklistRepository checklist;
  late FirebaseFirestore db;
  late String night;

  setUpAll(() async {
    await startFirebase(Backend.emulator);
    auth = FirebaseAuthRepository();
    checklist = FirestoreChecklistRepository();
  });
  setUp(() async {
    db = FirebaseFirestore.instance;
    night = newNight();
    await signInAs(auth, guardId);
  });
  tearDown(() => db.enableNetwork());

  Outbox outboxOf(FirestoreReportsRepository reports) => Outbox(
    store: MemoryOutboxStore(),
    reports: reports,
    network: MockNetwork(),
    timeout: const Duration(seconds: 2),
  );

  OutboxEntry entry(String id, {OutboxCorrection? correction}) => OutboxEntry(
    id: correction == null ? id : correctionId(id, correction.baseVersion + 1),
    guardUid: 'u-guard',
    type: correction == null ? ReportType.close : ReportType.problem,
    note: 'הערה',
    alarm: correction == null ? false : null,
    alarmMode: null,
    photos: [OutboxPhoto(bytes: testPhoto(7).bytes, w: 1280, h: 960)],
    shift: night,
    clientTime: DateTime.now(),
    checkItem: correction == null ? defaultTemplate.items.first : null,
    correction: correction,
  );

  test('a report without photos waits in the cache, then arrives', () async {
    final reports = FirestoreReportsRepository();
    await logWhere(reports, night, (l) => l.isEmpty);
    await db.disableNetwork();
    final write = problem(reports, night);
    final done = reports.commitReport(write);
    final waiting = await logWhere(reports, night, (l) => l.length == 1);
    expect(waiting.single.pending, isTrue);

    await db.enableNetwork();
    await done;
    final sent = await logWhere(
      reports,
      night,
      (l) => l.length == 1 && !l.single.pending,
    );
    expect(sent.single.id, write.id);
  });

  test('the queue gave up, and the cache sent it: saved once', () async {
    final reports = _DropsOnCommit();
    final outbox = outboxOf(reports);
    await outbox.ready;
    final id = reports.newReportId();
    await outbox.enqueue(entry(id));
    await outbox.flush(guardProfile);
    expect(outbox.isQueued(id), isTrue);

    await db.enableNetwork();
    // מיד, לפני שהכתיבה מהמטמון בהכרח הגיעה.
    await outbox.flush(guardProfile);
    if (outbox.isQueued(id)) await outbox.flush(guardProfile);
    expect(outbox.entries, isEmpty);
    await logWhere(reports, night, (l) => l.length == 1 && !l.single.pending);
    final checks = await checklist
        .watchChecks(night)
        .firstWhere((l) => l.every((c) => !c.pending));
    expect(checks, hasLength(1));
  });

  test('the same with a correction: no false "updated meanwhile"', () async {
    final reports = _DropsOnCommit()..drop = false;
    final write = problem(reports, night);
    await reports.commitReport(write);
    reports.drop = true;
    final outbox = outboxOf(reports);
    await outbox.ready;
    final notices = <CorrectionNotice>[];
    outbox.notices.listen(notices.add);
    await outbox.enqueue(
      entry(
        write.id,
        correction: (
          reportId: write.id,
          baseVersion: 1,
          photoOffset: 0,
          reason: 'טעות',
        ),
      ),
    );
    await outbox.flush(guardProfile);
    expect(outbox.entries, hasLength(1));

    await db.enableNetwork();
    await outbox.flush(guardProfile);
    if (outbox.entries.isNotEmpty) await outbox.flush(guardProfile);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(outbox.entries, isEmpty);
    expect(notices, isEmpty);
    final r = (await reports.fetchReport(write.id))!;
    expect((r.version, r.note, r.photos.length), (2, 'הערה', 1));
  });

  test('a photo that waits is written to the cache once', () async {
    final reports = FirestoreReportsRepository();
    final id = reports.newReportId();
    Future<void> put(int n) => reports.setPhoto(
      'reportPhotos/$id-1',
      reportId: id,
      guardUid: 'u-guard',
      data: testPhoto(n).bytes,
    );
    await db.disableNetwork();
    final first = put(1);
    expect(identical(put(1), first), isTrue);
    final other = put(2);
    expect(identical(other, first), isFalse);
    await db.enableNetwork();
    await Future.wait([first, other]);
    expect(await reports.loadPhoto('reportPhotos/$id-1'), testPhoto(2).bytes);
  });
}
