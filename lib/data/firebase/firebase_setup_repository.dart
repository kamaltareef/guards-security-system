import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../profile.dart';
import '../repositories.dart';
import 'convert.dart';

/// הקמת האתר מול Firebase, במופע נפרד: כניסה במופע הראשי לפני שיש `users`
/// הייתה מנתקת מיד ("המשתמש לא פעיל").
class FirebaseSetupRepository implements SetupRepository {
  static var _apps = 0;

  @override
  Future<void> setUpOfficer({
    required String email,
    required String password,
    required String name,
    required String idNumber,
    required String phone,
    required String code,
  }) => translated(() async {
    final main = FirebaseFirestore.instance;
    final app = await Firebase.initializeApp(
      name: 'setup-${_apps++}',
      options: Firebase.app().options,
    );
    final db = FirebaseFirestore.instanceFor(app: app);
    try {
      // אותו שרת כמו המופע הראשי (כולל האמולטור), ובלי לשמור כלום בטלפון:
      // הקוד לא נשאר במטמון (FR-54.26).
      db.settings = main.settings.copyWith(persistenceEnabled: false);
      final auth = FirebaseAuth.instanceFor(app: app);
      final uid = await _account(auth, email, password);
      await _register(db, uid, name, idNumber, phone, code);
      await auth.signOut();
    } finally {
      await db.terminate();
      await app.delete();
    }
  });

  /// חשבון חדש, או הקיים (הקמה שנקטעה, או שומר רשום).
  Future<String> _account(
    FirebaseAuth auth,
    String email,
    String password,
  ) async {
    try {
      final c = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return c.user!.uid;
    } on FirebaseAuthException catch (e) {
      if (e.code != 'email-already-in-use') rethrow;
    }
    final c = await auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    return c.user!.uid;
  }

  Future<void> _register(
    FirebaseFirestore db,
    String uid,
    String name,
    String idNumber,
    String phone,
    String code,
  ) async {
    final user = db.doc('users/$uid');
    Future<Profile?> load() async {
      final d = await user.get(const GetOptions(source: Source.server));
      return d.exists ? Profile.fromDoc(uid, docFrom(d.data()!)) : null;
    }

    final before = await load();
    if (_isOfficer(before)) throw const DataFailure('already-exists');
    final now = FieldValue.serverTimestamp();
    final b = db.batch();
    b.update(db.doc('setup/officer'), {
      'entered': code,
      'usedBy': uid,
      'usedAt': now,
    });
    if (before == null) {
      b.set(user, {
        'name': name,
        'role': Role.officer.value,
        'active': true,
        'createdAt': now,
        'createdBy': uid,
      });
      b.set(db.doc('userPrivate/$uid'), {'idNumber': idNumber, 'phone': phone});
    } else {
      b.update(user, {'role': Role.officer.value, 'active': true});
    }
    final audit = AuditWrite(
      action: before == null ? AuditAction.create : AuditAction.update,
      actorUid: uid,
      actorName: before?.name ?? name,
      targetUid: uid,
      targetName: before?.name ?? name,
    );
    b.set(db.collection('audit').doc(), {...audit.toDoc(), 'at': now});
    try {
      await b.commit();
    } on FirebaseException catch (e) {
      // בלי מסמך קוד העדכון נכשל ב-`not-found`. מבחינת מי שמקים זה אותו דבר.
      if (e.code != 'permission-denied' && e.code != 'not-found') rethrow;
      // התשובה הראשונה אבדה והשליחה חזרה: הקוד כבר נוצל, על ידינו.
      if (_isOfficer(await load())) return;
      throw const DataFailure('permission-denied');
    }
  }

  static bool _isOfficer(Profile? p) =>
      p != null && p.active && p.role == Role.officer;
}
