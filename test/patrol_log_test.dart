import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/format.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/providers.dart';
import 'package:guards_security_system/features/checklist/checklist_data.dart';
import 'package:guards_security_system/features/patrol/patrol_controller.dart';
import 'package:guards_security_system/features/patrol/patrol_data.dart';
import 'package:guards_security_system/features/patrol/patrol_view.dart'
    show patrolQueued;

import 'app_harness.dart';

// הסיור ביומן, בלי מסלול (FR-43.12 – FR-43.14, US-TRK-8, שלב T1.4). סיור
// אמיתי דרך המסכים, ואחר כך היומן כשומר שסייר, כקב"ט וכשומר אחר.

const _guard = '000000026';
const _officer = '000000018';
const _otherGuard = '000000067';

/// 22:04 של הלילה הנוכחי. אחרי חצות הלילה התחיל אתמול.
DateTime _night() {
  final now = DateTime.now();
  final day = now.hour < 12 ? now.subtract(const Duration(days: 1)) : now;
  return DateTime(day.year, day.month, day.day, 22, 4);
}

late DateTime _clock;

Future<MockBackend> _open(
  WidgetTester tester, {
  List<Override> extra = const [],
}) async {
  _clock = _night();
  final backend = await pumpApp(
    tester,
    idNumber: _guard,
    clock: () => _clock,
    overrides: [clockProvider.overrideWithValue(() => _clock), ...extra],
  );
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

/// הסדר של הסריקות בסיור, והדקות מההתחלה של כל אחת.
const _order = {
  'שער 3': 1,
  'שער ראשי': 7,
  'מצלמה דרומית': 14,
  'שער 1': 20,
  'שער אושרה': 27,
  'שער 2': 35,
};

/// סיור שלם מהצ'ק ליסט: מתחיל ב-22:04, ונשמר בברקוד הסיום ב-22:41. עם
/// [offlineAtEnd] ברקוד הסיום נסרק בלי קליטה.
Future<void> _patrol(
  WidgetTester tester,
  MockBackend backend, {
  bool offlineAtEnd = false,
  VoidCallback? beforeEnd,
}) async {
  final start = _clock;
  await _tap(tester, find.text("צ'ק ליסט"));
  await _tap(tester, find.byKey(const Key('act-patrol')));
  await _tap(tester, find.byKey(const Key('fake-scan-start')));
  for (final e in _order.entries) {
    _clock = start.add(Duration(minutes: e.value));
    await _tap(tester, find.byKey(const Key('patrol-scan')));
    await _tap(tester, find.byKey(Key('fake-scan-${e.key}')));
  }
  _clock = start.add(const Duration(minutes: 37));
  if (offlineAtEnd) (backend.network as MockNetwork).online = false;
  beforeEnd?.call();
  await _tap(tester, find.byKey(const Key('patrol-scan')));
  await _tap(tester, find.byKey(const Key('fake-scan-end')));
}

Future<void> _switchTo(
  WidgetTester tester,
  MockBackend backend,
  String id,
) async {
  // ההשהיה של השרת המדומה היא טיימר, והוא מתקדם רק עם pump.
  final out = backend.signOut();
  await tester.pump(const Duration(milliseconds: 1));
  await out;
  await tester.pumpAndSettle();
  final signIn = backend.signIn(idToEmail(id), idToPassword(id));
  await tester.pump(const Duration(milliseconds: 1));
  await signIn;
  await tester.pumpAndSettle();
}

Future<void> _openLog(WidgetTester tester) =>
    _tap(tester, find.text('יומן משמרת'));

Future<void> _openPatrolCard(WidgetTester tester, MockBackend backend) => _tap(
  tester,
  find.byKey(Key('entry-${backend.reportsOnServer.keys.single}')),
);

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

/// שעות, משך, מספר הנקודות והסריקות לפי הסדר (S-22).
void _expectDetails(WidgetTester tester) {
  final start = _night();
  expect(_text(tester, 'patrol-hours'), ltr('22:04–22:41'));
  expect(_text(tester, 'patrol-duration'), '37 דקות');
  expect(_text(tester, 'patrol-points'), '6 נקודות');
  final names = _order.keys.toList();
  for (var i = 0; i < names.length; i++) {
    final row = find.byKey(Key('patrol-scan-$i'));
    expect(
      find.descendant(of: row, matching: find.text(names[i])),
      findsOneWidget,
    );
    final t = start.add(Duration(minutes: _order[names[i]]!));
    expect(
      find.descendant(of: row, matching: find.text(fmtTime(t))),
      findsOneWidget,
    );
  }
  expect(find.byKey(Key('patrol-scan-${names.length}')), findsNothing);
}

void main() {
  group('texts', () {
    test('points', () {
      expect(pointsText(6), '6 נקודות');
      expect(pointsText(1), 'נקודה אחת');
      expect(pointsText(0), '0 נקודות');
    });

    test('duration', () {
      expect(patrolDurationText(const Duration(seconds: 40)), 'פחות מדקה');
      expect(patrolDurationText(const Duration(seconds: 70)), 'דקה אחת');
      expect(patrolDurationText(const Duration(minutes: 37)), '37 דקות');
      expect(patrolDurationText(const Duration(minutes: 59)), '59 דקות');
      expect(patrolDurationText(const Duration(minutes: 60)), '1:00 שעות');
      expect(patrolDurationText(const Duration(minutes: 72)), '1:12 שעות');
      expect(patrolDurationText(const Duration(minutes: -3)), 'פחות מדקה');
    });
  });

  testWidgets('the guard who patrolled: the tag, and the card with the scans', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _patrol(tester, backend);
    expect(find.text('הסיור נרשם'), findsOneWidget);

    await _openLog(tester);
    final id = backend.reportsOnServer.keys.single;
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(Key('patrol-points-$id')),
              matching: find.byType(Text),
            ),
          )
          .data,
      '6 נקודות',
    );
    await _openPatrolCard(tester, backend);
    _expectDetails(tester);
    expect(find.byKey(const Key('patrol-scans-hidden')), findsNothing);
  });

  testWidgets('the officer sees the same card (US-TRK-8)', (tester) async {
    final backend = await _open(tester);
    await _patrol(tester, backend);
    await _switchTo(tester, backend, _officer);
    await _openLog(tester);
    final id = backend.reportsOnServer.keys.single;
    expect(find.byKey(Key('patrol-points-$id')), findsOneWidget);
    await _openPatrolCard(tester, backend);
    _expectDetails(tester);
  });

  testWidgets('another guard: the report, without the scans or a tag', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _patrol(tester, backend);
    await _switchTo(tester, backend, _otherGuard);
    await _openLog(tester);
    final id = backend.reportsOnServer.keys.single;
    expect(find.byKey(Key('entry-$id')), findsOneWidget);
    expect(find.byKey(Key('patrol-points-$id')), findsNothing);
    await _openPatrolCard(tester, backend);
    expect(find.text(scansHidden), findsOneWidget);
    expect(find.byKey(const Key('patrol-details')), findsNothing);
    // והשרת לא נותן לו לקרוא את הסיור.
    await expectLater(
      backend.watchPatrol(backend.patrolsOnServer.keys.single).first,
      throwsA(anything),
    );
  });

  testWidgets(
    'saved without reception: pending, with the scans from the phone',
    (tester) async {
      final backend = await _open(tester);
      await _patrol(tester, backend, offlineAtEnd: true);
      expect(find.text(patrolQueued), findsOneWidget);

      await _openLog(tester);
      expect(find.text('ממתין לשליחה'), findsOneWidget);
      expect(find.text('6 נקודות'), findsOneWidget);
      await _tap(tester, find.text('ממתין לשליחה'));
      _expectDetails(tester);

      (backend.network as MockNetwork).online = true;
      await tester.pumpAndSettle();
      expect(backend.patrolsOnServer.values.single['status'], 'done');
    },
  );

  testWidgets('a load that failed says so, and a tap tries again', (
    tester,
  ) async {
    var failing = false;
    final backend = await _open(
      tester,
      extra: [
        patrolProvider.overrideWith(
          (ref, id) => failing
              // `Error` ולא `Exception`: Riverpod לא מנסה שוב לבד.
              ? Stream.error(StateError('x'))
              : ref.watch(patrolRepositoryProvider).watchPatrol(id),
        ),
      ],
    );
    // הטעינה הראשונה של הסיור נכשלת (אחרי שנשמר, Riverpod שומר את הערך הקודם).
    await _patrol(tester, backend, beforeEnd: () => failing = true);
    await _openLog(tester);
    final id = backend.reportsOnServer.keys.single;
    expect(find.byKey(Key('patrol-points-$id')), findsNothing);
    await _openPatrolCard(tester, backend);
    expect(find.text(scansFailed), findsOneWidget);

    failing = false;
    await _tap(tester, find.byKey(const Key('patrol-scans-retry')));
    expect(find.text(scansFailed), findsNothing);
    _expectDetails(tester);
  });
}
