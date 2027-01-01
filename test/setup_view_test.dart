import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/app/shell.dart';
import 'package:guards_security_system/core/widgets/controls.dart';
import 'package:guards_security_system/data/backend.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/providers.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/admin/users_data.dart';
import 'package:guards_security_system/features/auth/setup_data.dart';
import 'package:material_ui/material_ui.dart';

import 'app_harness.dart';

const _id = '000000059';

/// ההקמה עברה, אבל הכניסה שאחריה נכשלת.
class _NoSignIn extends MockBackend {
  _NoSignIn() : super(latency: Duration.zero);

  @override
  Future<void> signIn(String email, String password) async =>
      throw const AuthFailure('auth/network-request-failed');
}

/// השרת לא עונה.
class _Silent implements SetupRepository {
  @override
  Future<void> setUpOfficer({
    required String email,
    required String password,
    required String name,
    required String idNumber,
    required String phone,
    required String code,
  }) => Completer<void>().future;
}

void main() {
  test('normalizeSetupCode: מקפים, רווחים ואותיות קטנות', () {
    const stored = 'ABCD-EFGH-2345-6789';
    for (final raw in [
      stored,
      'abcd-efgh-2345-6789',
      'ABCDEFGH23456789',
      ' ABCD EFGH 2345 6789 ',
    ]) {
      expect(normalizeSetupCode(raw), stored, reason: raw);
    }
    for (final raw in ['', 'ABCD', '$stored-A', 'ABCD-EFGH-2345-6780']) {
      expect(normalizeSetupCode(raw), isNull, reason: raw);
    }
  });

  test('checkSetup: לפי הסדר, ומספרי הבדיקה רק מחוץ לפרויקט האמיתי', () {
    String err({
      String name = 'קב"ט חדש',
      String id = _id,
      String phone = '0501234567',
      String code = mockSetupCode,
      bool real = true,
    }) => checkSetup(
      name: name,
      idNumber: id,
      phone: phone,
      code: code,
      realProject: real,
    ).err;
    expect(err(name: 'א'), 'יש להזין שם מלא.');
    expect(err(id: '123456789'), 'מספר תעודת הזהות לא תקין.');
    expect(err(phone: '1'), 'מספר הנייד לא תקין (05X-XXXXXXX).');
    expect(err(code: ' '), 'יש להזין קוד הקמה.');
    expect(err(code: '1234'), badSetupCode);
    expect(err(), '');
    for (final u in mockUsers) {
      expect(err(id: u.idNumber), 'זה מספר בדיקה שפורסם. צריך מספר אחר.');
      expect(err(id: u.idNumber, real: false), '');
    }
  });

  test('setupError', () {
    expect(setupError(const DataFailure('permission-denied')), badSetupCode);
    expect(
      setupError(const DataFailure('already-exists')),
      'כבר רשום קב"ט פעיל עם תעודת הזהות הזו. אפשר להיכנס כרגיל.',
    );
    expect(
      setupError(const AuthFailure('auth/invalid-credential')),
      accountTaken,
    );
    expect(setupError(const DataFailure('unavailable')), offlineMessage);
    expect(setupError(StateError('secret')), 'משהו השתבש. נסו שוב.');
  });

  test('בלי תשובה מהשרת מוותרים', () async {
    final s = checkSetup(
      name: 'קב"ט חדש',
      idNumber: _id,
      phone: '0501234567',
      code: mockSetupCode,
      realProject: false,
    ).setup!;
    final f = setUpOfficer(
      _Silent(),
      MockNetwork(),
      s,
      timeout: const Duration(milliseconds: 10),
    );
    await expectLater(f, throwsA(isA<TimeoutException>()));
    expect(setupError(TimeoutException('')), offlineMessage);
  });

  group('S-32', () {
    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('login-setup')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('setup-screen')), findsOneWidget);
    }

    Future<void> submit(
      WidgetTester tester, {
      String id = _id,
      String code = mockSetupCode,
    }) async {
      Future<void> enter(String key, String text) =>
          tester.enterText(find.byKey(Key(key)), text);
      await enter('setup-name', 'קב"ט חדש');
      await enter('setup-id', id);
      await enter('setup-phone', '050-1234567');
      await enter('setup-code', code);
      await tester.ensureVisible(find.byKey(const Key('setup-submit')));
      await tester.tap(find.byKey(const Key('setup-submit')));
      await tester.pumpAndSettle();
    }

    String error(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('setup-error'))).data!;

    testWidgets('קוד נכון: נכנסים כקב"ט, והקוד נוצל', (tester) async {
      final backend = await pumpApp(tester);
      await open(tester);
      await submit(tester, code: 'test test test test');
      expect(find.byKey(const Key('setup-screen')), findsNothing);
      final shell = tester.widget<Shell>(find.byType(Shell));
      expect(shell.profile.name, 'קב"ט חדש');
      expect(shell.profile.role, Role.officer);
      expect(backend.setupCode, isNull);
    });

    testWidgets('קוד שגוי: הודעה, ואפשר לתקן', (tester) async {
      final backend = await pumpApp(tester);
      await open(tester);
      await submit(tester, code: 'AAAA-AAAA-AAAA-AAAA');
      expect(error(tester), badSetupCode);
      expect(backend.auditOnServer, isEmpty);
      await submit(tester);
      expect(find.byType(Shell), findsOneWidget);
    });

    testWidgets('בלי קליטה', (tester) async {
      final backend = await pumpApp(tester);
      (backend.network as MockNetwork).online = false;
      await open(tester);
      await submit(tester);
      expect(error(tester), offlineMessage);
      expect(backend.setupCode, mockSetupCode);
    });

    testWidgets('שומר מושבת הופך לקב"ט, והשם שלו נשאר', (tester) async {
      await pumpApp(tester);
      await open(tester);
      await submit(tester, id: '000000034');
      final shell = tester.widget<Shell>(find.byType(Shell));
      expect(shell.profile.uid, 'u-inactive');
      expect(shell.profile.name, 'שומר לא פעיל');
      expect(shell.profile.role, Role.officer);
    });

    testWidgets('בפרויקט האמיתי מספר בדיקה נדחה', (tester) async {
      final mock = MockBackend(latency: Duration.zero);
      await pumpApp(
        tester,
        overrides: [
          backendProvider.overrideWithValue(Backend.firebase),
          authRepositoryProvider.overrideWithValue(mock),
          setupRepositoryProvider.overrideWithValue(mock),
          usersRepositoryProvider.overrideWithValue(mock),
        ],
      );
      await open(tester);
      await submit(tester, id: '000000018');
      expect(error(tester), 'זה מספר בדיקה שפורסם. צריך מספר אחר.');
      expect(mock.setupCode, mockSetupCode);
    });

    testWidgets('הכניסה נכשלה אחרי ההקמה: הודעה במסך הכניסה', (tester) async {
      final backend = _NoSignIn();
      await pumpApp(
        tester,
        overrides: [
          authRepositoryProvider.overrideWithValue(backend),
          setupRepositoryProvider.overrideWithValue(backend),
        ],
      );
      await open(tester);
      await submit(tester);
      expect(find.byKey(const Key('setup-screen')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('login-error'))).data,
        'ההקמה הושלמה. אפשר להיכנס עם תעודת הזהות.',
      );
    });

    testWidgets('חזרה, ומסך קטן בגופן כפול', (tester) async {
      await pumpApp(tester);
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('login-setup')));
      await open(tester);
      final back = find.byKey(const Key('setup-back'));
      expect(tester.widget(back), isA<SecondaryButton>());
      await tester.ensureVisible(back);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('login-submit')), findsOneWidget);
    });
  });
}
