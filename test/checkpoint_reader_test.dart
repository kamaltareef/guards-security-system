import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/features/checklist/checklist_data.dart';
import 'package:guards_security_system/features/patrol/checkpoint_reader.dart';
import 'package:guards_security_system/features/patrol/checkpoint_register.dart';
import 'package:guards_security_system/features/patrol/mock_checkpoints.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/patrol/patrol_data.dart';
import 'package:guards_security_system/features/patrol/patrol_scanner.dart';
import 'package:guards_security_system/features/patrol/qr_reader.dart';
import 'package:guards_security_system/features/patrol/scan_feedback.dart';

import 'app_harness.dart';

// תשתית NFC (FR-44.16, T3.1): מסך הסריקה, הסיור והרישום ב-S-23 מקבלים קוד רק
// דרך [CheckpointReader]. המימוש היחיד הוא QR; כאן גם מקור לבדיקה בלבד
// (`method: nfc`), כדי לראות שהחלפת המקור לא משנה את הסיור, ושה-`method` נשמר.

/// מקור לבדיקה: כפתור לכל קוד. לא מימוש NFC, רק מקור אחר של אותו ממשק.
class _TestReader implements CheckpointReader {
  _TestReader(this.codes);

  final List<String> codes;

  @override
  ScanMethod get method => ScanMethod.nfc;

  @override
  Widget controls(ValueChanged<CodeRead> onRead) => const SizedBox.shrink();

  @override
  Widget view(ValueChanged<CodeRead> onRead) => ListView(
    children: [
      for (final c in codes)
        TextButton(
          key: Key('read-$c'),
          onPressed: () => onRead(CodeRead(c, method)),
          child: Text(c),
        ),
    ],
  );
}

