import 'dart:io';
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

const _guard = Profile(
  uid: 'u-guard',
  name: 'שומר לדוגמה',
  role: Role.guard,
  active: true,
);

// 02:05 שייך ללילה של אתמול.
final _time = DateTime(2026, 11, 5, 2, 5);

typedef _Env = _EnvOf<MockBackend>;
typedef _EnvOf<B extends ReportsRepository> = ({
  B backend,
  MockNetwork network,
  MemoryOutboxStore store,
  Outbox outbox,
});

Future<_Env> _env({
  Duration timeout = const Duration(minutes: 1),
  DateTime Function()? clock,
}) async {
  final network = MockNetwork();
  final backend = MockBackend(
    latency: Duration.zero,
    network: network,
    clock: clock ?? () => _time,
  );
  await backend.signIn(idToEmail('000000026'), idToPassword('000000026'));
  final store = MemoryOutboxStore();
  final outbox = Outbox(
    store: store,
    reports: backend,
    network: network,
    timeout: timeout,
  );
  await outbox.ready;
  return (backend: backend, network: network, store: store, outbox: outbox);
}

DraftPhoto _photo(int n) =>
    DraftPhoto(bytes: Uint8List.fromList([n, n, n]), w: 1280, h: 960);

Future<SendResult> _send(
  _EnvOf<ReportsRepository> env,
  Draft draft, {
  ChecklistItem? item,
}) => sendReport(
  reports: env.backend,
  outbox: env.outbox,
  network: env.network,
  profile: _guard,
  draft: draft,
  checkItem: item,
  now: _time,
);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  test(
    'with photos, online: photos first, then the report and check',
    () async {
      final env = await _env();
      final draft = const Draft()
          .withType(ReportType.close)
          .withPhotos([_photo(1), _photo(2)])
          .withAlarm(true)
          .withAlarmMode(AlarmMode.full)
          .withNote('  כל השערים נסגרו  ');
      final result = await _send(env, draft, item: defaultTemplate.items[0]);

      expect(result, SendResult.sent);
      expect(env.outbox.entries, isEmpty);
      final doc = env.backend.reportsOnServer.values.single;
      final id = env.backend.reportsOnServer.keys.single;
      expect(doc['shift'], '2026-11-04');
      expect(doc['note'], 'כל השערים נסגרו');
      expect(doc['alarm'], true);
      expect(doc['alarmMode'], 'full');
      expect(doc['photos'], [
        {'path': 'reportPhotos/$id-1', 'w': 1280, 'h': 960},
        {'path': 'reportPhotos/$id-2', 'w': 1280, 'h': 960},
      ]);
      expect(env.backend.photosOnServer, {'$id-1', '$id-2'});
      expect(env.backend.checksOnServer.values.single['reportId'], id);
    },
  );

  test('without photos, online: written directly', () async {
    final env = await _env();
    final result = await _send(
      env,
      const Draft().withType(ReportType.problem).withNote('בעיה'),
    );
    expect(result, SendResult.sent);
    final doc = env.backend.reportsOnServer.values.single;
    expect(doc['alarm'], isNull);
    expect(doc['alarmMode'], isNull);
  });

  test('without photos, offline: queued in the cache, sent later', () async {
    final env = await _env();
    env.network.online = false;
    final result = await _send(
      env,
      const Draft().withType(ReportType.problem).withNote('בעיה'),
    );
    expect(result, SendResult.queued);
    expect(env.backend.reportsOnServer, isEmpty);
    env.network.online = true;
    await _settle();
    expect(env.backend.reportsOnServer, hasLength(1));
  });

  test(
    'with photos, offline: queued, then sent with the original time',
    () async {
      final env = await _env();
      env.network.online = false;
      final draft = const Draft().withType(ReportType.open).withPhotos([
        _photo(1),
      ]);
      expect(await _send(env, draft), SendResult.queued);
      expect(env.outbox.entries.single.clientTime, _time);

      env.network.online = true;
      await env.outbox.flush(_guard);
      expect(env.outbox.entries, isEmpty);
      final doc = env.backend.reportsOnServer.values.single;
      expect(doc['clientTime'], _time);
      expect(doc['shift'], '2026-11-04');
    },
  );

  test('an interrupted send resumes from the same photo', () async {
    final env = await _env(timeout: const Duration(milliseconds: 50));
    final draft = const Draft()
        .withType(ReportType.incident)
        .withNote('גדר פרוצה')
        .withPhotos([_photo(1), _photo(2), _photo(3)]);
    // הקליטה נופלת אחרי התמונה הראשונה.
    var writes = 0;
    final sub = env.backend
        .watchShiftReports('2026-11-04', '2026-11-04')
        .listen((_) {});
    addTearDown(sub.cancel);
    final reports = _CountingReports(
      env.backend,
      onPhoto: () {
        if (++writes == 1) env.network.online = false;
      },
    );
    final outbox = Outbox(
      store: env.store,
      reports: reports,
      network: env.network,
      timeout: const Duration(milliseconds: 50),
    );
    await outbox.ready;
    final result = await sendReport(
      reports: reports,
      outbox: outbox,
      network: env.network,
      profile: _guard,
      draft: draft,
      now: _time,
    );
    expect(result, SendResult.queued);
    final entry = outbox.entries.single;
    expect(entry.photos.map((p) => p.uploaded), [true, false, false]);
    expect(env.backend.photosOnServer, {'${entry.id}-1'});

    env.network.online = true;
    await _settle();
    await outbox.flush(_guard);
    expect(outbox.entries, isEmpty);
    expect(env.backend.reportsOnServer.keys.single, entry.id);
    // התמונה הראשונה לא נשלחה שוב.
    expect(reports.photoPaths.where((p) => p.endsWith('-1')), hasLength(1));
  });

  test('a report already on the server is not written again', () async {
    final env = await _env();
    final draft = const Draft().withType(ReportType.open).withPhotos([
      _photo(1),
    ]);
    await _send(env, draft);
    final id = env.backend.reportsOnServer.keys.single;
    // כמו מחיקה מהתור שלא הספיקה: אותה רשומה חוזרת לתור, וכל התמונות עלו.
    await env.outbox.enqueue(
      OutboxEntry(
        id: id,
        guardUid: 'u-guard',
        type: ReportType.open,
        note: '',
        alarm: false,
        alarmMode: null,
        photos: [OutboxPhoto(bytes: Uint8List(1), w: 1, h: 1, uploaded: true)],
        shift: '2026-11-04',
        clientTime: _time,
      ),
    );
    await env.outbox.flush(_guard);
    expect(env.outbox.entries, isEmpty);
    expect(env.backend.reportsOnServer, hasLength(1));
  });

  group('the server saved, and the answer was lost (FR-54.14)', () {
    Future<_EnvOf<_SendsTwice>> twice() async {
      final env = await _env();
      final reports = _SendsTwice(env.backend);
      final outbox = Outbox(
        store: env.store,
        reports: reports,
        network: env.network,
      );
      await outbox.ready;
      return (
        backend: reports,
        network: env.network,
        store: env.store,
        outbox: outbox,
      );
    }

    test('a report, with and without photos: sent, once', () async {
      for (final photos in [
        <DraftPhoto>[],
        [_photo(1)],
      ]) {
        final env = await twice();
        final result = await _send(
          env,
          const Draft()
              .withType(ReportType.problem)
              .withNote('בעיה')
              .withPhotos(photos),
        );
        expect(result, SendResult.sent);
        expect(env.outbox.entries, isEmpty);
        final real = env.backend.real;
        expect(real.reportsOnServer, hasLength(1));
      }
    });

    test('a correction: sent, without "updated meanwhile"', () async {
      for (final photos in [
        <DraftPhoto>[],
        [_photo(1)],
      ]) {
        final env = await twice();
        final notices = <CorrectionNotice>[];
        env.outbox.notices.listen(notices.add);
        await _send(
          env,
          const Draft().withType(ReportType.problem).withNote('בעיה'),
        );
        final real = env.backend.real;
        final r = (await real.fetchReport(real.reportsOnServer.keys.single))!;
        final result = await sendCorrection(
          reports: env.backend,
          outbox: env.outbox,
          network: env.network,
          profile: _guard,
          server: r,
          draft: CorrectionDraft.of(r)
              .withNote('תוקן')
              .withReason('טעות')
              .withPhotos(photos),
          now: _time,
        );
        await _settle();
        expect(result, CorrectionResult.sent);
        expect(env.outbox.entries, isEmpty);
        expect(notices, isEmpty);
        expect(real.reportsOnServer[r.id]!['version'], 2);
      }
    });
  });

  test('flush sends only the signed-in user\'s entries', () async {
    final env = await _env();
    env.network.online = false;
    await env.outbox.enqueue(
      OutboxEntry(
        id: env.backend.newReportId(),
        guardUid: 'someone-else',
        type: ReportType.open,
        note: '',
        alarm: false,
        alarmMode: null,
        photos: [OutboxPhoto(bytes: Uint8List(1), w: 1, h: 1)],
        shift: '2026-11-04',
        clientTime: _time,
      ),
    );
    env.network.online = true;
    await env.outbox.flush(_guard);
    expect(env.outbox.entries, hasLength(1));
  });

  test('only one flush runs at a time', () async {
    final env = await _env();
    final a = env.outbox.flush(_guard);
    final b = env.outbox.flush(_guard);
    expect(identical(a, b), isTrue);
    await a;
    expect(identical(env.outbox.flush(_guard), a), isFalse);
  });

  test('offline flush does nothing', () async {
    final env = await _env();
    env.network.online = false;
    await env.outbox.flush(_guard);
  });

  test('pendingItemIds', () {
    final e = OutboxEntry(
      id: 'x',
      guardUid: 'u',
      type: ReportType.close,
      note: '',
      alarm: false,
      alarmMode: null,
      photos: const [],
      shift: '2026-11-04',
      clientTime: _time,
      checkItem: defaultTemplate.items[0],
    );
    expect(pendingItemIds([e], '2026-11-04', guardUid: 'u'), {'close'});
    expect(pendingItemIds([e], '2026-11-05', guardUid: 'u'), isEmpty);
    // רשומה שנשארה בטלפון ממשתמש אחר לא נחשבת.
    expect(pendingItemIds([e], '2026-11-04', guardUid: 'other'), isEmpty);
  });

  test('a flush that ends after dispose does not throw', () async {
    final env = await _env();
    env.network.online = false;
    await _send(
      env,
      const Draft().withType(ReportType.open).withPhotos([_photo(1)]),
    );
    env.network.online = true;
    final flush = env.outbox.flush(_guard);
    env.outbox.dispose();
    await flush;
    await env.outbox.clear();
  });

  test('a store that fails leaves an empty queue, without a crash', () async {
    final network = MockNetwork();
    final backend = MockBackend(latency: Duration.zero, network: network);
    final outbox = Outbox(
      store: _BrokenStore(),
      reports: backend,
      network: network,
    );
    await outbox.ready;
    expect(outbox.entries, isEmpty);
    await outbox.clear();
    expect(outbox.isQueued('x'), isFalse);
  });

  group('file store hardening', () {
    late Directory dir;
    late FileOutboxStore store;

    OutboxEntry entry(String id) => OutboxEntry(
      id: id,
      guardUid: 'u-guard',
      type: ReportType.open,
      note: '',
      alarm: false,
      alarmMode: null,
      photos: [
        OutboxPhoto(bytes: Uint8List.fromList([9]), w: 1, h: 1),
      ],
      shift: '2026-11-04',
      clientTime: _time,
    );

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('outbox');
      store = FileOutboxStore(() async => dir);
    });
    tearDown(() => dir.delete(recursive: true));

    test('isSafeOutboxId accepts only letters and digits', () {
      expect(isSafeOutboxId('AbC123xyzAbC123xyz00'), isTrue);
      expect(isSafeOutboxId(''), isFalse);
      expect(isSafeOutboxId('../evil'), isFalse);
      expect(isSafeOutboxId('a/b'), isFalse);
      expect(isSafeOutboxId(r'a\b'), isFalse);
      expect(isSafeOutboxId('a.b'), isFalse);
      expect(isSafeOutboxId('a' * 41), isFalse);
    });

    test('put refuses an id that could leave the folder', () async {
      await expectLater(store.put(entry('../evil')), throwsArgumentError);
      expect(dir.listSync(), isEmpty);
      expect(File('${dir.parent.path}/evil.json').existsSync(), isFalse);
    });

    test('delete ignores an unsafe id', () async {
      await store.put(entry('abc'));
      await store.delete('../abc');
      await store.delete('');
      expect((await store.load()).single.id, 'abc');
    });

    test('a file whose name does not match its id is skipped', () async {
      await store.put(entry('abc'));
      final good = File('${dir.path}/abc.json').readAsStringSync();
      // קבצים שנערכו מבחוץ: מזהה של רשומה אחרת, ומזהה שיוצא מהתיקייה.
      File('${dir.path}/zzz.json').writeAsStringSync(good);
      File('${dir.path}/bad.json')
          .writeAsStringSync(good.replaceFirst('"abc"', '"../abc"'));
      expect((await store.load()).map((e) => e.id), ['abc']);
    });

    test('broken records do not hide the good ones', () async {
      await store.put(entry('good1'));
      File('${dir.path}/notjson.json').writeAsStringSync('{oops');
      File('${dir.path}/empty.json').writeAsStringSync('');
      File('${dir.path}/list.json').writeAsStringSync('[1,2]');
      File('${dir.path}/fields.json').writeAsStringSync('{"id":"fields"}');
      // רשומה שהתמונה שלה נמחקה.
      await store.put(entry('nophoto'));
      File('${dir.path}/nophoto-1.jpg').deleteSync();
      // סוג דיווח לא מוכר.
      await store.put(entry('badtype'));
      final f = File('${dir.path}/badtype.json');
      f.writeAsStringSync(
        f.readAsStringSync().replaceFirst('"open"', '"nope"'),
      );
      expect((await store.load()).map((e) => e.id), ['good1']);
    });

    test('clear removes everything', () async {
      await store.put(entry('abc'));
      await store.put(entry('def'));
      await store.clear();
      expect(dir.listSync(), isEmpty);
      expect(await store.load(), isEmpty);
    });

    test('delete of one record keeps the other', () async {
      await store.put(entry('abc'));
      await store.put(entry('abcd'));
      await store.delete('abc');
      expect((await store.load()).single.id, 'abcd');
      expect(File('${dir.path}/abcd-1.jpg').existsSync(), isTrue);
    });
  });

  test(
    'the file store survives a restart, and delete removes photos',
    () async {
      final dir = await Directory.systemTemp.createTemp('outbox');
      addTearDown(() => dir.delete(recursive: true));
      final entry = OutboxEntry(
        id: 'abc',
        guardUid: 'u-guard',
        type: ReportType.close,
        note: 'הערה',
        alarm: true,
        alarmMode: AlarmMode.house2,
        photos: [
          OutboxPhoto(bytes: Uint8List.fromList([1, 2]), w: 3, h: 4),
          OutboxPhoto(bytes: Uint8List.fromList([5]), w: 6, h: 7),
        ],
        shift: '2026-11-04',
        clientTime: _time,
        checkItem: defaultTemplate.items[0],
      );
      await FileOutboxStore(() async => dir).put(entry);
      await FileOutboxStore(() async => dir).put(entry.withUploaded(0));

      final loaded = (await FileOutboxStore(() async => dir).load()).single;
      expect(loaded.photos.map((p) => p.uploaded), [true, false]);
      expect(loaded.photos[0].bytes, [1, 2]);
      expect(loaded.photos[1].w, 6);
      expect(loaded.alarmMode, AlarmMode.house2);
      expect(loaded.clientTime, _time);
      expect(loaded.checkItem?.link, ReportType.close);

      await FileOutboxStore(() async => dir).delete('abc');
      expect(dir.listSync(), isEmpty);
    },
  );

  group('corrections (FR-48.10)', () {
    /// סגירה עם תמונה אחת, בשרת.
    Future<Report> sent(_Env env) async {
      await _send(
        env,
        const Draft()
            .withType(ReportType.close)
            .withPhotos([_photo(1)])
            .withAlarm(true)
            .withAlarmMode(AlarmMode.house2),
      );
      final id = env.backend.reportsOnServer.keys.single;
      return (await env.backend.fetchReport(id))!;
    }

    Future<CorrectionResult> correct(
      _Env env,
      Report r, {
      List<DraftPhoto> photos = const [],
      AlarmMode mode = AlarmMode.full,
    }) => sendCorrection(
      reports: env.backend,
      outbox: env.outbox,
      network: env.network,
      profile: _guard,
      server: r,
      draft: CorrectionDraft.of(r)
          .withAlarmMode(mode)
          .withPhotos(photos)
          .withReason(' שכחתי '),
      now: _time,
    );

    test('with a photo: new photo numbers, then the batch', () async {
      final env = await _env();
      final r = await sent(env);
      expect(await correct(env, r, photos: [_photo(2)]), CorrectionResult.sent);
      expect(env.outbox.entries, isEmpty);
      final doc = env.backend.reportsOnServer[r.id]!;
      expect(doc['version'], 2);
      expect(doc['alarmMode'], 'full');
      expect(doc['editReason'], 'שכחתי');
      expect(doc['photos'], [
        {'path': 'reportPhotos/${r.id}-1', 'w': 1280, 'h': 960},
        {'path': 'reportPhotos/${r.id}-2', 'w': 1280, 'h': 960},
      ]);
      expect(env.backend.versionsOnServer(r.id)[1]!['alarmMode'], 'house2');
    });

    test('offline: waits in the queue, then sent', () async {
      final env = await _env();
      final r = await sent(env);
      env.network.online = false;
      expect(
        await correct(env, r, photos: [_photo(2)]),
        CorrectionResult.queued,
      );
      expect(env.outbox.entries.single.id, correctionId(r.id, 2));
      expect(env.outbox.hasCorrection(r.id), isTrue);
      expect(env.outbox.hasCorrection('other'), isFalse);
      // לא דיווח נוסף במשימות של הצ'ק ליסט.
      expect(
        pendingItemIds(env.outbox.entries, r.shift, guardUid: 'u-guard'),
        isEmpty,
      );

      env.network.online = true;
      await env.outbox.flush(_guard);
      expect(env.outbox.entries, isEmpty);
      expect(env.backend.reportsOnServer[r.id]!['version'], 2);
    });

    test('corrected meanwhile: dropped, nothing uploaded, a notice', () async {
      final env = await _env();
      final notices = <CorrectionNotice>[];
      env.outbox.notices.listen(notices.add);
      final r = await sent(env);
      env.network.online = false;
      await correct(env, r, photos: [_photo(2)]);
      env.network.online = true;
      // מישהו תיקן בינתיים, ישר.
      expect(
        await correct(env, r, mode: AlarmMode.house1),
        CorrectionResult.sent,
      );

      await env.outbox.flush(_guard);
      await _settle();
      expect(env.outbox.entries, isEmpty);
      expect(notices, [CorrectionNotice.conflict]);
      expect(env.backend.photosOnServer, isNot(contains('${r.id}-2')));
      expect(env.backend.reportsOnServer[r.id]!['alarmMode'], 'house1');
      expect(
        env.outbox.takeDropped(correctionId(r.id, 2)),
        CorrectionNotice.conflict,
      );
    });

    test(
      'already saved before (the delete did not happen): just removed',
      () async {
        final env = await _env();
        final notices = <CorrectionNotice>[];
        env.outbox.notices.listen(notices.add);
        final r = await sent(env);
        await correct(env, r, photos: [_photo(2)]);
        // אותה רשומה שוב בתור, כאילו המחיקה נקטעה.
        await env.outbox.enqueue(
          OutboxEntry(
            id: correctionId(r.id, 2),
            guardUid: 'u-guard',
            type: ReportType.close,
            note: '',
            alarm: true,
            alarmMode: AlarmMode.full,
            photos: [OutboxPhoto(bytes: _photo(2).bytes, w: 1280, h: 960)],
            shift: r.shift,
            clientTime: _time,
            correction: (
              reportId: r.id,
              baseVersion: 1,
              photoOffset: 1,
              reason: 'שכחתי',
            ),
          ),
        );
        await env.outbox.flush(_guard);
        await _settle();
        expect(env.outbox.entries, isEmpty);
        expect(notices, isEmpty);
        expect(env.backend.reportsOnServer[r.id]!['version'], 2);
      },
    );

    test('rejected by the server: dropped, not kept forever', () async {
      var now = _time;
      final env = await _env(clock: () => now);
      final notices = <CorrectionNotice>[];
      env.outbox.notices.listen(notices.add);
      final r = await sent(env);
      env.network.online = false;
      await correct(env, r, mode: AlarmMode.house1, photos: [_photo(2)]);
      // 17 שעות אחרי: השומר כבר לא יכול לתקן (16 שעות בכללים).
      now = _time.add(const Duration(hours: 17));
      env.network.online = true;
      await env.outbox.flush(_guard);
      await _settle();
      expect(env.outbox.entries, isEmpty);
      expect(notices, [CorrectionNotice.rejected]);
      expect(env.backend.reportsOnServer[r.id]!['version'], isNull);
    });

    test('the file store keeps the correction', () async {
      final dir = await Directory.systemTemp.createTemp('outbox');
      addTearDown(() => dir.delete(recursive: true));
      final store = FileOutboxStore(() async => dir);
      await store.put(
        OutboxEntry(
          id: correctionId('abc', 3),
          guardUid: 'u-guard',
          type: ReportType.open,
          note: '',
          alarm: false,
          alarmMode: null,
          photos: [
            OutboxPhoto(bytes: Uint8List.fromList([1]), w: 1, h: 1),
          ],
          shift: '2026-11-04',
          clientTime: _time,
          correction: (
            reportId: 'abc',
            baseVersion: 2,
            photoOffset: 4,
            reason: 'סיבה',
          ),
        ),
      );
      final loaded = (await FileOutboxStore(() async => dir).load()).single;
      expect(loaded.id, 'abcv3');
      expect(loaded.correction, (
        reportId: 'abc',
        baseVersion: 2,
        photoOffset: 4,
        reason: 'סיבה',
      ));
      expect(loaded.photoPathOf(0), 'reportPhotos/abc-5');
      // המחיקה של הדיווח abc לא נוגעת בקבצים של התיקון.
      await store.delete('abc');
      expect(await store.load(), hasLength(1));
    });
  });
}

