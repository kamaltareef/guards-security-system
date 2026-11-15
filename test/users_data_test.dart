import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/admin/users_data.dart';

// הלוגיקה של הלשונית "שומרים", והשרת המדומה מול הכללים של `users`,
// `userPrivate` ו-`audit` ב-`firestore.rules`.

final _now = DateTime(2026, 11, 6, 23);

const _officer = Profile(
  uid: 'u-officer',
  name: 'קב"ט לדוגמה',
  role: Role.officer,
  active: true,
);
const _guard = Profile(
  uid: 'u-guard',
  name: 'שומר לדוגמה',
  role: Role.guard,
  active: true,
);

Future<(MockBackend, MockNetwork, UserAdmin)> _signedIn([
  String idNumber = '000000018',
]) async {
  final network = MockNetwork();
  final b = MockBackend(
    latency: Duration.zero,
    network: network,
    clock: () => _now,
  );
  await b.signIn(idToEmail(idNumber), idToPassword(idNumber));
  return (b, network, UserAdmin(auth: b, users: b, network: network));
}

NewUser _new({
  String name = 'שומר חדש',
  String idNumber = '000000059',
  String phone = '0521234567',
  Role role = Role.guard,
}) => (name: name, idNumber: idNumber, phone: phone, role: role);

Future<String> _error(Future<void> f) async {
  try {
    await f;
  } catch (e) {
    return errorMessage(e);
  }
  fail('expected an error');
}