DateTime _night() {
  final now = DateTime.now();
  final day = now.hour < 12 ? now.subtract(const Duration(days: 1)) : now;
  return DateTime(day.year, day.month, day.day, 23);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<MockBackend> _open(
  WidgetTester tester, {
  required String id,
  required CheckpointReader reader,
  ScanFeedback? feedback,
}) async {
  final clock = _night();
  final backend = await pumpApp(
    tester,
    idNumber: id,
    clock: () => clock,
    feedback: feedback,
    overrides: [
      clockProvider.overrideWithValue(() => clock),
      checkpointReaderProvider.overrideWithValue(reader),
    ],
  );
  tester.view.physicalSize = const Size(375, 1400);
  await tester.pumpAndSettle();
  return backend;
}

/// מסך הסריקה לבד, מול [reader]. [onCode] מחזיר תוצאה (משוב הצלחה, והמסך
/// נסגר) או `null` (דחייה, והמסך נשאר). המשוב נרשם ב-[feedback].
Future<void> _pumpScanner(
  WidgetTester tester,
  CheckpointReader reader,
  Future<String?> Function(CodeRead read) onCode, {
  ScanFeedback? feedback,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        checkpointReaderProvider.overrideWithValue(reader),
        scanFeedbackProvider.overrideWithValue(
          feedback ?? RecordingScanFeedback(),
        ),
      ],
      child: MaterialApp(
        home: PatrolScanner<String>(
          hint: 'הסבר',
          onCode: (r) async {
            final v = await onCode(r);
            return v == null
                ? const ScanVerdict.stay(FeedbackKind.reject)
                : ScanVerdict(FeedbackKind.ok, v);
          },
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('CodeRead', () {
    test('equal by code and method', () {
      expect(
        const CodeRead('NG1:a', ScanMethod.qr),
        const CodeRead('NG1:a', ScanMethod.qr),
      );
      expect(
        const CodeRead('NG1:a', ScanMethod.qr),
        isNot(const CodeRead('NG1:a', ScanMethod.nfc)),
      );
    });
  });

  group('QrCheckpointReader', () {
    Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

    Widget camera(ValueChanged<String> onCode) => Center(
      child: TextButton(
        key: const Key('cam'),
        onPressed: () => onCode('https://site.test/sticker'),
        child: const Text('cam'),
      ),
    );

    test('is the reader in use, and reads QR', () {
      final container = ProviderContainer(
        overrides: [
          cameraViewProvider.overrideWithValue((_) => const SizedBox()),
        ],
      );
      addTearDown(container.dispose);
      final reader = container.read(checkpointReaderProvider);
      expect(reader, isA<QrCheckpointReader>());
      expect(reader.method, ScanMethod.qr);
    });

    testWidgets('a code from the camera comes out with method qr', (
      tester,
    ) async {
      final reads = <CodeRead>[];
      final reader = QrCheckpointReader(camera: camera, fakeCodes: false);
      await tester.pumpWidget(
        host(
          Stack(children: [reader.view(reads.add), reader.controls(reads.add)]),
        ),
      );
      expect(find.byKey(const Key('fake-scan-start')), findsNothing);
      await tester.tap(find.byKey(const Key('cam')));
      expect(reads, [
        const CodeRead('https://site.test/sticker', ScanMethod.qr),
      ]);
    });

    testWidgets('in a debug build: the fake codes of the mock site, as qr', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final reads = <CodeRead>[];
      final reader = QrCheckpointReader(camera: camera, fakeCodes: true);
      await tester.pumpWidget(
        host(
          Stack(children: [reader.view(reads.add), reader.controls(reads.add)]),
        ),
      );
      await tester.tap(find.byKey(const Key('fake-scan-start')));
      await tester.tap(find.byKey(const Key('fake-scan-שער 1')));
      await tester.tap(find.byKey(const Key('fake-scan-unknown')));
      expect(reads, [
        CodeRead(mockMarkerCodes[MarkerKind.start]!, ScanMethod.qr),
        CodeRead(mockCheckpointCodes['שער 1']!, ScanMethod.qr),
        const CodeRead('NG1:NotOurSite000000000', ScanMethod.qr),
      ]);
      // והמצלמה עדיין עובדת מתחת.
      await tester.tap(find.byKey(const Key('cam')));
      expect(reads, hasLength(4));
    });
  });

  group('the scanner screen reads only through the reader', () {
    testWidgets('the reader view is shown, and its reads reach onCode', (
      tester,
    ) async {
      final got = <CodeRead>[];
      await _pumpScanner(tester, _TestReader(['NG1:x']), (r) async {
        got.add(r);
        return null;
      });
      expect(find.byKey(const Key('scanner')), findsOneWidget);
      expect(find.byKey(const Key('fake-scan-start')), findsNothing);
      await tester.tap(find.byKey(const Key('read-NG1:x')));
      await tester.pump();
      expect(got, [const CodeRead('NG1:x', ScanMethod.nfc)]);
    });

    testWidgets('the same code again within two seconds is read once', (
      tester,
    ) async {
      var count = 0;
      await _pumpScanner(tester, _TestReader(['NG1:x', 'NG1:y']), (r) async {
        count++;
        return null;
      });
      await tester.tap(find.byKey(const Key('read-NG1:x')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('read-NG1:x')));
      await tester.pump();
      expect(count, 1);
      await tester.tap(find.byKey(const Key('read-NG1:y')));
      await tester.pump();
      expect(count, 2);
    });

    testWidgets('feedback: prepared on open, played once per checked read '
        '(FR-52.7, FR-52.8, FR-52.13)', (tester) async {
      final feedback = RecordingScanFeedback();
      await _pumpScanner(
        tester,
        _TestReader(['NG1:x', 'NG1:y']),
        (r) async => null,
        feedback: feedback,
      );
      expect(feedback.prepared, 1);
      expect(feedback.played, isEmpty);
      await tester.tap(find.byKey(const Key('read-NG1:x')));
      await tester.pump();
      // אותו קוד בתוך שתי שניות לא נבדק, ולכן גם לא מקבל משוב.
      await tester.tap(find.byKey(const Key('read-NG1:x')));
      await tester.pump();
      expect(feedback.played, [FeedbackKind.reject]);
      await tester.tap(find.byKey(const Key('read-NG1:y')));
      await tester.pump();
      expect(feedback.played, [FeedbackKind.reject, FeedbackKind.reject]);
    });

    testWidgets('a value from onCode closes the screen and is returned', (
      tester,
    ) async {
      String? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            checkpointReaderProvider.overrideWithValue(_TestReader(['NG1:x'])),
            scanFeedbackProvider.overrideWithValue(RecordingScanFeedback()),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                key: const Key('open'),
                onPressed: () async => result = await openScanner<String>(
                  context,
                  hint: 'הסבר',
                  onCode: (r) async => ScanVerdict(
                    FeedbackKind.ok,
                    '${r.method.value}:${r.code}',
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.byKey(const Key('open')));
      await _tap(tester, find.byKey(const Key('read-NG1:x')));
      expect(find.byKey(const Key('scanner')), findsNothing);
      expect(result, 'nfc:NG1:x');
    });
  });

  group('another reader, same patrol and registration', () {
    final all = [
      mockMarkerCodes[MarkerKind.start]!,
      ...mockCheckpointCodes.values,
      mockMarkerCodes[MarkerKind.end]!,
    ];

    testWidgets('a whole patrol: the scans are saved with its method, '
        'and every scan gets feedback (FR-52.13)', (tester) async {
      final feedback = RecordingScanFeedback();
      final backend = await _open(
        tester,
        id: '000000026',
        reader: _TestReader(all),
        feedback: feedback,
      );
      await _tap(tester, find.text("צ'ק ליסט"));
      await _tap(tester, find.byKey(const Key('act-patrol')));
      expect(
        tester.widget<Text>(find.byKey(const Key('scanner-hint'))).data,
        scanStartHint,
      );
      await _tap(tester, find.byKey(Key('read-${all.first}')));
      expect(find.byKey(const Key('patrol-page')), findsOneWidget);
      for (final code in mockCheckpointCodes.values) {
        await _tap(tester, find.byKey(const Key('patrol-scan')));
        await _tap(tester, find.byKey(Key('read-$code')));
      }
      await _tap(tester, find.byKey(const Key('patrol-scan')));
      await _tap(tester, find.byKey(Key('read-${all.last}')));
      expect(find.text('הסיור נרשם'), findsOneWidget);

      final patrol = backend.patrolsOnServer.values.single;
      expect(patrol['status'], 'done');
      final scans = patrol['scans'] as List;
      expect(scans, hasLength(mockCheckpointCodes.length));
      expect({for (final s in scans) (s as Map)['method']}, {'nfc'});
      // ההתחלה, כל הנקודות והסיום: הצלחה, בלי שינוי במקור.
      expect(feedback.played, List.filled(all.length, FeedbackKind.ok));
    });

    testWidgets('registering an existing sticker in S-23 (FR-44.14)', (
      tester,
    ) async {
      const sticker = 'https://site.test/c/end';
      final feedback = RecordingScanFeedback();
      final backend = await _open(
        tester,
        id: '000000018',
        reader: _TestReader([sticker]),
        feedback: feedback,
      );
      await _tap(tester, find.text("צ'ק ליסט"));
      await _tap(tester, find.byKey(const Key('barcode-end')));
      await _tap(tester, find.byKey(const Key('code-register')));
      await _tap(tester, find.byKey(const Key('code-register')));
      expect(
        tester.widget<Text>(find.byKey(const Key('scanner-hint'))).data,
        registerHint,
      );
      await _tap(tester, find.byKey(const Key('read-$sticker')));
      expect(find.text('הקוד נרשם: ברקוד סיום.'), findsOneWidget);
      expect(backend.markerCodesOnServer[MarkerKind.end], sticker);
      expect(feedback.played, [FeedbackKind.ok]);
    });
  });

  testWidgets('the scanner torch button is an icon, with a spoken label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var on = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: StatefulBuilder(
            builder: (context, setState) => ScannerTorchButton(
              on: on,
              onTap: () => setState(() => on = !on),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(Text), findsNothing);
    expect(find.bySemanticsLabel('הדלקת פנס'), findsOneWidget);

    await tester.tap(find.byType(ScannerTorchButton));
    await tester.pumpAndSettle();
    expect(on, isTrue);
    expect(find.bySemanticsLabel('כיבוי פנס'), findsOneWidget);
    semantics.dispose();
  });
}
