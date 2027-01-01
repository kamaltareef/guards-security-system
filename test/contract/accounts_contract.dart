import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/auth/login_screen.dart';

// בדיקות חוזה: אותם תרחישים רצים מול השרת המדומה (`accounts_mock_test.dart`)
// ומול Firebase באמולטור (`integration_test/`), כדי לגלות הבדלים ביניהם.

typedef Accounts = ({AuthRepository auth, UsersRepository users});

const _officerId = '000000018';
const _guardId = '000000026';
const _inactiveId = '000000034';

/// ת.ז מומצאת ותקינה שעוד לא רשומה, כדי שאפשר יהיה להריץ שוב ושוב.
String _newId() {
  final random = Random();
  while (true) {
    final id = normalizeIsraeliId('${100000000 + random.nextInt(899999999)}');
    if (id != null) return id;
  }
}

Future<String> _code(Future<Object?> f) async {
  try {
    await f;
  } on AuthFailure catch (e) {
    return e.code;
  } on DataFailure catch (e) {
    return e.code;
  }
  return 'ok';
}

void accountsContract(Accounts Function() open) {
  late AuthRepository auth;
  late UsersRepository users;

  Future<String> signIn(String id) async {
    await auth.signIn(idToEmail(id), idToPassword(id));
    return (await auth.uidChanges().firstWhere((u) => u != null))!;
  }

  setUp(() async {
    (:auth, :users) = open();
    await auth.signOut();
  });

  AuditWrite audit(AuditAction action, String uid, String name) => AuditWrite(
    action: action,
    actorUid: 'u-officer',
    actorName: 'קב"ט לדוגמה',
    targetUid: uid,
    targetName: name,
  );

  Future<String> register(String id, {String name = 'שומר חדש'}) async {
    final uid = await auth.createAccount(idToEmail(id), idToPassword(id));
    await users.createUser(
      uid: uid,
      name: name,
      role: Role.guard,
      createdBy: 'u-officer',
      idNumber: id,
      phone: '0521234567',
      audit: audit(AuditAction.create, uid, name),
    );
    return uid;
  }

  test('sign in and out', () async {
    expect(await auth.uidChanges().first, isNull);
    expect(await signIn(_guardId), 'u-guard');
    await auth.signOut();
    expect(await auth.uidChanges().first, isNull);
  });

  // הקוד משתנה לפי ההגדרות של הפרויקט (`user-not-found`, `wrong-password` או
  // `invalid-credential`), ולכן בודקים את ההודעה שהשומר רואה.
  test('an unknown id or a wrong password: not registered', () async {
    final id = _newId();
    for (final f in [
      () => auth.signIn(idToEmail(id), idToPassword(id)),
      () => auth.signIn(idToEmail(_guardId), 'wrong-password'),
    ]) {
      expect(
        loginError(AuthFailure(await _code(f()))),
        'תעודת הזהות לא רשומה במערכת. לרישום פנו לקב"ט.',
      );
    }
  });

  test('the profile of whoever signed in, also when inactive', () async {
    final guard = await users.watchProfile(await signIn(_guardId)).first;
    expect(guard!.name, 'שומר לדוגמה');
    expect(guard.role, Role.guard);
    expect(guard.active, isTrue);

    final off = await users.watchProfile(await signIn(_inactiveId)).first;
    expect(off!.active, isFalse);
  });

  test('an account without a profile: null', () async {
    final id = _newId();
    await auth.createAccount(idToEmail(id), idToPassword(id));
    expect(await users.watchProfile(await signIn(id)).first, isNull);
  });

  test(
    'registering keeps the officer signed in; the guard can enter',
    () async {
      await signIn(_officerId);
      final id = _newId();
      final uid = await register(id);
      expect(await auth.uidChanges().first, 'u-officer');
      expect(await users.userExists(uid), isTrue);
      final private = await users.loadPrivate(uid);
      expect(private!.idNumber, id);
      expect(private.phone, '0521234567');
      final entry = (await users.watchAudit().first).first;
      expect(entry.action, 'user.create');
      expect(entry.targetName, 'שומר חדש');
      expect(entry.at, isNotNull);

      expect(await signIn(id), uid);
      expect((await users.watchProfile(uid).first)!.active, isTrue);
    },
  );

  test('a registration that was cut: the same account is used again', () async {
    await signIn(_officerId);
    final id = _newId();
    final uid = await auth.createAccount(idToEmail(id), idToPassword(id));
    expect(await users.userExists(uid), isFalse);
    expect(
      await _code(auth.createAccount(idToEmail(id), idToPassword(id))),
      'auth/email-already-in-use',
    );
    expect(await auth.accountUid(idToEmail(id), idToPassword(id)), uid);
    await expectLater(
      auth.accountUid(idToEmail(id), 'wrong-password'),
      throwsA(isA<AuthFailure>()),
    );
    expect(await auth.uidChanges().first, 'u-officer');
  });

  test('edit, remove the phone, deactivate and activate', () async {
    await signIn(_officerId);
    final uid = await register(_newId());
    await users.updateUser(
      uid: uid,
      name: 'שם אחר',
      role: Role.officer,
      phone: '',
      audit: audit(AuditAction.update, uid, 'שם אחר'),
    );
    expect((await users.loadPrivate(uid))!.phone, isNull);
    for (final active in [false, true]) {
      await users.setUserActive(
        uid: uid,
        active: active,
        audit: audit(
          active ? AuditAction.activate : AuditAction.deactivate,
          uid,
          'שם אחר',
        ),
      );
      final list = await users.watchUsers().firstWhere(
        (l) => l.any((p) => p.uid == uid && p.active == active),
      );
      final p = list.singleWhere((p) => p.uid == uid);
      expect((p.name, p.role), ('שם אחר', Role.officer));
      final names = [for (final p in list) p.name];
      expect(names, [...names]..sort());
    }
  });

  test('a deactivated user hears it while signed in', () async {
    await signIn(_officerId);
    final id = _newId();
    final uid = await register(id);
    final seen = users.watchProfile(uid).map((p) => p!.active).take(2).toList();
    await users.watchProfile(uid).first;
    await users.setUserActive(
      uid: uid,
      active: false,
      audit: audit(AuditAction.deactivate, uid, 'שומר חדש'),
    );
    expect(await seen.timeout(const Duration(seconds: 5)), [true, false]);
  });

  test('a guard reads no one else, and changes nothing', () async {
    await signIn(_guardId);
    // Firestore עלול לשדר קודם מהמטמון של הקב"ט, עד שהיציאה תמחק אותו (D5).
    // לכן מחכים לתשובת השרת, ולא בודקים רק את הערך הראשון.
    for (final list in [users.watchUsers(), users.watchAudit()]) {
      expect(
        await _code(list.forEach((_) {}).timeout(const Duration(seconds: 5))),
        'permission-denied',
      );
    }
    expect(await _code(users.loadPrivate('u-guard2')), 'permission-denied');
    expect(await _code(users.userExists('u-guard2')), 'permission-denied');
    expect(
      await _code(
        users.setUserActive(
          uid: 'u-guard2',
          active: false,
          audit: audit(AuditAction.deactivate, 'u-guard2', 'שומר שני'),
        ),
      ),
      'permission-denied',
    );
  });
}

/// השרת המדומה, לאותם תרחישים.
Accounts mockAccounts() {
  final b = MockBackend(latency: Duration.zero);
  return (auth: b, users: b);
}