/// מעביר הכול לשרת המדומה, וסופר את כתיבות התמונות.
class _CountingReports implements ReportsRepository {
  _CountingReports(this._inner, {required this.onPhoto});

  final ReportsRepository _inner;
  final void Function() onPhoto;
  final photoPaths = <String>[];

  @override
  String newReportId() => _inner.newReportId();

  @override
  Stream<List<Report>> watchShiftReports(String from, String to) =>
      _inner.watchShiftReports(from, to);

  @override
  Future<void> setPhoto(
    String path, {
    required String reportId,
    required String guardUid,
    required Uint8List data,
  }) async {
    await _inner.setPhoto(
      path,
      reportId: reportId,
      guardUid: guardUid,
      data: data,
    );
    photoPaths.add(path);
    onPhoto();
  }

  @override
  Future<bool> reportExistsOnServer(String id) =>
      _inner.reportExistsOnServer(id);

  @override
  Future<void> commitReport(ReportWrite report, {CheckWrite? check}) =>
      _inner.commitReport(report, check: check);

  @override
  Future<Uint8List> loadPhoto(String path) => _inner.loadPhoto(path);

  @override
  Future<Report?> fetchReport(String id) => _inner.fetchReport(id);

  @override
  Future<void> correctReport(CorrectionWrite c) => _inner.correctReport(c);

