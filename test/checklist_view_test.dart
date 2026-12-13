import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/format.dart';
import 'package:guards_security_system/core/theme/app_theme.dart';
import 'package:guards_security_system/core/widgets/controls.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/features/checklist/checklist_data.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/checklist/shift.dart';
import 'package:guards_security_system/features/checklist/template_editor.dart';
import 'package:guards_security_system/features/patrol/patrol_data.dart';
import 'package:guards_security_system/features/reports/report_data.dart';

import 'app_harness.dart';
import 'real_font.dart';

const _guardId = '000000026';
const _officerId = '000000018';

const _plain = ChecklistItem(
  id: 'fence',
  title: 'בדיקת גדר',
  time: '23:00',
  link: null,
);

/// השעון של האפליקציה, שאפשר להזיז בבדיקה (פער 27).
DateTime _clock = DateTime.now();

Future<MockBackend> _open(
  WidgetTester tester,
  String id, {
  DateTime? at,
  List<Override> overrides = const [],
}) async {
  _clock = at ?? DateTime.now();
  final backend = await pumpApp(
    tester,
    idNumber: id,
    overrides: [clockProvider.overrideWithValue(() => _clock), ...overrides],
  );
  await tester.tap(find.text("צ'ק ליסט"));
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// כמו אנדרואיד 14 ומעלה בגופן ×1.5: גופן קטן גדל ×1.5, וגופן גדול כמעט לא.
class _AndroidLikeScaler extends TextScaler {
  const _AndroidLikeScaler();

  @override
  double scale(double fontSize) =>
      fontSize <= 20 ? fontSize * 1.5 : 30 + (fontSize - 20) * 0.1;

  @override
  double get textScaleFactor => 1.5;

  @override
  bool operator ==(Object other) => other is _AndroidLikeScaler;

  @override
  int get hashCode => 0;
}

String _lead(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('checklist-lead'))).data!;

Finder _inTask(String id, Finder f) =>
    find.descendant(of: find.byKey(Key('task-$id')), matching: f);

