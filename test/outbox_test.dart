import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/checklist/models.dart';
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

typedef _Env = ({
  MockBackend backend,
  MockNetwork network,
  MemoryOutboxStore store,
  Outbox outbox,
});

Future<_Env> _env({Duration timeout = const Duration(minutes: 1)}) async {
  final network = MockNetwork();
  final backend = MockBackend(
    latency: Duration.zero,
    network: network,
    clock: () => _time,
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

Future<SendResult> _send(_Env env, Draft draft, {ChecklistItem? item}) =>
    sendReport(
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
    final result = await _send(env, const Draft().withType(ReportType.patrol));
    expect(result, SendResult.sent);
    final doc = env.backend.reportsOnServer.values.single;
    expect(doc['alarm'], isNull);
    expect(doc['alarmMode'], isNull);
  });

  test('without photos, offline: queued in the cache, sent later', () async {
    final env = await _env();
    env.network.online = false;
    final result = await _send(env, const Draft().withType(ReportType.patrol));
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
    expect(pendingItemIds([e], '2026-11-04'), {'close'});
    expect(pendingItemIds([e], '2026-11-05'), isEmpty);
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
}
