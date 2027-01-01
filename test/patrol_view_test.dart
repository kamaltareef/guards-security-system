import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/format.dart';
import 'package:guards_security_system/core/widgets/controls.dart' show AppTag;
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/features/checklist/checklist_data.dart';
import 'package:guards_security_system/features/patrol/code_image.dart';
import 'package:guards_security_system/features/patrol/mock_checkpoints.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/patrol/patrol_controller.dart'
    show autoEndCancelled;
import 'package:guards_security_system/features/patrol/patrol_data.dart';
import 'package:guards_security_system/features/patrol/patrol_store.dart';
import 'package:guards_security_system/features/patrol/patrol_view.dart'
    show patrolQueued;
import 'package:guards_security_system/features/patrol/scan_feedback.dart';

import 'app_harness.dart';

// סיור מתועד בלי מיקום (FR-43, FR-44, שלבים T1.2–T1.3), כשומר לדוגמה
// (`000000026`). אין מצלמה בבדיקות: סורקים בסריקה המדומה של גרסת הפיתוח.

const _guardId = '000000026';

/// 23:00 של הלילה הנוכחי: בתוך שעות המשמרת. אחרי חצות הלילה התחיל אתמול.
DateTime _night() {
  final now = DateTime.now();
  final day = now.hour < 12 ? now.subtract(const Duration(days: 1)) : now;
  return DateTime(day.year, day.month, day.day, 23);
}

DateTime _clock = _night();

