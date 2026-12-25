import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/format.dart';
import 'package:guards_security_system/core/theme/app_theme.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/features/checklist/shift.dart';
import 'package:guards_security_system/features/log/log_data.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:image/image.dart' as img;

import 'app_harness.dart';
import 'real_font.dart';

// היומן מול השרת המדומה, כשומר לדוגמה (`u-guard`).

final _png = Uint8List.fromList(img.encodePng(img.Image(width: 4, height: 3)));
var _ids = 0;

/// דיווח בלילה [shift], בשעה [hour] של תחילת הלילה (21–23).
ReportWrite _report({
  required String shift,
  String uid = 'u-guard',
  String name = 'שומר לדוגמה',
  ReportType type = ReportType.patrol,
  int hour = 22,
  int minute = 0,
  String note = '',
  bool? alarm,
  AlarmMode? alarmMode,
  List<ReportPhoto> photos = const [],
}) {
  final p = shift.split('-').map(int.parse).toList();
  final id = 'r${(_ids++).toString().padLeft(19, '0')}';
  return ReportWrite(
    id: id,
    type: type,
    guardUid: uid,
    guardName: name,
    note: note,
    alarm: alarm,
    alarmMode: alarmMode,
    photos: photos,
    shift: shift,
    clientTime: DateTime(p[0], p[1], p[2], hour, minute),
  );
}

