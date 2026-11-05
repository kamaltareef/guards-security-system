import '../features/map/models.dart';
import 'profile.dart';

// הממשקים שהמסכים מדברים איתם. בינתיים יש להם מימוש מדומה (`mock/`), ובהמשך
// מימוש של Firebase. המסכים לא יודעים מי מהם פועל (`providers.dart`).

/// שגיאת כניסה, עם הקוד של Firebase Auth (למשל `auth/invalid-credential`).
class AuthFailure implements Exception {
  const AuthFailure(this.code);

  final String code;

  @override
  String toString() => 'AuthFailure($code)';
}

/// Firebase Auth.
abstract interface class AuthRepository {
  /// `onAuthStateChanged`: ה-uid של המחובר, או `null`. משדר מיד את המצב הנוכחי.
  Stream<String?> uidChanges();

  /// `signInWithEmailAndPassword`. נכשל עם [AuthFailure].
  Future<void> signIn(String email, String password);

  Future<void> signOut();
}

/// `users` ו-`userPrivate`.
abstract interface class UsersRepository {
  /// `users/{uid}` בזמן אמת. `null` אם המסמך לא קיים.
  Stream<Profile?> watchProfile(String uid);
}

/// `maps/site`, `mapImages`, `areas`, `layers` ו-`points`.
abstract interface class MapRepository {
  Stream<MapData> watchMap();
}
