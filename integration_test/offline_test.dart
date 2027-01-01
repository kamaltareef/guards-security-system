import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/backend.dart';
import 'package:guards_security_system/data/firebase/firebase_auth_repository.dart';
import 'package:guards_security_system/data/firebase/firebase_start.dart';
import 'package:guards_security_system/data/firebase/firestore_cache.dart';
import 'package:guards_security_system/data/firebase/firestore_checklist_repository.dart';
import 'package:guards_security_system/data/firebase/firestore_patrol_repository.dart';
import 'package:guards_security_system/data/firebase/firestore_reports_repository.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/providers.dart';
import 'package:guards_security_system/features/admin/users_view.dart';
import 'package:guards_security_system/features/auth/session.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/patrol/patrol_controller.dart';
import 'package:guards_security_system/features/patrol/patrol_store.dart';
import 'package:guards_security_system/features/reports/correction_data.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:guards_security_system/features/reports/outbox.dart';
import 'package:guards_security_system/features/reports/outbox_store.dart';
import 'package:guards_security_system/features/reports/report_data.dart';
import 'package:guards_security_system/features/torch/torch.dart';
import 'package:integration_test/integration_test.dart';

import '../test/app_harness.dart' show RecordingTorch;
import '../test/contract/patrols_contract.dart';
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

/// התוסף באנדרואיד מריץ כל פעולה ב-thread משלה, ולכן פעולות מאותו רגע יכולות
/// להתחלף. באפליקציה יש ביניהן תמיד פעולה של המשתמש.
Future<void> _gap() => Future<void>.delayed(const Duration(milliseconds: 100));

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

  test('a whole patrol without reception arrives once, together', () async {
    final reports = FirestoreReportsRepository();
    final patrols = FirestorePatrolRepository();
    final id = patrols.newPatrolId();
    await db.disableNetwork();
    final scans = scansOf(patrolPoints);
    final writes = [patrols.startPatrol(startOf(id, night))];
    await _gap();
    for (var i = 1; i <= scans.length; i++) {
      writes.add(patrols.recordScans(id, scans.sublist(0, i)));
      await _gap();
    }
    writes.add(finishOf(patrols, id, night, scans));
    await _gap();
    final local = await patrols.watchPatrol(id).firstWhere((p) => p != null);
    expect((local!.status, local.pending), (PatrolStatus.done, true));

    await db.enableNetwork();
    // כולן התקבלו, לפי הסדר: אף סריקה לא נדחתה.
    await Future.wait(writes).timeout(const Duration(seconds: 20));
    final p = await patrols
        .watchPatrol(id)
        .firstWhere((p) => p != null && !p.pending);
    expect(p!.scans, hasLength(patrolPoints.length));
    expect((await reports.fetchReport(id))!.patrolId, id);
    final checks = await checklist
        .watchChecks(night)
        .firstWhere((l) => l.length == 1 && !l.single.pending);
    expect(checks.single.reportId, id);
  });

  group('leaving the phone to another user (FR-54.15, R-DB-3)', () {
    test('the cache and unsent writes are gone, without a restart', () async {
      final reports = FirestoreReportsRepository();
      final cache = FirestoreCache();
      const cached = GetOptions(source: Source.cache);
      final sent = problem(reports, night);
      await reports.commitReport(sent);
      expect(await cache.settle(const Duration(seconds: 5)), isTrue);
      expect((await db.doc('reports/${sent.id}').get(cached)).exists, isTrue);

      await db.disableNetwork();
      final lost = problem(reports, night, note: 'לא נשלח');
      reports.commitReport(lost).ignore();
      await _gap();
      expect(await cache.settle(const Duration(milliseconds: 500)), isFalse);

      await cache.clear();
      await signInAs(auth, guard2Id);
      await expectLater(
        db.doc('reports/${sent.id}').get(cached),
        throwsA(isA<FirebaseException>()),
      );
      // Firestore נפתח מחדש, עם קליטה, וממשיך לעבוד.
      final list = await logWhere(reports, night, (l) => l.isNotEmpty);
      expect(list.single.id, sent.id);
      expect(await reports.reportExistsOnServer(lost.id), isFalse);
    });

    test('the app: out and in again, and the lists are live', () async {
      final c = ProviderContainer(
        overrides: [
          backendProvider.overrideWithValue(Backend.emulator),
          networkProvider.overrideWithValue(MockNetwork()),
          outboxStoreProvider.overrideWithValue(MemoryOutboxStore()),
          patrolStoreProvider.overrideWithValue(MemoryPatrolStore()),
          torchProvider.overrideWithValue(RecordingTorch()),
        ],
      );
      addTearDown(c.dispose);
      await c.read(outboxProvider).ready;
      final sessions = c.listen(sessionProvider, (_, _) {});
      final users = c.listen(usersProvider, (_, _) {});
      final checks = c.listen(checksProvider(night), (_, _) {});
      final map = c.listen(mapDataProvider, (_, _) {});

      Future<void> until(bool Function() ok) async {
        final end = DateTime.now().add(const Duration(seconds: 10));
        while (!ok()) {
          expect(DateTime.now().isBefore(end), isTrue, reason: 'timed out');
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }

      // פעמיים אותו קב"ט: גם אז המאזינים נפתחים מחדש.
      for (var round = 1; round <= 2; round++) {
        await signInAs(auth, officerId);
        await until(
          () =>
              sessions.read().value is SessionReady &&
              users.read().value != null &&
              !users.read().isLoading &&
              !map.read().isLoading,
        );
        await checklist.commitCheck(
          CheckWrite(
            shift: night,
            item: defaultTemplate.items.first,
            guardUid: officerProfile.uid,
            guardName: officerProfile.name,
            clientTime: DateTime.now(),
          ),
        );
        await until(() => checks.read().value?.length == round);
        await c.read(signOutProvider)();
        await until(() => sessions.read().value is SignedOut);
        expect(c.read(noticeProvider), '');
      }
    });
  });
}