Future<MockBackend> _open(
  WidgetTester tester, {
  List<Override> overrides = const [],
}) async {
  final backend = await pumpApp(
    tester,
    idNumber: '000000026',
    overrides: overrides,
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

void main() {
  useRealFont();
  final tonight = shiftKey();

  testWidgets('an empty night, and the week navigation', (tester) async {
    await _open(tester);
    expect(
      find.text('עדיין אין דיווחים הלילה. דיווח חדש נשלח מהלשונית "דיווח".'),
      findsOneWidget,
    );
    final day = tester.widget<Text>(find.byKey(const Key('log-day'))).data!;
    expect(day, 'הלילה, ${ltr(shiftDates(tonight))} · אין דיווחים');

    // "השבוע הבא" כבוי בשבוע הנוכחי.
    await _tap(tester, find.byKey(const Key('week-next')));
    expect(find.byKey(Key('night-$tonight')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('week-prev')));
    expect(find.byKey(Key('night-$tonight')), findsNothing);
    expect(find.text('אין דיווחים בלילה הזה.'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('week-next')));
    expect(find.byKey(Key('night-$tonight')), findsOneWidget);
  });

  testWidgets('entries, tags, and the type and guard filters', (tester) async {
    final backend = await _open(tester);
    backend
      ..seedReport(
        _report(
          shift: tonight,
          type: ReportType.close,
          hour: 21,
          alarm: true,
          alarmMode: AlarmMode.house2,
          note: 'הכול סגור',
          photos: const [ReportPhoto(path: 'reportPhotos/x-1', w: 4, h: 3)],
        ),
      )
      ..seedReport(
        _report(shift: tonight, uid: 'u-2', name: 'אבי כהן', hour: 23),
      );
    await tester.pumpAndSettle();

    expect(find.textContaining('· 2 דיווחים'), findsOneWidget);
    expect(find.text('אני'), findsOneWidget);
    expect(find.text('אבי כהן'), findsWidgets);
    expect(find.text('תמונה אחת'), findsOneWidget);
    expect(find.text('אזעקה נדרכה · דרוכה לבית 2'), findsOneWidget);
    expect(find.text('21:00'), findsOneWidget);
    // מהחדש לישן.
    final y23 = tester.getTopLeft(find.text('23:00')).dy;
    final y21 = tester.getTopLeft(find.text('21:00')).dy;
    expect(y23, lessThan(y21));

    await _tap(tester, find.byKey(const Key('type-filter-close')));
    expect(find.text('23:00'), findsNothing);
    await _tap(tester, find.byKey(const Key('type-filter-incident')));
    expect(find.text('אין דיווחים שמתאימים לסינון.'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('type-all')));

    await _tap(tester, find.byKey(const Key('guard-u-2')));
    expect(find.text('21:00'), findsNothing);
    expect(find.text('23:00'), findsOneWidget);
  });

  testWidgets('a guard filter falls back on a one-guard night (bug 4)', (
    tester,
  ) async {
    final backend = await _open(tester);
    final lastWeek = addNights(tonight, -7);
    backend
      ..seedReport(_report(shift: tonight))
      ..seedReport(_report(shift: tonight, uid: 'u-2', name: 'אבי כהן'))
      ..seedReport(_report(shift: lastWeek, hour: 21, minute: 30));
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const Key('guard-u-2')));
    await _tap(tester, find.byKey(const Key('week-prev')));
    expect(find.byKey(const Key('guard-all')), findsNothing);
    expect(find.text('21:30'), findsOneWidget);
  });

  testWidgets('the card, the enlarged photo, and back', (tester) async {
    final backend = await _open(tester);
    final r = _report(
      shift: tonight,
      type: ReportType.close,
      alarm: false,
      note: 'כל השערים נסגרו',
      photos: const [ReportPhoto(path: 'reportPhotos/p-1', w: 4, h: 3)],
    );
    backend
      ..seedPhoto('reportPhotos/p-1', 'u-guard', _png)
      ..seedReport(r);
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(Key('entry-${r.id}')));
    expect(find.byKey(const Key('report-card')), findsOneWidget);
    expect(
      find.text('שומר לדוגמה, ${fmtDate(r.clientTime)} בשעה 22:00'),
      findsOneWidget,
    );
    expect(find.text('לא סומן'), findsOneWidget);
    expect(find.text('סוג דריכה'), findsNothing);

    await _tap(tester, find.byKey(const Key('photo-open-0')));
    expect(find.byKey(const Key('photo-viewer')), findsOneWidget);

    // "חזרה" סוגרת רק את התמונה (פער 23).
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('photo-viewer')), findsNothing);
    expect(find.byKey(const Key('report-card')), findsOneWidget);

    // לחיצה על התמונה עצמה סוגרת אותה.
    await _tap(tester, find.byKey(const Key('photo-open-0')));
    await _tap(tester, find.byKey(const Key('photo-viewer')));
    expect(find.byKey(const Key('photo-viewer')), findsNothing);
  });

  testWidgets('a photo that failed to load can be retried (gap 24)', (
    tester,
  ) async {
    final backend = await _open(tester);
    final r = _report(
      shift: tonight,
      type: ReportType.incident,
      note: 'x',
      photos: const [ReportPhoto(path: 'reportPhotos/m-1', w: 4, h: 3)],
    );
    backend.seedReport(r);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(Key('entry-${r.id}')));
    expect(find.byKey(const Key('photo-retry-0')), findsOneWidget);

    backend.seedPhoto('reportPhotos/m-1', 'u-guard', _png);
    await _tap(tester, find.byKey(const Key('photo-retry-0')));
    expect(find.byKey(const Key('photo-open-0')), findsOneWidget);
  });

  testWidgets('a report pending without reception is marked', (tester) async {
    final backend = await _open(tester);
    // דיווח סיור בלי קליטה: Firestore מחזיק אותו, והוא ביומן כ"ממתין לשליחה".
    final network = backend.network;
    (network as dynamic).online = false;
    final write = backend.commitReport(_report(shift: tonight));
    write.ignore();
    await tester.pumpAndSettle();
    expect(find.text('ממתין לשליחה'), findsOneWidget);

    (network as dynamic).online = true;
    await tester.pumpAndSettle();
    expect(find.text('ממתין לשליחה'), findsNothing);
  });

  testWidgets('while loading: "טוען…", without a count', (tester) async {
    final never = StreamController<List<Report>>();
    addTearDown(never.close);
    await _open(
      tester,
      overrides: [weekReportsProvider.overrideWith((ref, _) => never.stream)],
    );
    expect(find.text('טוען…'), findsOneWidget);
    final day = tester.widget<Text>(find.byKey(const Key('log-day'))).data!;
    expect(day, isNot(contains('·')));
    expect(find.textContaining('עדיין אין דיווחים'), findsNothing);
  });

  testWidgets('a load error shows the message', (tester) async {
    // `Error` ולא `Exception`: Riverpod לא מנסה שוב, ולא נשאר טיימר.
    await _open(
      tester,
      overrides: [
        weekReportsProvider.overrideWith(
          (ref, _) => Stream.error(StateError('x')),
        ),
      ],
    );
    expect(find.text('לא הצלחנו לטעון את היומן.'), findsOneWidget);
    expect(find.textContaining('עדיין אין דיווחים'), findsNothing);
  });

  testWidgets('dark mode: the log, the card and the photo', (tester) async {
    themeMode.value = ThemeMode.dark; // pumpApp מחזיר ל-system בסוף
    final backend = await _open(tester);
    expect(
      Theme.of(tester.element(find.byKey(const Key('log-view')))).brightness,
      Brightness.dark,
    );
    final r = _report(
      shift: tonight,
      type: ReportType.close,
      alarm: true,
      alarmMode: AlarmMode.house2,
      note: 'הכול סגור',
      photos: const [ReportPhoto(path: 'reportPhotos/d-1', w: 4, h: 3)],
    );
    backend
      ..seedPhoto('reportPhotos/d-1', 'u-guard', _png)
      ..seedReport(r);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(Key('entry-${r.id}')));
    await _tap(tester, find.byKey(const Key('photo-open-0')));
    expect(find.byKey(const Key('photo-viewer')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a narrow screen and a double font: nothing overflows', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final backend = await _open(tester);
    tester.view.physicalSize = const Size(320, 640);
    final long = _report(
      shift: tonight,
      type: ReportType.close,
      uid: 'u-2',
      name: 'אלכסנדרה בן־שמעון־רוזנבלום',
      alarm: true,
      alarmMode: AlarmMode.house2,
      note: 'הערה ארוכה מאוד ' * 20,
      photos: const [ReportPhoto(path: 'reportPhotos/n-1', w: 4, h: 3)],
    );
    backend
      ..seedPhoto('reportPhotos/n-1', 'u-2', _png)
      ..seedReport(_report(shift: tonight, hour: 21))
      ..seedReport(long);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // התאריך בלוח השבועי בשורה אחת: לא יותר מפי שניים מגובה אות היום.
    final night = find.byKey(Key('night-$tonight'));
    final label = nightLabel(tonight);
    final dayH = tester
        .getSize(find.descendant(of: night, matching: find.text(label.day)))
        .height;
    final dateH = tester
        .getSize(find.descendant(of: night, matching: find.text(label.date)))
        .height;
    expect(dateH, lessThan(dayH * 2));
    await _tap(tester, find.byKey(Key('guard-${long.guardUid}')));
    await _tap(tester, find.byKey(Key('entry-${long.id}')));
    expect(find.byKey(const Key('report-card')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a night with 50 reports, and empty nights', (tester) async {
    final backend = await _open(tester);
    final reports = [
      for (var i = 0; i < 50; i++)
        _report(shift: tonight, hour: 21 + i ~/ 20, minute: i % 20 * 3),
    ];
    reports.forEach(backend.seedReport);
    await tester.pumpAndSettle();

    final day = tester.widget<Text>(find.byKey(const Key('log-day'))).data!;
    expect(day, endsWith('· 50 דיווחים'));
    expect(
      find.descendant(
        of: find.byKey(Key('night-$tonight')),
        matching: find.text('50'),
      ),
      findsOneWidget,
    );
    final entries = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('entry-'),
    );
    expect(entries, findsNWidgets(50));
    // הישן ביותר אחרון, ואפשר לגלול אליו.
    await _tap(tester, find.byKey(Key('entry-${reports.first.id}')));
    expect(find.byKey(const Key('report-card')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // בשבוע הקודם כל הלילות עברו, ובלי דיווחים: "–" בכל אחד.
    await _tap(tester, find.byKey(const Key('week-prev')));
    expect(find.text('–'), findsNWidgets(7));
  });

  testWidgets('an incident without photos or alarm: only its rows', (
    tester,
  ) async {
    final backend = await _open(tester);
    final r = _report(
      shift: tonight,
      type: ReportType.incident,
      note: 'רכב חשוד ליד שער 2',
    );
    backend.seedReport(r);
    await tester.pumpAndSettle();
    expect(find.text('אני'), findsOneWidget);
    // בשורה אין תגית תמונות (הצ'יפ "יש תמונות" של הסינון לא בשורה).
    expect(
      find.descendant(
        of: find.byKey(Key('entry-${r.id}')),
        matching: find.textContaining('תמונ'),
      ),
      findsNothing,
    );

    await _tap(tester, find.byKey(Key('entry-${r.id}')));
    expect(find.byKey(const Key('report-card')), findsOneWidget);
    expect(find.text('רכב חשוד ליד שער 2'), findsWidgets);
    expect(find.byKey(const Key('card-photo-0')), findsNothing);
    expect(find.text('לא סומן'), findsNothing);
    expect(find.text('סוג דריכה'), findsNothing);
    expect(find.byKey(const Key('card-edited')), findsNothing);
    expect(find.byKey(const Key('history')), findsNothing);
  });

  testWidgets('future nights cannot be chosen', (tester) async {
    await _open(tester);
    final nights = weekNights(weekStart(tonight));
    final future = nights.where((k) => k.compareTo(tonight) > 0);
    for (final k in future) {
      await _tap(tester, find.byKey(Key('night-$k')));
      expect(
        tester.widget<Text>(find.byKey(const Key('log-day'))).data,
        startsWith('הלילה'),
      );
    }
  });

  // PRD-log-search (FR-50).
  group('search and filters', () {
    String lastWeek(int i) => addNights(weekStart(tonight), i - 7);

    Finder inEntry(String id, Finder f) =>
        find.descendant(of: find.byKey(Key('entry-$id')), matching: f);

    testWidgets('searches the whole week, grouped by night', (tester) async {
      final backend = await _open(tester);
      final a = _report(shift: lastWeek(1), note: 'השער המזרחי נתקע');
      final b = _report(
        shift: lastWeek(4),
        type: ReportType.problem,
        note: 'סיור רגיל בכל המתחם, הכול תקין חוץ מהשער המזרחי',
      );
      final c = _report(shift: lastWeek(4), hour: 23, note: 'תאורה בחניה');
      backend
        ..seedReport(a)
        ..seedReport(b)
        ..seedReport(c);
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const Key('week-prev')));

      await tester.enterText(find.byKey(const Key('log-search')), 'מזרחי שער');
      await tester.pumpAndSettle();
      expect(find.textContaining('2 תוצאות בשבוע'), findsOneWidget);
      expect(find.byKey(Key('group-${lastWeek(4)}')), findsOneWidget);
      expect(find.byKey(Key('group-${lastWeek(1)}')), findsOneWidget);
      expect(find.byKey(Key('entry-${a.id}')), findsOneWidget);
      expect(find.byKey(Key('entry-${b.id}')), findsOneWidget);
      expect(find.byKey(Key('entry-${c.id}')), findsNothing);
      // הלוח: מספר ההתאמות בכל לילה.
      expect(
        find.descendant(
          of: find.byKey(Key('night-${lastWeek(4)}')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      // השורה של b מתחילה ב"…" ומדגישה את ההתאמה.
      final line = tester.widget<RichText>(
        find.descendant(
          of: inEntry(b.id, find.byKey(const Key('note-match'))),
          matching: find.byType(RichText),
        ),
      );
      final text = line.text.toPlainText();
      expect(text.startsWith('…'), isTrue);
      expect(text, contains('השער המזרחי'));

      // השבוע הבא: אותו חיפוש, בלי תוצאות.
      await _tap(tester, find.byKey(const Key('week-next')));
      expect(find.textContaining('אין תוצאות בשבוע'), findsOneWidget);
      expect(
        find.text('לא נמצאו דיווחים שמתאימים לחיפוש בשבוע הזה.'),
        findsOneWidget,
      );
      expect(find.text('אפשר לחפש גם בשבוע הקודם.'), findsOneWidget);

      // "✕" מנקה ומחזיר את היומן הרגיל.
      await _tap(tester, find.byKey(const Key('week-prev')));
      await _tap(tester, find.byKey(const Key('log-search-clear')));
      expect(find.textContaining('תוצאות'), findsNothing);
      expect(find.byKey(const Key('log-search-clear')), findsNothing);
      expect(find.byKey(Key('entry-${c.id}')), findsNothing);
    });

    testWidgets('"יש תמונות" and "נערך" do not change the counts', (
      tester,
    ) async {
      final backend = await _open(tester);
      final withPhoto = _report(
        shift: tonight,
        type: ReportType.incident,
        photos: const [ReportPhoto(path: 'reportPhotos/x-1', w: 4, h: 3)],
      );
      final plain = _report(shift: tonight, hour: 23);
      backend
        ..seedReport(withPhoto)
        ..seedReport(plain);
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const Key('flag-photos')));
      expect(find.byKey(Key('entry-${withPhoto.id}')), findsOneWidget);
      expect(find.byKey(Key('entry-${plain.id}')), findsNothing);
      expect(find.textContaining('· 2 דיווחים'), findsOneWidget);

      await _tap(tester, find.byKey(const Key('flag-edited')));
      expect(find.text('אין דיווחים שמתאימים לסינון.'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('log-clear')));
      expect(find.byKey(Key('entry-${withPhoto.id}')), findsOneWidget);
      expect(find.byKey(Key('entry-${plain.id}')), findsOneWidget);
    });

    testWidgets('no results with a filter: clear everything', (tester) async {
      final backend = await _open(tester);
      final r = _report(shift: tonight, note: 'המצלמה DVR-2 לא מקליטה');
      backend.seedReport(r);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('log-search')), 'dvr');
      await tester.pumpAndSettle();
      expect(find.byKey(Key('entry-${r.id}')), findsOneWidget);

      await _tap(tester, find.byKey(const Key('flag-photos')));
      expect(
        find.text('לא נמצאו דיווחים שמתאימים לחיפוש ולסינון בשבוע הזה.'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const Key('log-clear')));
      final field = tester.widget<TextField>(
        find.byKey(const Key('log-search')),
      );
      expect(field.controller!.text, '');
      expect(find.byKey(Key('entry-${r.id}')), findsOneWidget);
    });
  });
}
