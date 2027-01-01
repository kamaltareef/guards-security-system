import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/repositories.dart';

import 'accounts_contract.dart' show newId, codeOf;

// הקמת הקב"ט הראשון (FR-54.21 – FR-54.26), מול השרת המדומה ומול Firebase.

/// [issue] שומר קוד חדש, כמו מנהל המערכת בקונסול.
typedef Setup = ({
  AuthRepository auth,
  UsersRepository users,
  SetupRepository setup,
  Future<void> Function(String code) issue,
});

const _code = 'ABCD-EFGH-2345-6789';

void setupContract(Setup Function() open) {
  late Setup s;

  setUp(() async {
    s = open();
    await s.auth.signOut();
    await s.issue(_code);
  });

  Future<void> setUpOfficer(String id, {String code = _code}) =>
      s.setup.setUpOfficer(
        email: idToEmail(id),
        password: idToPassword(id),
        name: 'קב"ט חדש',
        idNumber: id,
        phone: '0521234567',
        code: code,
      );

  /// הרשומה האחרונה ב-`audit`. Firestore משדר קודם מהמטמון, ולכן מחכים לה.
  Future<AuditEntry> latest(String action, String target) async {
    final list = await s.users
        .watchAudit()
        .firstWhere(
          (l) =>
              l.isNotEmpty &&
              l.first.action == action &&
              l.first.targetName == target,
        )
        .timeout(const Duration(seconds: 5));
    return list.first;
  }

  Future<String> signIn(String id) async {
    await s.auth.signIn(idToEmail(id), idToPassword(id));
    return (await s.auth.uidChanges().firstWhere((u) => u != null))!;
  }

  test('a valid code makes an officer, who signs in and is in audit', () async {
    final id = newId();
    await setUpOfficer(id);
    // המופע הראשי לא התחבר מעצמו.
    expect(await s.auth.uidChanges().first, isNull);
    final uid = await signIn(id);
    final me = (await s.users.watchProfile(uid).first)!;
    expect((me.name, me.role, me.active), ('קב"ט חדש', Role.officer, true));
    final private = (await s.users.loadPrivate(uid))!;
    expect((private.idNumber, private.phone), (id, '0521234567'));
    final entry = await latest('user.create', 'קב"ט חדש');
    expect(entry.actorName, 'קב"ט חדש');
  });

  test('a wrong code makes no user; the right one then completes', () async {
    final id = newId();
    expect(
      await codeOf(setUpOfficer(id, code: 'ABCD-EFGH-2345-6788')),
      'permission-denied',
    );
    final uid = await signIn(id);
    expect(await s.users.watchProfile(uid).first, isNull);
    await s.auth.signOut();
    // אותו חשבון כניסה, והקוד עדיין תקף.
    await setUpOfficer(id);
    expect(await signIn(id), uid);
    expect((await s.users.watchProfile(uid).first)!.role, Role.officer);
  });

  test('a code works once', () async {
    final id = newId();
    await setUpOfficer(id);
    expect(await codeOf(setUpOfficer(newId())), 'permission-denied');
    // מי שכבר קב"ט מקבל תשובה אחרת, ונכנס כרגיל.
    expect(await codeOf(setUpOfficer(id)), 'already-exists');
  });

  test('an active officer does not use up the code', () async {
    final id = newId();
    await setUpOfficer(id);
    await s.issue(_code);
    expect(await codeOf(setUpOfficer(id)), 'already-exists');
    expect(await codeOf(setUpOfficer(newId())), 'ok');
  });

  test('recovery: a deactivated guard becomes officer, same name', () async {
    final first = newId();
    await setUpOfficer(first);
    final officer = await signIn(first);
    final id = newId();
    final uid = await s.auth.createAccount(idToEmail(id), idToPassword(id));
    AuditWrite audit(AuditAction action) => AuditWrite(
      action: action,
      actorUid: officer,
      actorName: 'קב"ט חדש',
      targetUid: uid,
      targetName: 'שומר ותיק',
    );
    await s.users.createUser(
      uid: uid,
      name: 'שומר ותיק',
      role: Role.guard,
      createdBy: officer,
      idNumber: id,
      phone: '0529999999',
      audit: audit(AuditAction.create),
    );
    await s.users.setUserActive(
      uid: uid,
      active: false,
      audit: audit(AuditAction.deactivate),
    );
    await s.auth.signOut();
    await s.issue(_code);

    await setUpOfficer(id);
    expect(await signIn(id), uid);
    final me = (await s.users
        .watchProfile(uid)
        .firstWhere((p) => p?.role == Role.officer))!;
    expect((me.name, me.active), ('שומר ותיק', true));
    expect((await s.users.loadPrivate(uid))!.phone, '0529999999');
    await latest('user.update', 'שומר ותיק');
  });
}

Setup mockSetup() {
  final b = MockBackend(latency: Duration.zero);
  return (auth: b, users: b, setup: b, issue: (c) async => b.setupCode = c);
}
