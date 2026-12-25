import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';

import 'app_harness.dart';

const _officerId = '000000018';

Future<MockBackend> _open(WidgetTester tester) async {
  final backend = await pumpApp(tester, idNumber: _officerId);
  await tester.tap(find.text('שומרים'));
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  // אחרי הקלדה השדה גולל את עצמו למקום, ולכן קודם מחכים לו.
  await tester.pumpAndSettle();
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(Key(k));

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

Finder _inUser(String uid, Finder f) =>
    find.descendant(of: _key('user-$uid'), matching: f);

Future<void> _register(
  WidgetTester tester, {
  String name = 'דנה לוי',
  String id = '000000059',
  String phone = '052-1234567',
}) async {
  await _tap(tester, _key('add-user'));
  await tester.enterText(_key('new-name'), name);
  await tester.enterText(_key('new-id'), id);
  await tester.enterText(_key('new-phone'), phone);
  await _tap(tester, _key('new-submit'));
}

/// סוגר את החלונית בלחיצה על הרקע.
Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(20, 20));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the list: active, inactive, tags', (tester) async {
    await _open(tester);
    expect(find.text('רק מי שרשום כאן יכול להיכנס למערכת.'), findsOneWidget);
    expect(find.text('פעילים (3)'), findsOneWidget);
    expect(find.text('לא פעילים (1)'), findsOneWidget);
    expect(_inUser('u-officer', find.text('אני')), findsOneWidget);
    expect(_inUser('u-officer', find.text('קב"ט')), findsOneWidget);
    expect(_inUser('u-guard', find.text('שומר')), findsOneWidget);
    expect(_inUser('u-guard', find.text('אני')), findsNothing);
    expect(_inUser('u-inactive', find.text('לא פעיל')), findsOneWidget);
    // ראשי תיבות.
    expect(_inUser('u-guard2', find.text('שש')), findsOneWidget);
    // עוד אין שינויים.
    expect(find.text('שינויים אחרונים'), findsNothing);
  });

  testWidgets('register: checks, then the new user, a toast and the log', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _tap(tester, _key('add-user'));
    expect(
      find.text('מרגע הרישום אפשר להיכנס עם תעודת הזהות.'),
      findsOneWidget,
    );
    await _tap(tester, _key('new-submit'));
    expect(_text(tester, 'user-error'), 'יש להזין שם מלא.');
    await tester.enterText(_key('new-name'), 'דנה לוי');
    await tester.enterText(_key('new-id'), '123');
    await _tap(tester, _key('new-submit'));
    expect(_text(tester, 'user-error'), 'מספר תעודת הזהות לא תקין.');
    await tester.enterText(_key('new-id'), '000000059');
    await _tap(tester, _key('new-submit'));
    expect(_text(tester, 'user-error'), 'מספר הנייד לא תקין (05X-XXXXXXX).');
    await _tap(tester, _key('role-officer'));
    await tester.enterText(_key('new-phone'), '052-1234567');
    await _tap(tester, _key('new-submit'));

    expect(_key('add-user-form'), findsNothing);
    expect(find.text('דנה לוי נרשם/ה'), findsOneWidget);
    expect(find.text('פעילים (4)'), findsOneWidget);
    expect(find.text('שינויים אחרונים'), findsOneWidget);
    expect(
      find.textContaining('דנה לוי (על ידי קב"ט לדוגמה)', findRichText: true),
      findsOneWidget,
    );
    final uid = (await backend.watchUsers().first)
        .singleWhere((u) => u.name == 'דנה לוי')
        .uid;
    expect(backend.privateOnServer[uid], {
      'idNumber': '000000059',
      'phone': '0521234567',
    });
    expect(_inUser(uid, find.text('קב"ט')), findsOneWidget);
  });

  testWidgets('the name field takes at most 60 characters', (tester) async {
    await _open(tester);
    await _tap(tester, _key('add-user'));
    await tester.enterText(_key('new-name'), 'א' * 70);
    final field = tester.widget<TextField>(
      find.descendant(of: _key('new-name'), matching: find.byType(TextField)),
    );
    expect(field.controller!.text.length, 60);
  });

  testWidgets('register an ID that is already registered', (tester) async {
    await _open(tester);
    await _register(tester, id: '000000026');
    expect(_text(tester, 'user-error'), 'כבר רשום משתמש עם תעודת הזהות הזו.');
    expect(find.text('רישום'), findsOneWidget);
  });

  testWidgets('register without signal', (tester) async {
    final backend = await _open(tester);
    (backend.network as MockNetwork).online = false;
    await _register(tester);
    expect(_text(tester, 'user-error'), 'אין חיבור לרשת. נסו שוב כשיש קליטה.');
  });

  testWidgets('the card: ID, phone, and save only after a change', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _tap(tester, _key('user-u-guard2'));
    expect(
      find.descendant(of: _key('user-id'), matching: find.text('000000067')),
      findsOneWidget,
    );
    expect(find.text('050-0000003'), findsWidgets);
    expect(_key('edit-save'), findsNothing);
    // אותו מספר בלי מקף: לא שינוי (פער 37).
    await tester.enterText(_key('edit-phone'), '0500000003');
    await tester.pump();
    expect(_key('edit-save'), findsNothing);

    await tester.enterText(_key('edit-name'), 'שומר שלישי');
    await tester.enterText(_key('edit-phone'), '054-7777777');
    await _tap(tester, _key('edit-save'));
    expect(find.text('הפרטים נשמרו'), findsOneWidget);
    // הכרטיס נשאר פתוח ומתעדכן (פער 36).
    expect(_key('user-card'), findsOneWidget);
    expect(find.text('054-7777777'), findsWidgets);
    expect(_key('edit-save'), findsNothing);
    expect(backend.privateOnServer['u-guard2']!['phone'], '0547777777');
    expect((await backend.watchProfile('u-guard2').first)!.name, 'שומר שלישי');
  });

  testWidgets('a phone that cannot be dialled does not crash', (tester) async {
    // בבדיקות אין אפליקציית חיוג, ו-`launchUrl` נכשל.
    await _open(tester);
    await _tap(tester, _key('user-u-guard'));
    expect(find.text('050-0000002'), findsWidgets);
    await _tap(tester, _key('user-phone'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(_key('user-phone'), findsOneWidget);
  });

  testWidgets('an empty phone deletes it; a wrong one is an error', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _tap(tester, _key('user-u-guard'));
    await tester.enterText(_key('edit-phone'), '050-12');
    await _tap(tester, _key('edit-save'));
    expect(_text(tester, 'user-error'), 'מספר הנייד לא תקין (05X-XXXXXXX).');
    await tester.enterText(_key('edit-phone'), '');
    await _tap(tester, _key('edit-save'));
    expect(backend.privateOnServer['u-guard']!.containsKey('phone'), isFalse);
    expect(_text(tester, 'user-phone'), 'לא נרשם');
  });

  testWidgets(
    'deactivate takes two taps and resets on reopen; reactivate one',
    (tester) async {
      final backend = await _open(tester);
      await _tap(tester, _key('user-u-guard'));
      await _tap(tester, _key('toggle-active'));
      expect(find.text('לחצו שוב לאישור השבתה'), findsOneWidget);
      await _closeSheet(tester);
      await _tap(tester, _key('user-u-guard'));
      expect(find.text('השבתה (חוסם גישה מיד)'), findsOneWidget);
      await _tap(tester, _key('toggle-active'));
      await _tap(tester, _key('toggle-active'));
      expect(find.text('המשתמש הושבת'), findsOneWidget);
      expect(_text(tester, 'user-card-role'), 'שומר, לא פעיל');
      expect((await backend.watchProfile('u-guard').first)!.active, isFalse);

      await _tap(tester, _key('toggle-active'));
      expect(find.text('המשתמש הופעל מחדש'), findsOneWidget);
      expect((await backend.watchProfile('u-guard').first)!.active, isTrue);
      await _closeSheet(tester);
      expect(
        find.textContaining('השבתה: שומר לדוגמה', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets('my own card: no role change and no deactivation', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, _key('user-u-officer'));
    expect(
      find.text('את התפקיד וההשבתה של עצמך משנה קב"ט אחר.'),
      findsOneWidget,
    );
    expect(_key('toggle-active'), findsNothing);
    await _tap(tester, _key('role-guard'));
    expect(_key('edit-save'), findsNothing);
  });

  testWidgets('an unknown audit action shows its raw key (gap 35)', (
    tester,
  ) async {
    final backend = await _open(tester);
    backend.seedAudit({
      'action': 'user.reset',
      'actorUid': 'u-officer',
      'actorName': 'קב"ט לדוגמה',
      'targetUid': 'u-guard',
      'targetName': 'שומר לדוגמה',
      'at': DateTime(2026, 11, 4, 22, 5),
    });
    await tester.pumpAndSettle();
    expect(
      find.textContaining('user.reset: שומר לדוגמה', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('4.11.2026 22:05'), findsOneWidget);
  });

  test('roles have their labels', () {
    expect(Role.guard.label, 'שומר');
    expect(Role.officer.label, 'קב"ט');
  });
}