  @override
  Stream<List<ReportVersion>> watchVersions(String reportId) =>
      _inner.watchVersions(reportId);
}

/// אחסון שלא עובד (למשל בלי מקום בטלפון).
class _BrokenStore implements OutboxStore {
  @override
  Future<List<OutboxEntry>> load() => Future.error(const FileSystemException());

  @override
  Future<void> put(OutboxEntry entry) =>
      Future.error(const FileSystemException());

  @override
  Future<void> delete(String id) => Future.error(const FileSystemException());

  @override
  Future<void> clear() => Future.error(const FileSystemException());
}

/// כל כתיבה נשלחת פעמיים, והתשובה היא של השנייה.
class _SendsTwice implements ReportsRepository {
  _SendsTwice(this.real);

  final MockBackend real;

  @override
  String newReportId() => real.newReportId();

  @override
  Future<void> commitReport(ReportWrite report, {CheckWrite? check}) async {
    await real.commitReport(report, check: check);
    await real.commitReport(report, check: check);
  }

  @override
  Future<void> correctReport(CorrectionWrite c) async {
    await real.correctReport(c);
    await real.correctReport(c);
  }

  @override
  Future<bool> reportExistsOnServer(String id) => real.reportExistsOnServer(id);

  @override
  Future<Report?> fetchReport(String id) => real.fetchReport(id);

  @override
  Future<void> setPhoto(
    String path, {
    required String reportId,
    required String guardUid,
    required Uint8List data,
  }) => real.setPhoto(path, reportId: reportId, guardUid: guardUid, data: data);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
