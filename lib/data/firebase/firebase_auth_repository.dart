import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../repositories.dart';
import 'convert.dart';

/// Firebase Auth. החיבור נשמר בטלפון גם אחרי סגירה (FR-54.4).
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  Stream<String?> uidChanges() =>
      _auth.authStateChanges().map((u) => u?.uid).translateErrors();

  @override
  Future<void> signIn(String email, String password) => translated(
    () => _auth.signInWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> signOut() => translated(_auth.signOut);

  @override
  Future<String> createAccount(String email, String password) => _apart(
    (auth) =>
        auth.createUserWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<String> accountUid(String email, String password) => _apart(
    (auth) => auth.signInWithEmailAndPassword(email: email, password: password),
  );

  static var _apps = 0;

  /// מופע נפרד, כדי שהקב"ט יישאר מחובר (FR-54.6). נסגר בסוף, גם אחרי שגיאה.
  ///
  /// באמולטור לא קוראים כאן ל-`useAuthEmulator`: באנדרואיד ההגדרה של המופע
  /// הראשי חלה על כל מופע עם אותו מפתח API, וקריאה נוספת אחרי שמופע נמחק
  /// נכשלת ("FirebaseApp was deleted"). בדיקות החוזה רושמות כמה שומרים ברצף.
  Future<String> _apart(Future<UserCredential> Function(FirebaseAuth) action) =>
      translated(() async {
        final app = await Firebase.initializeApp(
          name: 'accounts-${_apps++}',
          options: _auth.app.options,
        );
        try {
          final auth = FirebaseAuth.instanceFor(app: app);
          final uid = (await action(auth)).user!.uid;
          await auth.signOut();
          return uid;
        } finally {
          await app.delete();
        }
      });
}