void main() {
  useRealFont();

  testWidgets('an empty list: "אין משימות ברשימה."', (tester) async {
    final backend = await _open(tester, _guardId);
    backend.setTemplate(const ChecklistTemplate([]));
    await tester.pumpAndSettle();
    expect(find.text('אין משימות ברשימה.'), findsOneWidget);
    expect(_lead(tester), endsWith('בוצעו 0 מתוך 0.'));
  });

  testWidgets('while loading: only the list is "טוען…" (gap 26)', (
    tester,
  ) async {
    final never = StreamController<ChecklistTemplate>();
    addTearDown(never.close);
    await _open(
      tester,
      _officerId,
      overrides: [templateProvider.overrideWith((ref) => never.stream)],
    );
    expect(find.text('טוען…'), findsOneWidget);
    expect(_lead(tester), isNot(contains('בוצעו')));
    // הכותרת וכפתורי הלילה נשארים, ו"עריכת רשימה" מחכה לרשימה.
    expect(find.byKey(const Key('night-prev')), findsOneWidget);
    expect(find.byKey(const Key('edit-template')), findsNothing);

    never.add(const ChecklistTemplate([_plain]));
    await tester.pumpAndSettle();
    expect(find.text('טוען…'), findsNothing);
    expect(_lead(tester), endsWith('בוצעו 0 מתוך 1.'));
    expect(find.byKey(const Key('edit-template')), findsOneWidget);
  });

  testWidgets('dark mode, a narrow screen and a double font', (tester) async {
    themeMode.value = ThemeMode.dark; // pumpApp מחזיר ל-system בסוף
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, _officerId);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byKey(const Key('checklist-view'))))
          .brightness,
      Brightness.dark,
    );
    expect(tester.takeException(), isNull);
    await _tap(tester, find.byKey(const Key('edit-template')));
    expect(find.byKey(const Key('template-editor')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all tasks done: "בוצעו 2 מתוך 2."', (tester) async {
    final backend = await _open(tester, _guardId);
    backend.setTemplate(
      const ChecklistTemplate([
        _plain,
        ChecklistItem(id: 'lights', title: 'כיבוי אורות', time: '', link: null),
      ]),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('act-fence')));
    await _tap(tester, find.byKey(const Key('act-lights')));
    expect(_lead(tester), endsWith('בוצעו 2 מתוך 2.'));
    expect(_inTask('fence', find.text('בוצע')), findsOneWidget);
    expect(_inTask('lights', find.text('בוצע')), findsOneWidget);
    expect(backend.checksOnServer, hasLength(2));
  });

  testWidgets('a guard sees tonight, without editing or night buttons', (
    tester,
  ) async {
    await _open(tester, _guardId);
    final night = shiftKey(_clock);
    expect(
      _lead(tester),
      'לילה ${ltr(shiftDates(night))}, ${ltr(shiftHours)}. בוצעו 0 מתוך 5.',
    );
    expect(find.byKey(const Key('edit-template')), findsNothing);
    expect(find.byKey(const Key('night-prev')), findsNothing);
    expect(
      _inTask('close', find.text('מסתמן אוטומטית כשנשלח הדיווח.')),
      findsOneWidget,
    );
    expect(_inTask('close', find.text('לדיווח עם תמונות')), findsOneWidget);
    expect(_inTask('patrol', find.text('התחלת סיור')), findsOneWidget);
    expect(_inTask('patrol-3', find.text('התחלת סיור')), findsOneWidget);
  });

  testWidgets('"for a report with photos" opens the form on that type', (
    tester,
  ) async {
    await _open(tester, _guardId);
    await _tap(tester, find.byKey(const Key('act-open')));
    expect(find.text('דיווח חדש'), findsOneWidget);
    expect(find.text('אזעקה נוטרלה'), findsOneWidget);
  });

  testWidgets('a patrol task starts a documented patrol (FR-43.1)', (
    tester,
  ) async {
    final now = DateTime.now();
    final backend = await _open(
      tester,
      _guardId,
      at: DateTime(now.year, now.month, now.day, 23),
    );
    await _tap(tester, find.byKey(const Key('act-patrol-2')));
    // הסיור מתחיל בברקוד ההתחלה (FR-43.19).
    await _tap(tester, find.byKey(const Key('fake-scan-start')));
    expect(find.byKey(const Key('patrol-page')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('patrol-back')));
    // רק המשימה שממנה התחיל ממשיכה; האחרות כבויות עד הסוף.
    expect(_inTask('patrol-2', find.text('סיור פעיל · להמשך')), findsOneWidget);
    expect(_inTask('patrol', find.text('יש לך סיור פעיל')), findsOneWidget);
    expect(find.byKey(const Key('patrol-bar')), findsOneWidget);
    // אין דיווח בלי תיעוד (FR-43.18).
    expect(backend.reportsOnServer, isEmpty);
    expect(backend.checksOnServer, isEmpty);
  });

  testWidgets('outside shift hours a patrol does not start', (tester) async {
    final now = DateTime.now();
    await _open(
      tester,
      _guardId,
      at: DateTime(now.year, now.month, now.day, 14),
    );
    await _tap(tester, find.byKey(const Key('act-patrol')));
    expect(find.byKey(const Key('patrol-page')), findsNothing);
    expect(find.text(notInShiftHours), findsOneWidget);
  });

  testWidgets('a plain task, and offline it is pending (gap 28)', (
    tester,
  ) async {
    final backend = await _open(tester, _guardId);
    backend.setTemplate(const ChecklistTemplate([_plain]));
    await tester.pumpAndSettle();
    final network = backend.network as MockNetwork;

    network.online = false;
    await _tap(tester, find.byKey(const Key('act-fence')));
    expect(find.text('אין קליטה. הסימון יישלח כשתחזור'), findsOneWidget);
    expect(_inTask('fence', find.text('בוצע')), findsOneWidget);
    expect(_inTask('fence', find.text('ממתין לשליחה')), findsOneWidget);

    network.online = true;
    await tester.pumpAndSettle();
    expect(_inTask('fence', find.text('ממתין לשליחה')), findsNothing);
    expect(backend.checksOnServer, hasLength(1));
  });

  testWidgets('a check of a removed task is still listed (gap 32)', (
    tester,
  ) async {
    final backend = await _open(tester, _guardId);
    backend.setTemplate(const ChecklistTemplate([_plain]));
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('act-fence')));
    backend.setTemplate(defaultTemplate);
    await tester.pumpAndSettle();
    expect(find.text('הוסרה מהרשימה'), findsOneWidget);
    expect(_lead(tester), endsWith('בוצעו 0 מתוך 5.'));
  });

  testWidgets('an officer moves between nights; past nights are not done', (
    tester,
  ) async {
    await _open(tester, _officerId);
    final night = shiftKey(_clock);
    // "הלילה הבא" כבוי בלילה הנוכחי.
    await _tap(tester, find.byKey(const Key('night-next')));
    expect(_lead(tester), contains(ltr(shiftDates(night))));

    await _tap(tester, find.byKey(const Key('night-prev')));
    expect(_lead(tester), contains(ltr(shiftDates(addNights(night, -1)))));
    expect(find.text('לא בוצע'), findsNWidgets(5));
    expect(find.byKey(const Key('act-patrol')), findsNothing);

    await _tap(tester, find.byKey(const Key('night-next')));
    expect(_lead(tester), contains(ltr(shiftDates(night))));
    expect(find.byKey(const Key('act-patrol')), findsOneWidget);
  });

  testWidgets('the screen follows the night when 12:00 passes (gap 27)', (
    tester,
  ) async {
    await _open(tester, _guardId);
    final night = shiftKey(_clock);
    final next = addNights(night, 1);
    final p = next.split('-').map(int.parse).toList();
    _clock = DateTime(p[0], p[1], p[2], 13);
    await tester.pump(nightCheckInterval);
    await tester.pumpAndSettle();
    expect(_lead(tester), contains(ltr(shiftDates(next))));
    expect(find.byKey(const Key('act-patrol')), findsOneWidget);
  });

  group('the list editor', () {
    testWidgets('validation, adding, moving, removing, and saving', (
      tester,
    ) async {
      final backend = await _open(tester, _officerId);
      // מסך גבוה: עם שלושת הסיורים הרשימה ארוכה מהמסך של הבדיקה.
      tester.view.physicalSize = const Size(375, 1600);
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const Key('edit-template')));
      expect(find.byKey(const Key('template-editor')), findsOneWidget);
      expect(find.byKey(const Key('item-title-4')), findsOneWidget);

      await _tap(tester, find.byKey(const Key('add-item')));
      await _tap(tester, find.byKey(const Key('save-template')));
      expect(find.text('לכל משימה צריך שם.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('item-title-5')), 'גדר');
      await tester.enterText(find.byKey(const Key('item-time-5')), '25:00');
      await _tap(tester, find.byKey(const Key('save-template')));
      expect(find.text('שעה בפורמט 21:30, או ריק.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('item-time-5')), '23:15');

      // הסיור (שני) עולה ראשון, ופתיחת השערים (חמישית) נמחקת.
      await _tap(tester, find.byKey(const Key('item-up-1')));
      await _tap(tester, find.byKey(const Key('item-remove-4')));
      await _tap(tester, find.byKey(const Key('item-link-4-patrol')));
      await _tap(tester, find.byKey(const Key('save-template')));

      expect(find.text('הרשימה נשמרה'), findsOneWidget);
      expect(find.byKey(const Key('template-editor')), findsNothing);
      final items = (backend.templateOnServer!['items'] as List).cast<Map>();
      expect(items.map((i) => i['id']), [
        'patrol',
        'close',
        'patrol-2',
        'patrol-3',
        items[4]['id'],
      ]);
      expect(items[4]['title'], 'גדר');
      expect(items[4]['time'], '23:15');
      expect(items[4]['link'], 'patrol');
      expect(_lead(tester), endsWith('בוצעו 0 מתוך 5.'));
    });

    testWidgets('saving without reception gives up after a minute (bug 5)', (
      tester,
    ) async {
      final backend = await _open(tester, _officerId);
      await _tap(tester, find.byKey(const Key('edit-template')));
      backend.serverReachable = false;
      await tester.ensureVisible(find.byKey(const Key('save-template')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-template')));
      await tester.pump();
      expect(find.text('שומר…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.text('השמירה נכשלה. נסו שוב.'), findsOneWidget);
      expect(find.text('שמירת הרשימה'), findsOneWidget);
      backend.serverReachable = true;
      await tester.pumpAndSettle();
    });

    testWidgets('edges: up and down are off at the ends; removing everything', (
      tester,
    ) async {
      final backend = await _open(tester, _officerId);
      tester.view.physicalSize = const Size(375, 1600);
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const Key('edit-template')));
      GhostButton button(String key) => tester.widget(find.byKey(Key(key)));
      expect(button('item-up-0').onPressed, isNull);
      expect(button('item-down-0').onPressed, isNotNull);
      expect(button('item-up-4').onPressed, isNotNull);
      expect(button('item-down-4').onPressed, isNull);

      // מותר לשמור רשימה ריקה (ה-Rules: עד 50 משימות, בלי מינימום).
      for (var i = 4; i >= 0; i--) {
        await _tap(tester, find.byKey(Key('item-remove-$i')));
      }
      expect(find.byKey(const Key('item-title-0')), findsNothing);
      await _tap(tester, find.byKey(const Key('save-template')));
      expect(find.text('הרשימה נשמרה'), findsOneWidget);
      expect(backend.templateOnServer!['items'], isEmpty);
      expect(find.text('אין משימות ברשימה.'), findsOneWidget);
      expect(_lead(tester), endsWith('בוצעו 0 מתוך 0.'));
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets('a large font (x$scale): the whole time fits in its field', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _open(tester, _officerId);
        await _tap(tester, find.byKey(const Key('edit-template')));
        final field = find.byKey(const Key('item-time-0'));
        expect(
          tester
              .widget<TextField>(
                find.descendant(of: field, matching: find.byType(TextField)),
              )
              .controller!
              .text,
          '21:30',
        );
        // טקסט שלא נכנס נגלל הצידה, והספרה האחרונה נחתכת.
        final editable = tester
            .state<EditableTextState>(
              find.descendant(of: field, matching: find.byType(EditableText)),
            )
            .renderEditable;
        expect(editable.maxScrollExtent, 0);
      });
    }

    testWidgets(
      'a nonlinear large font (Android 14+): the whole time fits in its field',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: lightTheme,
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const _AndroidLikeScaler()),
                  child: const Directionality(
                    textDirection: TextDirection.rtl,
                    child: Scaffold(
                      body: SingleChildScrollView(
                        child: TemplateEditor(
                          profile: Profile(
                            uid: 'u1',
                            name: 'קב"ט',
                            role: Role.officer,
                            active: true,
                          ),
                          items: [
                            ChecklistItem(
                              id: 'a',
                              title: 'סגירת שערים',
                              time: '22:30',
                              link: null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final field = find.byKey(const Key('item-time-0'));
        final editable = tester
            .state<EditableTextState>(
              find.descendant(of: field, matching: find.byType(EditableText)),
            )
            .renderEditable;
        expect(editable.maxScrollExtent, 0);
      },
    );

    testWidgets('closing and reopening starts from the saved list', (
      tester,
    ) async {
      await _open(tester, _officerId);
      await _tap(tester, find.byKey(const Key('edit-template')));
      await _tap(tester, find.byKey(const Key('item-remove-0')));
      expect(find.byKey(const Key('item-title-4')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const Key('edit-template')));
      expect(find.byKey(const Key('item-title-4')), findsOneWidget);
    });
  });
}
