import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/format.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/features/checklist/shift.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:image/image.dart' as img;

import 'app_harness.dart';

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

Future<MockBackend> _open(WidgetTester tester) async {
  final backend = await pumpApp(tester, idNumber: '000000026');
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
}
