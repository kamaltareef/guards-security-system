import 'package:cloud_firestore/cloud_firestore.dart';

import '../profile.dart';
import '../repositories.dart';
import 'convert.dart';

/// `users`, `userPrivate` ו-`audit` ב-Firestore.
class FirestoreUsersRepository implements UsersRepository {
  FirestoreUsersRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.doc('users/$uid');
  DocumentReference<Map<String, dynamic>> _private(String uid) =>
      _db.doc('userPrivate/$uid');

  @override
  Stream<Profile?> watchProfile(String uid) => _user(uid)
      .snapshots(includeMetadataChanges: true)
      .map(
        (s) => (
          profile: s.exists ? Profile.fromDoc(uid, docFrom(s.data()!)) : null,
          fromCache: s.metadata.isFromCache,
        ),
      )
      .where((s) => trustProfile(s.profile, fromCache: s.fromCache))
      .map((s) => s.profile)
      .distinct(sameProfile)
      .translateErrors();

  @override
  Stream<List<Profile>> watchUsers() => _db
      .collection('users')
      .orderBy('name')
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs) Profile.fromDoc(d.id, docFrom(d.data())),
        ],
      )
      .translateErrors();

  // מהשרת ולא מהמטמון: בדיקת כפילות, ופרטים שמישהו אחר אולי שינה.
  Future<DocumentSnapshot<Map<String, dynamic>>> _fromServer(
    DocumentReference<Map<String, dynamic>> ref,
  ) => translated(() => ref.get(const GetOptions(source: Source.server)));

  @override
  Future<bool> userExists(String uid) async =>
      (await _fromServer(_user(uid))).exists;

  @override
  Future<UserPrivate?> loadPrivate(String uid) async {
    final d = (await _fromServer(_private(uid))).data();
    if (d == null) return null;
    return UserPrivate(
      idNumber: d['idNumber'] as String,
      phone: d['phone'] as String?,
    );
  }

  @override
  Stream<List<AuditEntry>> watchAudit({int max = 20}) => _db
      .collection('audit')
      .orderBy('at', descending: true)
      .limit(max)
      .snapshots()
      .map(
        (q) => [
          for (final s in q.docs)
            if (docFrom(s.data()) case final d)
              AuditEntry(
                id: s.id,
                action: d['action'] as String? ?? '',
                actorName: d['actorName'] as String? ?? '',
                targetName: d['targetName'] as String? ?? '',
                at: d['at'] as DateTime?,
              ),
        ],
      )
      .translateErrors();

  @override
  Future<void> createUser({
    required String uid,
    required String name,
    required Role role,
    required String createdBy,
    required String idNumber,
    required String phone,
    required AuditWrite audit,
  }) => _commit(audit, (b) {
    b.set(_user(uid), {
      'name': name,
      'role': role.value,
      'active': true,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': createdBy,
    });
    b.set(_private(uid), {'idNumber': idNumber, 'phone': phone});
  });

  @override
  Future<void> updateUser({
    required String uid,
    required String name,
    required Role role,
    String? phone,
    required AuditWrite audit,
  }) => _commit(audit, (b) {
    b.update(_user(uid), {'name': name, 'role': role.value});
    if (phone != null) {
      b.set(_private(uid), {
        'phone': phone.isEmpty ? FieldValue.delete() : phone,
      }, SetOptions(merge: true));
    }
  });

  @override
  Future<void> setUserActive({
    required String uid,
    required bool active,
    required AuditWrite audit,
  }) => _commit(audit, (b) => b.update(_user(uid), {'active': active}));

  /// השינוי ו-`audit` ב-batch אחד (FR-54.9).
  Future<void> _commit(AuditWrite audit, void Function(WriteBatch) write) =>
      translated(() {
        final b = _db.batch();
        write(b);
        b.set(_db.collection('audit').doc(), {
          ...audit.toDoc(),
          'at': FieldValue.serverTimestamp(),
        });
        return b.commit();
      });
}

/// האם להאמין לפרופיל. מהמטמון מאמינים רק למשתמש פעיל: פרופיל שחסר (כניסה
/// ראשונה) או מושבת (אולי הופעל מחדש) מנתק, ולכן מחכים לשרת (FR-54.5).
bool trustProfile(Profile? p, {required bool fromCache}) =>
    !fromCache || (p?.active ?? false);

/// שינוי של metadata בלבד לא משודר שוב.
bool sameProfile(Profile? a, Profile? b) =>
    a?.uid == b?.uid &&
    a?.name == b?.name &&
    a?.role == b?.role &&
    a?.active == b?.active;
