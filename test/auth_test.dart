import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/auth/login_screen.dart';
import 'package:guards_security_system/features/auth/session.dart';

import 'app_harness.dart';

void main() {
  group('ids', () {
    test('normalizeIsraeliId: ספרת ביקורת והשלמה לתשע ספרות', () {
      expect(normalizeIsraeliId('000000018'), '000000018');
      expect(normalizeIsraeliId('18'), isNull); // פחות מחמש ספרות
      expect(normalizeIsraeliId('00018'), '000000018');
      expect(normalizeIsraeliId('000-000-018'), '000000018');
      expect(normalizeIsraeliId('000000019'), isNull);
      expect(normalizeIsraeliId('1234567890'), isNull);
      expect(normalizeIsraeliId(null), isNull);
    });

    test('idToEmail ו-idToPassword', () {
      expect(idToEmail('000000018'), '000000018@guards.invalid');
      expect(idToPassword('000000018'), 'pkh-000000018');
    });

    test('normalizeIsraeliMobile', () {
      expect(normalizeIsraeliMobile('050-1234567'), '0501234567');
      expect(normalizeIsraeliMobile('+972501234567'), '0501234567');
      expect(normalizeIsraeliMobile('972 50 123 4567'), '0501234567');
      expect(normalizeIsraeliMobile('0401234567'), isNull);
      expect(normalizeIsraeliMobile('05012345'), isNull);
    });
  });

  test('loginError: הודעה לכל קוד של Firebase Auth', () {
    const notRegistered = 'תעודת הזהות לא רשומה במערכת. לרישום פנו לקב"ט.';
    for (final code in const [
      'auth/invalid-credential',
      'auth/wrong-password',
      'auth/user-not-found',
      'auth/invalid-email',
    ]) {
      expect(loginError(AuthFailure(code)), notRegistered, reason: code);
    }
    expect(loginError(const AuthFailure('auth/user-disabled')), inactiveNotice);
    expect(
      loginError(const AuthFailure('auth/too-many-requests')),
      'יותר מדי ניסיונות. נסו שוב בעוד כמה דקות.',
    );
    expect(
      loginError(const AuthFailure('auth/network-request-failed')),
      'אין חיבור לרשת. נסו שוב כשיש קליטה.',
    );
    // קוד לא מוכר ושגיאה שאינה של Auth: הודעה כללית, בלי פרטים טכניים.
    expect(loginError(const AuthFailure('auth/other')), 'משהו השתבש. נסו שוב.');
    expect(loginError(StateError('secret detail')), 'משהו השתבש. נסו שוב.');
  });

  group('כניסה', () {
    Future<void> login(WidgetTester tester, String id) async {
      await tester.enterText(find.byKey(const Key('login-id')), id);
      await tester.tap(find.byKey(const Key('login-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    String error(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('login-error'))).data!;

    testWidgets('ת.ז לא תקינה', (tester) async {
      await pumpApp(tester);
      expect(find.text('מערכת שומרים\nבית האריזה'), findsOneWidget);
      await login(tester, '123456789');
      expect(error(tester), 'מספר תעודת הזהות לא תקין.');
    });

    testWidgets('ת.ז תקינה שלא רשומה', (tester) async {
      await pumpApp(tester);
      await login(tester, '000000042');
      expect(error(tester), 'תעודת הזהות לא רשומה במערכת. לרישום פנו לקב"ט.');
    });

    testWidgets('קב"ט נכנס ורואה שש לשוניות, ויוצא', (tester) async {
      await pumpApp(tester);
      await login(tester, '000000018');
      expect(find.text('קב"ט לדוגמה, קב"ט'), findsOneWidget);
      expect(find.text('שומרים'), findsOneWidget);

      await tester.tap(find.byKey(const Key('sign-out')));
      await tester.pump();
      expect(find.byKey(const Key('login-id')), findsOneWidget);
      expect(error(tester), isEmpty);
    });

    testWidgets('שומר רואה ארבע לשוניות, בלי שכבות ושומרים', (tester) async {
      await pumpApp(tester, idNumber: '000000026');
      expect(find.text('שומר לדוגמה, שומר'), findsOneWidget);
      expect(find.text("צ'ק ליסט"), findsOneWidget);
      expect(find.text('שכבות'), findsNothing);
      expect(find.text('שומרים'), findsNothing);
    });

    testWidgets('משתמש לא פעיל מנותק עם הודעה', (tester) async {
      await pumpApp(tester);
      await login(tester, '000000034');
      expect(find.byKey(const Key('login-id')), findsOneWidget);
      expect(error(tester), 'המשתמש לא פעיל. לפרטים פנו לקב"ט.');
    });

    testWidgets('השבתה של משתמש מחובר מנתקת אותו מיד', (tester) async {
      final backend = await pumpApp(tester, idNumber: '000000026');
      expect(find.text('שומר לדוגמה, שומר'), findsOneWidget);
      backend.setActive('u-guard', false);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('login-id')), findsOneWidget);
      expect(error(tester), 'המשתמש לא פעיל. לפרטים פנו לקב"ט.');
    });
  });
}
