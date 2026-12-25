import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/features/checklist/shift.dart';
import 'package:guards_security_system/features/reports/correction_data.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:guards_security_system/features/reports/photos.dart';
import 'package:image/image.dart' as img;

import 'app_harness.dart';

// תיקון דיווח (FR-48) מהיומן: הכרטיס (S-16), הטופס (S-17) וההיסטוריה (S-18),
// מול השרת המדומה.

final _png = img.encodePng(img.Image(width: 4, height: 3));

class _FakePhotos implements PhotoSource {
  @override
  Future<Uint8List?> camera() async => _png;

  @override
  Future<List<Uint8List>> gallery(int limit) async => [_png];
}

Future<MockBackend> _open(WidgetTester tester, String idNumber) async {
  final backend = await pumpApp(
    tester,
    idNumber: idNumber,
    overrides: [
      photoSourceProvider.overrideWithValue(_FakePhotos()),
      compressPhotoProvider.overrideWithValue(
        (b) async => DraftPhoto(bytes: b, w: 4, h: 3),
      ),
    ],
  );
  await tester.tap(find.text('יומן משמרת'));
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// סגירה של [uid] בלילה [shift], עם תמונה אחת ו"דרוכה לבית 2".
ReportWrite _close(
  MockBackend b, {
  required String shift,
  String uid = 'u-guard',
  String name = 'שומר לדוגמה',
}) {
  final p = shift.split('-').map(int.parse).toList();
  final id = b.newReportId();
  final photo = photoPath(id, 0);
  b.seedPhoto(photo, uid, Uint8List.fromList(_png));
  final r = ReportWrite(
    id: id,
    type: ReportType.close,
    guardUid: uid,
    guardName: name,
    note: 'שער 3 נסגר.',
    alarm: true,
    alarmMode: AlarmMode.house2,
    photos: [ReportPhoto(path: photo, w: 4, h: 3)],
    shift: shift,
    clientTime: DateTime(p[0], p[1], p[2], 22, 41),
  );
  b.seedReport(r);
  return r;
}

/// בתוך הכרטיס בלבד (היומן מאחוריו מציג חלק מאותם טקסטים).
Finder _inCard(Finder f) =>
    find.descendant(of: find.byKey(const Key('report-card')), matching: f);

/// [f] מהשרת המדומה, שההשהיה שלו היא טיימר בזמן המדומה של הבדיקה.
Future<T> _server<T>(WidgetTester tester, Future<T> f) async {
  await tester.pumpAndSettle();
  return f;
}

/// הלילה [night] בלוח השבועי. ביום ראשון הלילה הקודם בשבוע הקודם, ואז קודם
/// עוברים לשבוע הקודם.
Future<void> _openNight(WidgetTester tester, String night) async {
  final f = find.byKey(Key('night-$night'));
  if (f.evaluate().isEmpty) {
    await _tap(tester, find.byKey(const Key('week-prev')));
  }
  await _tap(tester, f);
}

Future<void> _openCard(WidgetTester tester, ReportWrite r) =>
    _tap(tester, find.byKey(Key('entry-${r.id}')));

String _error(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('correction-error'))).data!;

Future<void> _save(WidgetTester tester) =>
    _tap(tester, find.byKey(const Key('correction-save')));

Future<void> _reason(WidgetTester tester, String text) async {
  final f = find.byKey(const Key('correction-reason'));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pumpAndSettle();
}