Future<MockBackend> _open(
  WidgetTester tester, {
  DateTime? at,
  MemoryPatrolStore? store,
  String id = _guardId,
  Set<MarkerKind> markers = const {MarkerKind.start, MarkerKind.end},
  List<Override> extra = const [],
  Widget Function(ValueChanged<String>)? camera,
  ScanFeedback? feedback,
}) async {
  _clock = at ?? _night();
  final backend = await pumpApp(
    tester,
    idNumber: id,
    feedback: feedback,
    registeredMarkers: markers,
    cameraView: camera,
    patrolStore: store,
    // השרת באותה שעה: הוא דוחה זמן התחלה שיותר מ-5 דקות בעתיד.
    clock: () => _clock,
    overrides: [clockProvider.overrideWithValue(() => _clock), ...extra],
  );
  // מסך גבוה, כדי שכל שש נקודות הסריקה המדומה ייכנסו.
  tester.view.physicalSize = const Size(375, 1400);
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _scan(WidgetTester tester, String name) async {
  await _tap(tester, find.byKey(const Key('patrol-scan')));
  await _tap(tester, find.byKey(Key('fake-scan-$name')));
}

/// קוד שלא מתקבל: ההודעה, והמצלמה נשארת פתוחה עד "סגירה".
Future<void> _scanRejected(
  WidgetTester tester,
  String name,
  String message,
) async {
  await _tap(tester, find.byKey(const Key('patrol-scan')));
  await _tap(tester, find.byKey(Key('fake-scan-$name')));
  expect(find.text(message), findsOneWidget);
  expect(find.byKey(const Key('scanner')), findsOneWidget);
  await _tap(tester, find.byKey(const Key('scanner-close')));
}

/// "התחלת סיור" ([key]) וסריקת ברקוד ההתחלה (FR-43.19).
Future<void> _start(WidgetTester tester, String key) async {
  await _tap(tester, find.byKey(Key(key)));
  expect(_text(tester, 'scanner-hint'), scanStartHint);
  await _tap(tester, find.byKey(const Key('fake-scan-start')));
}

Future<void> _scanAll(WidgetTester tester) async {
  for (final name in mockCheckpointCodes.keys) {
    await _scan(tester, name);
  }
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

Finder _inTask(String id, Finder f) =>
    find.descendant(of: find.byKey(Key('task-$id')), matching: f);

ActivePatrol _saved({
  required DateTime start,
  List<PatrolScan> scans = const [],
}) => ActivePatrol(
  id: 'p1',
  guardUid: 'u-guard',
  guardName: 'שומר לדוגמה',
  shift: '2026-11-04',
  start: start,
  route: false,
  expected: [for (final c in mockCheckpoints) (id: c.id, name: c.name)],
  itemId: 'patrol',
  scans: scans,
);

void main() {
  testWidgets('from the checklist: scan everything, save, the task is marked', (
    tester,
  ) async {
    final feedback = RecordingScanFeedback();
    final backend = await _open(tester, feedback: feedback);
    await _tap(tester, find.text("צ'ק ליסט"));
    // לפני ברקוד ההתחלה: נקודה או ברקוד הסיום לא מתחילים סיור.
    await _tap(tester, find.byKey(const Key('act-patrol')));
    await _tap(tester, find.byKey(const Key('fake-scan-שער ראשי')));
    expect(find.text(scanStartFirst), findsOneWidget);
    await _tap(tester, find.byKey(const Key('fake-scan-end')));
    expect(find.byKey(const Key('patrol-bar')), findsNothing);
    await _tap(tester, find.byKey(const Key('fake-scan-start')));
    expect(find.byKey(const Key('patrol-page')), findsOneWidget);
    expect(_text(tester, 'patrol-count'), '0 מתוך 6 נקודות ביקורת');
    // כפתור הסריקה: עיגול עם סימן QR, והטקסט רק לקורא מסך.
    final scan = find.byKey(const Key('patrol-scan'));
    expect(tester.getSize(scan), const Size(100, 100));
    expect(find.text('סריקת נקודה'), findsNothing);
    expect(find.bySemanticsLabel('סריקת נקודה'), findsOneWidget);
    expect(backend.patrolsOnServer.values.single['clientStart'], _clock);

    // הסדר חופשי (FR-43.18).
    _clock = _clock.add(const Duration(minutes: 3));
    await _scan(tester, 'שער 3');
    expect(find.text('שער 3 נסרק · ${fmtTime(_clock)}'), findsOneWidget);
    expect(find.byKey(const Key('patrol-page')), findsOneWidget);
    await _scanRejected(tester, 'שער 3', scanAgain);
    await _scanRejected(tester, 'start', scanAlreadyStarted);
    // ברקוד הסיום לפני הזמן: מה חסר, והסיור ממשיך (FR-43.20).
    await _scanRejected(
      tester,
      'end',
      missingText(['שער ראשי', 'שער אושרה', 'שער 1', 'שער 2', 'מצלמה דרומית']),
    );
    await _scan(tester, 'מצלמה דרומית');
    await _scan(tester, 'שער 1');
    await _scan(tester, 'שער ראשי');
    await _scan(tester, 'שער 2');
    await _scan(tester, 'שער אושרה');
    expect(_text(tester, 'patrol-count'), '6 מתוך 6 נקודות ביקורת');

    // ברקוד הסיום שומר מיד.
    await _scan(tester, 'end');
    expect(find.text('הסיור נרשם'), findsOneWidget);
    expect(find.byKey(const Key('patrol-bar')), findsNothing);
    expect(_inTask('patrol', find.text('בוצע')), findsOneWidget);
    expect(_inTask('patrol', find.text('סיור מתועד · 6/6')), findsOneWidget);

    // המשוב לכל סריקה (FR-52.2): לפני ההתחלה "שים לב", ההתחלה והנקודות
    // הצלחה, סריקה חוזרת הצלחה (Q-FB-1), ברקוד התחלה באמצע וסיום מוקדם
    // "שים לב", והסיום ששמר הצלחה.
    const ok = FeedbackKind.ok, notice = FeedbackKind.notice;
    expect(feedback.played, [
      notice, notice, ok, ok, ok, notice, notice, //
      ok, ok, ok, ok, ok, ok,
    ]);

    final patrol = backend.patrolsOnServer.values.single;
    final report = backend.reportsOnServer.entries.single;
    expect(patrol['status'], 'done');
    expect(patrol['reportId'], report.key);
    expect(report.value['type'], 'patrol');
    expect(report.value['note'], '');
    expect(report.value['patrolId'], backend.patrolsOnServer.keys.single);
    expect(backend.checksOnServer.values.single['itemId'], 'patrol');
  });

  testWidgets('the server does not answer: queued after 10 seconds', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _tap(tester, find.text("צ'ק ליסט"));
    await _start(tester, 'act-patrol');
    await _scanAll(tester);
    backend.serverReachable = false;
    await _scan(tester, 'end');
    await tester.pump(const Duration(seconds: 11));
    expect(find.text(patrolQueued), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('patrol-bar')), findsNothing);
    expect(backend.reportsOnServer, isEmpty);
    backend.serverReachable = true;
    await tester.pumpAndSettle();
    expect(backend.reportsOnServer, hasLength(1));
  });

  testWidgets('from the report tab: a missing point blocks saving; cancel', (
    tester,
  ) async {
    final feedback = RecordingScanFeedback();
    final backend = await _open(tester, feedback: feedback);
    await _tap(tester, find.text('דיווח'));
    await _tap(tester, find.byKey(const Key('type-patrol')));
    await _start(tester, 'panel-start');
    await _scan(tester, 'שער ראשי');
    await _scan(tester, 'שער 1');
    // קוד שלא של האתר (FR-44.7): דחייה (FR-52.2).
    await _scanRejected(tester, 'unknown', scanUnknown);
    expect(feedback.played.last, FeedbackKind.reject);

    // חזרה למעטפת: הפס הפעיל בכל לשונית, ו"להמשך" בטופס.
    await _tap(tester, find.byKey(const Key('patrol-back')));
    expect(find.byKey(const Key('patrol-bar')), findsOneWidget);
    expect(find.text('סיור פעיל · להמשך'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('patrol-bar')));
    expect(find.byKey(const Key('patrol-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('patrol-end')));
    expect(_text(tester, 'summary-count'), '2 מתוך 6');
    expect(
      _text(tester, 'summary-missing'),
      missingText(['שער אושרה', 'שער 2', 'שער 3', 'מצלמה דרומית']),
    );
    expect(
      _text(tester, 'summary-hint'),
      'סרקו את ברקוד הסיום כדי לשמור את הסיור.',
    );
    // גם מהסיכום, ברקוד הסיום לא שומר כשחסר.
    await _tap(tester, find.byKey(const Key('summary-scan')));
    await _tap(tester, find.byKey(const Key('fake-scan-end')));
    await _tap(tester, find.byKey(const Key('scanner-close')));
    expect(find.byKey(const Key('patrol-summary')), findsOneWidget);

    // ביטול בשתי לחיצות.
    await _tap(tester, find.byKey(const Key('summary-cancel')));
    expect(find.text('לחצו שוב כדי לבטל את הסיור'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('summary-cancel')));
    expect(find.text('הסיור בוטל ולא נרשם'), findsOneWidget);
    expect(find.byKey(const Key('patrol-bar')), findsNothing);
    expect(backend.patrolsOnServer.values.single['status'], 'cancelled');
    expect(backend.reportsOnServer, isEmpty);
  });

  testWidgets('its own task, then the first undone patrol task (FR-43.1)', (
    tester,
  ) async {
    final backend = await _open(tester);
    Future<void> finish() async {
      await _scanAll(tester);
      // ברקוד הסיום גם מהסיכום.
      await _tap(tester, find.byKey(const Key('patrol-end')));
      await _tap(tester, find.byKey(const Key('summary-scan')));
      await _tap(tester, find.byKey(const Key('fake-scan-end')));
      expect(find.text('הסיור נרשם'), findsOneWidget);
    }

    await _tap(tester, find.text("צ'ק ליסט"));
    await _start(tester, 'act-patrol-3');
    await finish();
    expect(backend.checksOnServer.values.single['itemId'], 'patrol-3');

    // מלשונית הדיווח אין משימה: הראשונה שלא בוצעה.
    await _tap(tester, find.text('דיווח'));
    await _tap(tester, find.byKey(const Key('type-patrol')));
    await _start(tester, 'panel-start');
    await finish();
    expect(backend.checksOnServer.values.map((c) => c['itemId']).toSet(), {
      'patrol-3',
      'patrol',
    });
    expect(backend.reportsOnServer, hasLength(2));
  });

  testWidgets('closing the camera before the start code starts nothing', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _tap(tester, find.text("צ'ק ליסט"));
    await _tap(tester, find.byKey(const Key('act-patrol')));
    await _tap(tester, find.byKey(const Key('scanner-close')));
    expect(find.byKey(const Key('patrol-bar')), findsNothing);
    expect(backend.patrolsOnServer, isEmpty);
  });

  testWidgets('from the report tab a patrol starts at any hour', (
    tester,
  ) async {
    final now = DateTime.now();
    await _open(tester, at: DateTime(now.year, now.month, now.day, 14));
    await _tap(tester, find.text('דיווח'));
    await _tap(tester, find.byKey(const Key('type-patrol')));
    await _start(tester, 'panel-start');
    expect(find.byKey(const Key('patrol-page')), findsOneWidget);
  });

  group('a patrol left open on the phone (FR-43.9)', () {
    testWidgets('"continue" opens it', (tester) async {
      final store = MemoryPatrolStore(
        _saved(start: _night().subtract(const Duration(minutes: 10))),
      );
      await _open(tester, store: store);
      expect(
        _text(tester, 'confirm-text'),
        'יש סיור פתוח מ-${fmtTime(_night().subtract(const Duration(minutes: 10)))}.',
      );
      await _tap(tester, find.byKey(const Key('confirm-ok')));
      expect(find.byKey(const Key('patrol-page')), findsOneWidget);
      expect(_text(tester, 'patrol-count'), '0 מתוך 6 נקודות ביקורת');
    });

    testWidgets('"end now" without all the points cancels it', (tester) async {
      final store = MemoryPatrolStore(
        _saved(start: _night().subtract(const Duration(minutes: 10))),
      );
      await _open(tester, store: store);
      await _tap(tester, find.byKey(const Key('confirm-cancel')));
      expect(find.text(autoEndCancelled), findsOneWidget);
      expect(find.byKey(const Key('patrol-bar')), findsNothing);
      expect(store.saved, isNull);
    });

    testWidgets('past the deadline it ends without asking', (tester) async {
      final store = MemoryPatrolStore(
        _saved(start: _night().subtract(const Duration(hours: 4))),
      );
      await _open(tester, store: store);
      expect(find.byKey(const Key('confirm-ok')), findsNothing);
      expect(find.text(autoEndCancelled), findsOneWidget);
      expect(store.saved, isNull);
    });

    testWidgets("another user's patrol is dropped", (tester) async {
      final store = MemoryPatrolStore(
        ActivePatrol(
          id: 'p2',
          guardUid: 'u-guard2',
          guardName: 'שומר שני',
          shift: '2026-11-04',
          start: _night(),
          route: false,
          expected: const [],
        ),
      );
      await _open(tester, store: store);
      expect(find.byKey(const Key('confirm-ok')), findsNothing);
      expect(store.saved, isNull);
    });
  });

  testWidgets('signing out ends the active patrol (FR-43.10)', (tester) async {
    final store = MemoryPatrolStore();
    final backend = await _open(tester, store: store);
    await _tap(tester, find.text("צ'ק ליסט"));
    await _start(tester, 'act-patrol');
    await _scan(tester, 'שער ראשי');
    await _tap(tester, find.byKey(const Key('patrol-back')));
    await _tap(tester, find.byKey(const Key('sign-out')));
    expect(store.saved, isNull);
    expect(backend.patrolsOnServer.values.single['status'], 'cancelled');
  });

  test('the saved patrol survives a JSON round trip', () {
    final p = _saved(
      start: DateTime(2026, 11, 4, 23, 5),
      scans: [
        PatrolScan(
          checkpointId: mockCheckpoints.first.id,
          name: mockCheckpoints.first.name,
          time: DateTime(2026, 11, 4, 23, 7),
        ),
      ],
    );
    final back = ActivePatrol.fromJson(
      jsonDecode(jsonEncode(p.toJson())) as Map<String, Object?>,
    );
    expect(back.id, p.id);
    expect(back.start, p.start);
    expect(back.itemId, 'patrol');
    expect(back.expected, p.expected);
    expect(back.scannedIds, [mockCheckpoints.first.id]);
    expect(back.scans.single.time, DateTime(2026, 11, 4, 23, 7));
    expect(back.missing, hasLength(5));
  });

  test('the file store writes, reads and clears', () async {
    final dir = await Directory.systemTemp.createTemp('patrol');
    addTearDown(() => dir.delete(recursive: true));
    final store = FilePatrolStore(() async => dir);
    expect(await store.load(), isNull);
    await store.save(_saved(start: DateTime(2026, 11, 4, 23)));
    expect((await store.load())!.id, 'p1');
    await store.clear();
    expect(await store.load(), isNull);
  });

  group('barcodes card and code screen (FR-44.14, FR-44.15)', () {
    const officer = '000000018';

    /// מצלמה שמדווחת על כל קוד שמבקשים, כדי לסרוק תוכן של מדבקה קיימת.
    Widget Function(ValueChanged<String>) camera(List<String> codes) =>
        (onCode) => Column(
          children: [
            for (final c in codes)
              TextButton(
                key: Key('cam-$c'),
                onPressed: () => onCode(c),
                child: Text(c),
              ),
          ],
        );

    Future<MockBackend> openCard(
      WidgetTester tester, {
      Set<MarkerKind> markers = const {MarkerKind.start, MarkerKind.end},
      List<String> codes = const [],
      List<Override> extra = const [],
      ScanFeedback? feedback,
    }) async {
      final backend = await _open(
        tester,
        id: officer,
        markers: markers,
        camera: camera(codes),
        extra: extra,
        feedback: feedback,
      );
      await _tap(tester, find.text("צ'ק ליסט"));
      return backend;
    }

    String statusOf(WidgetTester tester, String kind) =>
        tester.widget<AppTag>(find.byKey(Key('barcode-$kind-status'))).text;

    testWidgets('the card is for the officer only: two rows, with a status', (
      tester,
    ) async {
      await openCard(tester, markers: {MarkerKind.end});
      expect(find.text('ברקודי הסיור'), findsOneWidget);
      expect(find.text('ברקוד התחלה'), findsOneWidget);
      expect(find.text('ברקוד סיום'), findsOneWidget);
      expect(statusOf(tester, 'start'), 'חסר');
      expect(statusOf(tester, 'end'), 'רשום');
    });

    testWidgets('a guard does not see it', (tester) async {
      await _open(tester);
      await _tap(tester, find.text("צ'ק ליסט"));
      expect(find.byKey(const Key('barcodes-card')), findsNothing);
    });

    testWidgets('a row opens the code screen: the QR, the name, no checkpoint toggle', (
      tester,
    ) async {
      await openCard(tester);
      await _tap(tester, find.byKey(const Key('barcode-start')));
      expect(find.byKey(const Key('code-screen')), findsOneWidget);
      expect(_text(tester, 'code-title'), 'ברקוד התחלה');
      expect(find.byKey(const Key('code-qr')), findsOneWidget);
      expect(_text(tester, 'code-status'), 'ברקוד התחלה · קוד רשום');
      expect(find.byKey(const Key('checkpoint-toggle')), findsNothing);
    });

    testWidgets('sharing for print gives the saved code, without replacing it', (
      tester,
    ) async {
      final shared = <(String, String)>[];
      final backend = await openCard(
        tester,
        extra: [
          shareCodeProvider.overrideWithValue(
            (code, title) async => shared.add((code, title)),
          ),
        ],
      );
      await _tap(tester, find.byKey(const Key('barcode-start')));
      await _tap(tester, find.byKey(const Key('code-share')));
      expect(shared, [(mockMarkerCodes[MarkerKind.start]!, 'ברקוד התחלה')]);
      expect(
        backend.markerCodesOnServer[MarkerKind.start],
        mockMarkerCodes[MarkerKind.start],
      );
    });

    testWidgets('replacing the code takes two taps, then it is new', (
      tester,
    ) async {
      final backend = await openCard(tester);
      await _tap(tester, find.byKey(const Key('barcode-end')));
      await _tap(tester, find.byKey(const Key('code-replace')));
      expect(find.text('הקוד הנוכחי יפסיק לעבוד. להמשיך?'), findsOneWidget);
      expect(
        backend.markerCodesOnServer[MarkerKind.end],
        mockMarkerCodes[MarkerKind.end],
      );
      await _tap(tester, find.byKey(const Key('code-replace')));
      final now = backend.markerCodesOnServer[MarkerKind.end]!;
      expect(now, isNot(mockMarkerCodes[MarkerKind.end]));
      expect(isCheckpointCode(now), isTrue);
    });

    testWidgets('registering over an existing code asks first, then scans', (
      tester,
    ) async {
      const sticker = 'https://site.test/c/end';
      final backend = await openCard(tester, codes: [sticker]);
      await _tap(tester, find.byKey(const Key('barcode-end')));
      await _tap(tester, find.byKey(const Key('code-register')));
      expect(find.byKey(const Key('scanner')), findsNothing);
      expect(find.text('הקוד הנוכחי יפסיק לעבוד. להמשיך?'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('code-register')));
      expect(_text(tester, 'scanner-hint'), 'סרקו את המדבקה שבאתר');
      await _tap(tester, find.byKey(const Key('cam-$sticker')));
      expect(find.byKey(const Key('code-screen')), findsOneWidget);
      expect(find.text('הקוד נרשם: ברקוד סיום.'), findsOneWidget);
      expect(backend.markerCodesOnServer[MarkerKind.end], sticker);
      // והמדבקה שנרשמה היא מה שמזהה את הסיום: ה-hash של התוכן המלא.
      expect(
        backend.markersOnServer[MarkerKind.end]!['codeHash'],
        checkpointCodeHash(sticker),
      );
    });

    testWidgets('a code that belongs to a point or the other barcode is refused', (
      tester,
    ) async {
      const fresh = 'NG1:SiteStickerNew000001';
      final feedback = RecordingScanFeedback();
      final backend = await openCard(
        tester,
        feedback: feedback,
        codes: [
          mockCheckpointCodes['שער 2']!,
          mockMarkerCodes[MarkerKind.start]!,
          fresh,
        ],
      );
      await _tap(tester, find.byKey(const Key('barcode-end')));
      await _tap(tester, find.byKey(const Key('code-register')));
      await _tap(tester, find.byKey(const Key('code-register')));
      await _tap(tester, find.byKey(Key('cam-${mockCheckpointCodes['שער 2']}')));
      expect(find.text('הקוד הזה כבר רשום לשער 2.'), findsOneWidget);
      // המצלמה נשארת פתוחה, ושום דבר לא נכתב.
      expect(find.byKey(const Key('scanner')), findsOneWidget);
      await _tap(
        tester,
        find.byKey(Key('cam-${mockMarkerCodes[MarkerKind.start]}')),
      );
      expect(find.text('הקוד הזה כבר רשום לברקוד התחלה.'), findsOneWidget);
      expect(
        backend.markerCodesOnServer[MarkerKind.end],
        mockMarkerCodes[MarkerKind.end],
      );
      await _tap(tester, find.byKey(Key('cam-$fresh')));
      expect(backend.markerCodesOnServer[MarkerKind.end], fresh);
      // כפילות: דחייה; מדבקה חדשה: הצלחה (FR-52.2).
      expect(feedback.played, [
        FeedbackKind.reject,
        FeedbackKind.reject,
        FeedbackKind.ok,
      ]);
    });

    testWidgets('a missing barcode is registered in one tap, and the card says so', (
      tester,
    ) async {
      const sticker = '7';
      final backend = await openCard(
        tester,
        markers: {MarkerKind.end},
        codes: [sticker],
      );
      await _tap(tester, find.byKey(const Key('barcode-start')));
      expect(find.byKey(const Key('code-qr')), findsNothing);
      expect(_text(tester, 'code-status'), 'ברקוד התחלה · הקוד עוד לא נרשם');
      await _tap(tester, find.byKey(const Key('code-register')));
      expect(find.byKey(const Key('scanner')), findsOneWidget);
      await _tap(tester, find.byKey(const Key('cam-$sticker')));
      expect(find.byKey(const Key('code-qr')), findsOneWidget);
      expect(backend.markerCodesOnServer[MarkerKind.start], sticker);
      await _tap(tester, find.byKey(const Key('code-back')));
      expect(statusOf(tester, 'start'), 'רשום');
    });

    testWidgets('a missing barcode can be created with a new code', (
      tester,
    ) async {
      final backend = await openCard(tester, markers: {MarkerKind.end});
      await _tap(tester, find.byKey(const Key('barcode-start')));
      await _tap(tester, find.byKey(const Key('code-replace')));
      expect(isCheckpointCode(backend.markerCodesOnServer[MarkerKind.start]!), isTrue);
      expect(find.byKey(const Key('code-qr')), findsOneWidget);
    });

    testWidgets('without a registered start barcode a guard cannot start', (
      tester,
    ) async {
      final backend = await _open(tester, markers: {MarkerKind.end});
      await _tap(tester, find.text("צ'ק ליסט"));
      await _tap(tester, find.byKey(const Key('act-patrol')));
      expect(
        find.text('ברקוד ההתחלה של האתר עוד לא נרשם. פנו לקב"ט.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('scanner')), findsNothing);
      expect(backend.patrolsOnServer, isEmpty);
    });
  });
}
