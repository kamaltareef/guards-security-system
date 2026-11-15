import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/repositories.dart';

void main() {
  test('Role.parse knows only the two stored values', () {
    expect(Role.parse('guard'), Role.guard);
    expect(Role.parse('officer'), Role.officer);
    expect(Role.parse('admin'), isNull);
    expect(Role.parse(null), isNull);
    expect(Role.parse(1), isNull);
    expect(Role.guard.label, 'שומר');
    expect(Role.officer.label, 'קב"ט');
  });

  group('Profile.fromDoc', () {
    test('a full document', () {
      final p = Profile.fromDoc('u1', {
        'name': 'דנה',
        'role': 'officer',
        'active': true,
      });
      expect((p.uid, p.name, p.role), ('u1', 'דנה', Role.officer));
      expect(p.active, isTrue);
      expect(p.isOfficer, isTrue);
    });

    test('missing or wrong fields never grant access', () {
      // תפקיד לא מוכר הוא שומר, ו-`active` הוא true רק אם הערך בדיוק true.
      final p = Profile.fromDoc('u1', {'role': 'root', 'active': 'true'});
      expect(p.name, '');
      expect(p.role, Role.guard);
      expect(p.isOfficer, isFalse);
      expect(p.active, isFalse);
      expect(Profile.fromDoc('u1', {'active': 1}).active, isFalse);
      expect(Profile.fromDoc('u1', const {}).active, isFalse);
    });
  });

  test('copyWith changes only what was given', () {
    const p = Profile(uid: 'u', name: 'א', role: Role.guard, active: true);
    final q = p.copyWith(name: 'ב', active: false);
    expect((q.uid, q.name, q.role, q.active), ('u', 'ב', Role.guard, false));
    final r = p.copyWith(role: Role.officer);
    expect((r.name, r.role, r.active), ('א', Role.officer, true));
  });

  test('AuditWrite.toDoc uses the field names of the rules', () {
    const w = AuditWrite(
      action: AuditAction.deactivate,
      actorUid: 'a',
      actorName: 'קב"ט',
      targetUid: 't',
      targetName: 'שומר',
    );
    expect(w.toDoc(), {
      'action': 'user.deactivate',
      'actorUid': 'a',
      'actorName': 'קב"ט',
      'targetUid': 't',
      'targetName': 'שומר',
    });
  });

  test('AuditAction values match firestore.rules', () {
    expect(AuditAction.values.map((a) => a.value), [
      'user.create',
      'user.update',
      'user.deactivate',
      'user.activate',
    ]);
  });

  test('AuditEntry.actionLabel falls back to the raw action', () {
    AuditEntry e(String action) =>
        AuditEntry(id: '1', action: action, actorName: 'a', targetName: 't');
    expect(e('user.create').actionLabel, 'רישום');
    expect(e('user.update').actionLabel, 'עדכון פרטים');
    expect(e('user.deactivate').actionLabel, 'השבתה');
    expect(e('user.activate').actionLabel, 'הפעלה מחדש');
    expect(e('user.delete').actionLabel, 'user.delete');
  });

  test('failures print their code', () {
    expect('${const AuthFailure('auth/x')}', 'AuthFailure(auth/x)');
    expect('${const DataFailure('unavailable')}', 'DataFailure(unavailable)');
    expect(const UserPrivate(idNumber: '000000018').phone, isNull);
  });
}