void main() {
  group('forms', () {
    test('fmtPhone', () => expect(fmtPhone('0501234567'), '050-1234567'));

    test('fmtPhone shows a broken number as it is', () {
      expect(fmtPhone(''), '');
      expect(fmtPhone('05'), '05');
      expect(fmtPhone('050'), '050');
      expect(fmtPhone('0501'), '050-1');
    });

    test('registration: name, then ID, then phone', () {
      String err({
        String name = 'דנה לוי',
        String id = '000000059',
        String phone = '050-1234567',
      }) => checkNewUser(
        name: name,
        idNumber: id,
        phone: phone,
        role: Role.guard,
      ).err;
      expect(err(name: ' א '), 'יש להזין שם מלא.');
      expect(err(id: '123'), 'מספר תעודת הזהות לא תקין.');
      expect(err(id: '000000058'), 'מספר תעודת הזהות לא תקין.');
      expect(err(phone: ''), 'מספר הנייד לא תקין (05X-XXXXXXX).');
      expect(err(phone: '0312345678'), 'מספר הנייד לא תקין (05X-XXXXXXX).');
      final ok = checkNewUser(
        name: '  דנה לוי ',
        idNumber: '00059',
        phone: '+972-50-1234567',
        role: Role.officer,
      );
      expect(ok.err, '');
      expect(ok.user, (
        name: 'דנה לוי',
        idNumber: '000000059',
        phone: '0501234567',
        role: Role.officer,
      ));
    });

    test('edit: an empty phone is allowed, a wrong one is not', () {
      expect(checkEdit(name: 'דנה', phone: ''), '');
      expect(checkEdit(name: 'ד', phone: ''), 'יש להזין שם מלא.');
      expect(
        checkEdit(name: 'דנה', phone: '050-12'),
        'מספר הנייד לא תקין (05X-XXXXXXX).',
      );
    });

    test('a change by format only is not a change (gap 37)', () {
      expect(phoneChanged('050-1234567', '0501234567'), isFalse);
      expect(phoneChanged('0501234568', '0501234567'), isTrue);
      expect(phoneChanged('', '0501234567'), isTrue);
      expect(phoneChanged('  ', ''), isFalse);
      bool changed({
        String name = 'שומר לדוגמה',
        Role role = Role.guard,
        String phone = '050-0000002',
      }) => cardChanged(
        _guard,
        name: name,
        role: role,
        phone: phone,
        savedPhone: '0500000002',
      );
      expect(changed(), isFalse);
      expect(changed(name: ' שומר לדוגמה '), isFalse);
      expect(changed(name: 'שומר אחר'), isTrue);
      expect(changed(role: Role.officer), isTrue);
      expect(changed(phone: ''), isTrue);
    });

    test('errorMessage', () {
      expect(errorMessage(const AppError('x')), 'x');
      expect(errorMessage(const DataFailure('unavailable')), offlineMessage);
      expect(
        errorMessage(const AuthFailure('auth/network-request-failed')),
        offlineMessage,
      );
      expect(errorMessage(TimeoutException('')), offlineMessage);
      expect(
        errorMessage(const DataFailure('permission-denied')),
        'אין הרשאה לפעולה הזו.',
      );
      expect(errorMessage(StateError('x')), 'משהו השתבש. נסו שוב.');
    });

    test('audit labels, and the raw key for an unknown action (gap 35)', () {
      AuditEntry e(String a) =>
          AuditEntry(id: '1', action: a, actorName: '', targetName: '');
      expect(e('user.create').actionLabel, 'רישום');
      expect(e('user.update').actionLabel, 'עדכון פרטים');
      expect(e('user.deactivate').actionLabel, 'השבתה');
      expect(e('user.activate').actionLabel, 'הפעלה מחדש');
      expect(e('user.reset').actionLabel, 'user.reset');
    });
  });

  group('createUser', () {
    test(
      'writes users, userPrivate and audit, and the user can sign in',
      () async {
        final (b, _, admin) = await _signedIn();
        await admin.createUser(_officer, _new());
        final users = await b.watchUsers().first;
        final created = users.singleWhere((u) => u.name == 'שומר חדש');
        expect((created.role, created.active), (Role.guard, true));
        expect(b.privateOnServer[created.uid], {
          'idNumber': '000000059',
          'phone': '0521234567',
        });
        expect(b.createdStamps[created.uid], (by: 'u-officer', at: _now));
        expect(b.auditOnServer.last, {
          'action': 'user.create',
          'actorUid': 'u-officer',
          'actorName': 'קב"ט לדוגמה',
          'targetUid': created.uid,
          'targetName': 'שומר חדש',
          'at': _now,
        });
        // המחובר נשאר הקב"ט.
        expect(await b.uidChanges().first, 'u-officer');
        await b.signIn(idToEmail('000000059'), idToPassword('000000059'));
        expect(await b.uidChanges().first, created.uid);
      },
    );

    test('an ID that is already registered', () async {
      final (_, _, admin) = await _signedIn();
      expect(
        await _error(admin.createUser(_officer, _new(idNumber: '000000026'))),
        'כבר רשום משתמש עם תעודת הזהות הזו.',
      );
    });

    test('an account left from a cut registration is reused', () async {
      final (b, _, admin) = await _signedIn();
      b.seedAccount('000000059');
      await admin.createUser(_officer, _new());
      expect(
        (await b.watchUsers().first).any((u) => u.name == 'שומר חדש'),
        isTrue,
      );
    });

    test('an account with another password cannot be used', () async {
      final (b, _, admin) = await _signedIn();
      b.seedAccount('000000059', password: 'other');
      expect(
        await _error(admin.createUser(_officer, _new())),
        'כבר קיים חשבון כניסה לתעודת הזהות הזו, ואי אפשר להשתמש בו. '
        'פנו למי שמתחזק את המערכת.',
      );
    });

    test('without signal: an error at once', () async {
      final (b, network, admin) = await _signedIn();
      network.online = false;
      expect(await _error(admin.createUser(_officer, _new())), offlineMessage);
      expect(b.privateOnServer.length, 4);
    });

    test('signal without a server: gives up after the timeout', () async {
      final (b, _, _) = await _signedIn();
      b.serverReachable = false;
      final admin = UserAdmin(
        auth: b,
        users: b,
        network: b.network,
        timeout: const Duration(milliseconds: 20),
      );
      expect(await _error(admin.createUser(_officer, _new())), offlineMessage);
    });

    test('the rules: only an officer, valid name, ID and phone', () async {
      final (b, _, _) = await _signedIn();
      Future<void> create({
        String name = 'שם',
        String id = '000000059',
        String phone = '0521234567',
        String by = 'u-officer',
      }) => b.createUser(
        uid: 'u-x',
        name: name,
        role: Role.guard,
        createdBy: by,
        idNumber: id,
        phone: phone,
        audit: const AuditWrite(
          action: AuditAction.create,
          actorUid: 'u-officer',
          actorName: 'קב"ט לדוגמה',
          targetUid: 'u-x',
          targetName: 'שם',
        ),
      );
      for (final bad in [
        create(name: 'א'),
        create(name: 'א' * 61),
        create(id: '12345'),
        create(phone: '0312345678'),
        create(by: 'u-guard'),
      ]) {
        await expectLater(bad, throwsA(isA<DataFailure>()));
      }
      await create(name: 'א' * 60);
      // אותו uid שוב: עדכון, ונדחה.
      await expectLater(create(), throwsA(isA<DataFailure>()));
    });

    test('a guard cannot see users or register', () async {
      final (b, _, admin) = await _signedIn('000000026');
      await expectLater(b.watchUsers().first, throwsA(isA<DataFailure>()));
      await expectLater(b.watchAudit().first, throwsA(isA<DataFailure>()));
      await expectLater(b.loadPrivate('u-guard'), throwsA(isA<DataFailure>()));
      expect(
        await _error(admin.createUser(_guard, _new())),
        'אין הרשאה לפעולה הזו.',
      );
    });
  });

  group('updateUser and setUserActive', () {
    test('edit name, role and phone; empty phone deletes it', () async {
      final (b, _, admin) = await _signedIn();
      await admin.updateUser(
        _officer,
        _guard,
        name: 'שומר מעודכן',
        role: Role.officer,
        phone: '0549999999',
      );
      final p = (await b.watchUsers().first).singleWhere(
        (u) => u.uid == 'u-guard',
      );
      expect((p.name, p.role), ('שומר מעודכן', Role.officer));
      expect((await b.loadPrivate('u-guard'))!.phone, '0549999999');
      expect(b.auditOnServer.last['action'], 'user.update');
      expect(b.auditOnServer.last['targetName'], 'שומר מעודכן');

      await admin.updateUser(
        _officer,
        p,
        name: p.name,
        role: p.role,
        phone: '',
      );
      final private = await b.loadPrivate('u-guard');
      expect((private!.idNumber, private.phone), ('000000026', null));
    });

    test('no phone means no change to userPrivate', () async {
      final (b, _, admin) = await _signedIn();
      await admin.updateUser(_officer, _guard, name: 'אחר', role: Role.guard);
      expect((await b.loadPrivate('u-guard'))!.phone, '0500000002');
    });

    test(
      'an officer cannot change their own role or deactivate themselves',
      () async {
        final (b, _, admin) = await _signedIn();
        expect(
          await _error(
            admin.updateUser(_officer, _officer, name: 'x x', role: Role.guard),
          ),
          'אי אפשר לשנות את התפקיד של עצמך.',
        );
        expect(
          await _error(admin.setUserActive(_officer, _officer, false)),
          'אי אפשר להשבית את עצמך.',
        );
        // גם השרת דוחה.
        await expectLater(
          b.setUserActive(
            uid: 'u-officer',
            active: false,
            audit: const AuditWrite(
              action: AuditAction.deactivate,
              actorUid: 'u-officer',
              actorName: 'קב"ט לדוגמה',
              targetUid: 'u-officer',
              targetName: 'קב"ט לדוגמה',
            ),
          ),
          throwsA(isA<DataFailure>()),
        );
        // את השם של עצמו מותר.
        await admin.updateUser(
          _officer,
          _officer,
          name: 'קב"ט ראשי',
          role: Role.officer,
        );
      },
    );

    test('deactivate and reactivate, with audit', () async {
      final (b, _, admin) = await _signedIn();
      await admin.setUserActive(_officer, _guard, false);
      expect((await b.watchProfile('u-guard').first)!.active, isFalse);
      expect(b.auditOnServer.last['action'], 'user.deactivate');
      await admin.setUserActive(_officer, _guard, true);
      expect((await b.watchProfile('u-guard').first)!.active, isTrue);
      expect(b.auditOnServer.last['action'], 'user.activate');
    });
  });

  test('users sorted by name; audit newest first, at most max', () async {
    final (b, _, admin) = await _signedIn();
    final names = (await b.watchUsers().first).map((u) => u.name).toList();
    expect(names, [...names]..sort());
    for (var i = 0; i < 3; i++) {
      await admin.updateUser(_officer, _guard, name: 'שם $i', role: Role.guard);
    }
    final audit = await b.watchAudit(max: 2).first;
    expect(audit.map((a) => a.targetName), ['שם 2', 'שם 1']);
  });
}