void main() {
  final tonight = shiftKey();

  testWidgets('US-COR-1: a guard fixes the alarm mode', (tester) async {
    final b = await _open(tester, '000000026');
    final r = _close(b, shift: tonight);
    await tester.pumpAndSettle();
    await _openCard(tester, r);
    expect(find.text('אפשר לתקן עד סוף המשמרת.'), findsOneWidget);
    expect(find.byKey(const Key('history')), findsNothing);

    await _tap(tester, find.byKey(const Key('correct')));
    expect(find.byKey(const Key('correction-form')), findsOneWidget);
    expect(find.text('הסוג, השעה והשם לא משתנים.'), findsOneWidget);
    expect(find.byKey(const Key('locked-photo-0')), findsOneWidget);
    expect(find.byKey(const Key('remove-photo-0')), findsNothing);

    await _save(tester);
    expect(_error(tester), 'לא שינית כלום.');

    await _tap(tester, find.byKey(const Key('alarm-full')));
    await _save(tester);
    expect(_error(tester), 'צריך לכתוב למה מתקנים.');
    expect(b.reportsOnServer[r.id]!['version'], isNull);

    await _reason(tester, 'סימנתי לא נכון');
    await _save(tester);
    expect(find.text('התיקון נשמר'), findsOneWidget);
    expect(find.byKey(const Key('correction-form')), findsNothing);

    // הכרטיס מתעדכן, עם "נערך".
    expect(find.text('דריכה מלאה'), findsOneWidget);
    expect(find.text('נערך'), findsWidgets);
    expect(b.reportsOnServer[r.id]!['version'], 2);
    expect(b.versionsOnServer(r.id).keys, [1]);

    await _tap(tester, find.byKey(const Key('history')));
    expect(find.text('גרסה 2 · הנוכחית'), findsOneWidget);
    expect(find.text('גרסה 1 · המקור'), findsOneWidget);
    expect(find.text('למה: סימנתי לא נכון'), findsOneWidget);
    expect(find.text('סוג דריכה:'), findsOneWidget);
    // כל ערך מבודד, כדי שהסדר לא יתהפך כשההערה באנגלית.
    expect(
      find.text(
        '\u2068דרוכה לבית 2\u2069 ← \u2068דריכה מלאה\u2069',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(
      find.text('אזעקה נדרכה: כן · דרוכה לבית 2 · תמונה אחת · "שער 3 נסגר."'),
      findsOneWidget,
    );
  });

  group('closing a started correction asks first', () {
    Future<void> openForm(WidgetTester tester) async {
      final b = await _open(tester, '000000026');
      final r = _close(b, shift: tonight);
      await tester.pumpAndSettle();
      await _openCard(tester, r);
      await _tap(tester, find.byKey(const Key('correct')));
    }

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    final form = find.byKey(const Key('correction-form'));
    const question = 'לסגור בלי לשמור? מה שכתבת בתיקון יימחק.';

    testWidgets('untouched: "back" closes without asking', (tester) async {
      await openForm(tester);
      await back(tester);
      expect(find.text(question), findsNothing);
      expect(form, findsNothing);
      expect(find.byKey(const Key('report-card')), findsOneWidget);
    });

    testWidgets('"back": keep editing, then close', (tester) async {
      await openForm(tester);
      await _reason(tester, 'סיבה');
      await back(tester);
      expect(find.text(question), findsOneWidget);

      await tester.tap(find.text('המשך עריכה'));
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
      expect(find.text('סיבה'), findsOneWidget);

      await back(tester);
      await tester.tap(find.text('סגירה'));
      await tester.pumpAndSettle();
      expect(form, findsNothing);
      expect(find.byKey(const Key('report-card')), findsOneWidget);
    });

    testWidgets('tapping outside asks too', (tester) async {
      await openForm(tester);
      await _tap(tester, find.byKey(const Key('alarm')));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text(question), findsOneWidget);
    });

    testWidgets('dragging down does not close it', (tester) async {
      await openForm(tester);
      await _reason(tester, 'סיבה');
      await tester.drag(find.text('תיקון דיווח'), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
    });

    testWidgets('"ביטול" and a successful save close without asking', (
      tester,
    ) async {
      await openForm(tester);
      await _reason(tester, 'סיבה');
      await _tap(tester, find.byKey(const Key('correction-cancel')));
      expect(find.text(question), findsNothing);
      expect(form, findsNothing);
    });
  });

  testWidgets('switching the alarm resets the mode', (tester) async {
    final b = await _open(tester, '000000026');
    final r = _close(b, shift: tonight);
    await tester.pumpAndSettle();
    await _openCard(tester, r);
    await _tap(tester, find.byKey(const Key('correct')));
    await _tap(tester, find.byKey(const Key('alarm')));
    await _tap(tester, find.byKey(const Key('alarm')));
    await _reason(tester, 'בדיקה');
    await _save(tester);
    expect(_error(tester), 'צריך לבחור איך האזעקה נדרכה.');
  });

  testWidgets('US-COR-2: adding a photo goes through the queue', (
    tester,
  ) async {
    final b = await _open(tester, '000000026');
    final r = _close(b, shift: tonight);
    await tester.pumpAndSettle();
    await _openCard(tester, r);
    await _tap(tester, find.byKey(const Key('correct')));
    await _tap(tester, find.byKey(const Key('add-photo')));
    await _tap(tester, find.byKey(const Key('photo-from-gallery')));
    expect(find.byKey(const Key('remove-photo-0')), findsOneWidget);
    await _reason(tester, 'שכחתי לצלם');
    await _save(tester);
    expect(find.text('התיקון נשמר'), findsOneWidget);

    final doc = b.reportsOnServer[r.id]!;
    expect(doc['photos'], hasLength(2));
    expect((doc['photos'] as List)[1], {
      'path': 'reportPhotos/${r.id}-2',
      'w': 4,
      'h': 3,
    });
    expect(b.photosOnServer, contains('${r.id}-2'));
    expect(find.byKey(const Key('card-photo-1')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('history')));
    expect(find.text('נוספה תמונה אחת'), findsOneWidget);
  });

  testWidgets('offline with a photo: waits in the queue, then sent', (
    tester,
  ) async {
    final b = await _open(tester, '000000026');
    final network = b.network as MockNetwork;
    final r = _close(b, shift: tonight);
    await tester.pumpAndSettle();
    await _openCard(tester, r);
    await _tap(tester, find.byKey(const Key('correct')));
    network.online = false;
    await _tap(tester, find.byKey(const Key('add-photo')));
    await _tap(tester, find.byKey(const Key('photo-from-camera')));
    await _reason(tester, 'שכחתי לצלם');
    await _save(tester);
    expect(find.text('אין קליטה. התיקון יישמר כשתחזור'), findsOneWidget);
    // המונה בכותרת, ובכרטיס "ממתין לשליחה" בלי "תיקון" (FR-48.15).
    expect(find.textContaining('· אין קליטה'), findsOneWidget);
    expect(_inCard(find.text('ממתין לשליחה')), findsOneWidget);
    expect(find.byKey(const Key('correct')), findsNothing);
    expect(find.text('אפשר לתקן אחרי שהדיווח נשלח.'), findsOneWidget);
    // תיקון בתור הוא לא דיווח נוסף ביומן.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(Key('entry-${r.id}')), findsOneWidget);
    expect(find.textContaining('דיווח אחד'), findsOneWidget);

    network.online = true;
    await tester.pumpAndSettle();
    expect(b.reportsOnServer[r.id]!['version'], 2);
    expect(find.textContaining('· אין קליטה'), findsNothing);
  });

  testWidgets('offline without photos: pending at once', (tester) async {
    final b = await _open(tester, '000000026');
    final network = b.network as MockNetwork;
    final r = _close(b, shift: tonight);
    await tester.pumpAndSettle();
    await _openCard(tester, r);
    await _tap(tester, find.byKey(const Key('correct')));
    network.online = false;
    await _tap(tester, find.byKey(const Key('alarm-house1')));
    await _reason(tester, 'טעות');
    await _save(tester);
    expect(find.text('אין קליטה. התיקון יישמר כשתחזור'), findsOneWidget);
    expect(_inCard(find.text('דרוכה לבית 1')), findsOneWidget);
    expect(_inCard(find.text('ממתין לשליחה')), findsOneWidget);

    network.online = true;
    await tester.pumpAndSettle();
    expect(find.text('ממתין לשליחה'), findsNothing);
    expect(b.reportsOnServer[r.id]!['alarmMode'], 'house1');
  });

  testWidgets('US-COR-3: a conflict does not overwrite', (tester) async {
    final b = await _open(tester, '000000026');
    final r = _close(b, shift: tonight);
    await tester.pumpAndSettle();
    await _openCard(tester, r);
    await _tap(tester, find.byKey(const Key('correct')));

    // בינתיים תיקון אחר נשמר (כאן מאותו חשבון, ישר מול השרת).
    final server = (await _server(tester, b.fetchReport(r.id)))!;
    await _server(
      tester,
      b.correctReport(
        CorrectionWrite.of(
          server,
          correctedContent(server, CorrectionDraft.of(server).withNote('קודם')),
          by: const Profile(
            uid: 'u-guard',
            name: 'שומר לדוגמה',
            role: Role.guard,
            active: true,
          ),
          reason: 'ראשון',
        ),
      ),
    );

    await _tap(tester, find.byKey(const Key('alarm-full')));
    await _reason(tester, 'שני');
    await _save(tester);
    expect(
      find.text('הדיווח עודכן בינתיים. פתחו אותו שוב ובדקו.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('correction-form')), findsNothing);
    final doc = b.reportsOnServer[r.id]!;
    expect(doc['note'], 'קודם');
    expect(doc['alarmMode'], 'house2');
  });

  testWidgets("another guard's report, and a past night", (tester) async {
    final b = await _open(tester, '000000026');
    final other = _close(b, shift: tonight, uid: 'u-2', name: 'אבי כהן');
    final old = _close(b, shift: addNights(tonight, -1));
    await tester.pumpAndSettle();

    await _openCard(tester, other);
    expect(find.byKey(const Key('correct')), findsNothing);
    expect(find.byKey(const Key('correct-hint')), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await _openNight(tester, addNights(tonight, -1));
    await _openCard(tester, old);
    expect(find.byKey(const Key('correct')), findsNothing);
    expect(
      find.text('אפשר לתקן רק עד סוף הלילה של הדיווח. לתיקון פנו לקב"ט.'),
      findsOneWidget,
    );
  });

  testWidgets('US-COR-3/4: an officer fixes an old report, the guard sees it', (
    tester,
  ) async {
    final b = await _open(tester, '000000018');
    final night = addNights(tonight, -1);
    final r = _close(b, shift: night);
    await tester.pumpAndSettle();
    await _openNight(tester, night);
    await _openCard(tester, r);
    expect(find.byKey(const Key('correct-hint')), findsNothing);
    await _tap(tester, find.byKey(const Key('correct')));
    await _tap(tester, find.byKey(const Key('alarm-full')));
    await _reason(tester, 'השומר ביקש');
    await _save(tester);
    expect(find.text('התיקון נשמר'), findsOneWidget);
    expect(b.reportsOnServer[r.id]!['editedByName'], 'קב"ט לדוגמה');

    // השומר רואה "נערך", את שם הקב"ט, את הסיבה ומה השתנה.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // התגית בשורה, ולא הצ'יפ "נערך" של הסינון (PRD-log-search).
    expect(
      find.descendant(
        of: find.byKey(Key('entry-${r.id}')),
        matching: find.text('נערך'),
      ),
      findsOneWidget,
    );
    await b.signOut();
    await _server(
      tester,
      b.signIn(idToEmail('000000026'), idToPassword('000000026')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('יומן משמרת'));
    await tester.pumpAndSettle();
    await _openNight(tester, night);
    await _openCard(tester, r);
    expect(find.textContaining('קב"ט לדוגמה,'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('history')));
    expect(find.text('למה: השומר ביקש'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('version-2')),
        matching: find.textContaining('קב"ט לדוגמה, '),
      ),
      findsOneWidget,
    );
  });
}
