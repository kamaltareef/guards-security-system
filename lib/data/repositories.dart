import 'dart:typed_data';

import '../features/checklist/models.dart';
import '../features/map/models.dart';
import '../features/reports/models.dart';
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
  /// כל נתוני המפה בזמן אמת. כתיבה של נקודה נראית מיד (המטמון של Firestore).
  Stream<MapData> watchMap();

  /// `doc(collection(db, 'points')).id`: 20 אותיות וספרות, בלי רשת.
  String newPointId();

  /// `setDoc(points/{id})`: `set` מלא, עם `updatedAt` של השרת. רק קב"ט.
  /// נראה מיד אצל המאזינים, ומסתיים כשהשרת אישר; בלי קליטה ממתין. דחייה של
  /// השרת מבטלת את הכתיבה המקומית ונכשלת עם [DataFailure].
  Future<void> setPoint(String id, PointWrite point);

  /// `deleteDoc(points/{id})`. רק קב"ט. כמו [setPoint].
  Future<void> deletePoint(String id);
}

/// שגיאה של Firestore, עם הקוד שלו (`permission-denied`, `unavailable`,
/// `not-found`).
class DataFailure implements Exception {
  const DataFailure(this.code);

  final String code;

  @override
  String toString() => 'DataFailure($code)';
}

/// `reports` ו-`reportPhotos`. מתנהג כמו Firestore עם המטמון בטלפון: כתיבה
/// נראית מיד אצל המאזינים (`pending`), ובלי קליטה ממתינה עד שהיא חוזרת.
abstract interface class ReportsRepository {
  /// `doc(collection(db, 'reports')).id`: 20 אותיות וספרות, בלי רשת.
  String newReportId();

  /// `useShiftReports`: כל הדיווחים בטווח לילות (כולל), ממוינים לפי `shift`.
  Stream<List<Report>> watchShiftReports(String from, String to);

  /// `setDoc(reportPhotos/{reportId}-{n})`. בלי קליטה ממתין בלי סוף.
  Future<void> setPhoto(
    String path, {
    required String reportId,
    required String guardUid,
    required Uint8List data,
  });

  /// `getDocFromServer(reports/{id}).exists`. בלי קליטה נכשל (`unavailable`).
  Future<bool> reportExistsOnServer(String id);

  /// batch של הדיווח והסימון, עם `createdAt` / `at` של השרת. מסתיים כשהשרת
  /// אישר; בלי קליטה ממתין. דחייה של השרת מבטלת את הכתיבה המקומית.
  Future<void> commitReport(ReportWrite report, {CheckWrite? check});

  /// הבתים של `reportPhotos/...` (`loadPhoto`).
  Future<Uint8List> loadPhoto(String path);
}

/// `checklist/main` ו-`checks`.
abstract interface class ChecklistRepository {
  /// הרשימה, או ברירת המחדל כל עוד הקב"ט לא שמר (וגם בשגיאה).
  Stream<ChecklistTemplate> watchTemplate();

  /// `saveTemplate`: `setDoc(checklist/main)` עם `updatedBy` ו-`updatedAt` של
  /// השרת. רק קב"ט. בלי קליטה ממתין בלי סוף, כמו Firestore.
  Future<void> saveTemplate(List<ChecklistItem> items, {required String by});

  /// `useChecks`: הסימונים של משמרת, מכל השומרים, ממוינים לפי זמן. סימון
  /// שעוד לא הגיע לשרת מסומן `pending`.
  Stream<List<Check>> watchChecks(String shift);

  /// `markDone`: סימון בלי דיווח, עם `at` של השרת. נראה מיד אצל המאזינים,
  /// ומסתיים כשהשרת אישר; בלי קליטה ממתין.
  Future<void> commitCheck(CheckWrite check);
}

/// `online.ts`: האם יש רשת במכשיר.
abstract interface class NetworkStatus {
  bool get online;

  /// משדר את המצב הנוכחי, ואחר כך כל שינוי.
  Stream<bool> onlineChanges();
}
