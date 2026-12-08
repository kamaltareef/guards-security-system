import 'dart:typed_data';

import '../features/checklist/models.dart';
import '../features/map/models.dart';
import '../features/reports/correction_data.dart';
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

  /// `createUserWithEmailAndPassword` במופע נפרד, כך שהמחובר לא מתחלף. מחזיר
  /// את ה-uid. נכשל עם [AuthFailure] (`auth/email-already-in-use`,
  /// `auth/network-request-failed`).
  Future<String> createAccount(String email, String password);

  /// `signInWithEmailAndPassword` במופע נפרד: ה-uid של חשבון קיים, בלי לנתק את
  /// המחובר. נכשל עם [AuthFailure].
  Future<String> accountUid(String email, String password);
}

/// `users` ו-`userPrivate`.
abstract interface class UsersRepository {
  /// `users/{uid}` בזמן אמת. `null` אם המסמך לא קיים.
  Stream<Profile?> watchProfile(String uid);

  /// `useUsers`: כל המשתמשים, ממוינים לפי שם. רק קב"ט; אחרת שגיאה
  /// (`permission-denied`).
  Stream<List<Profile>> watchUsers();

  /// `getDoc(users/{uid}).exists`, לבדיקת כפילות ברישום.
  Future<bool> userExists(String uid);

  /// `getDoc(userPrivate/{uid})`. רק קב"ט. `null` אם אין מסמך.
  Future<UserPrivate?> loadPrivate(String uid);

  /// `useAudit`: [max] האחרונים, מהחדש לישן. רק קב"ט.
  Stream<List<AuditEntry>> watchAudit({int max = 20});

  /// batch של `users` + `userPrivate` + `audit`, עם `createdAt` ו-`at` של
  /// השרת. מסתיים כשהשרת אישר; בלי קליטה ממתין. דחייה: [DataFailure].
  Future<void> createUser({
    required String uid,
    required String name,
    required Role role,
    required String createdBy,
    required String idNumber,
    required String phone,
    required AuditWrite audit,
  });

  /// batch: `users` (`name`, `role`); אם [phone] לא `null`, `userPrivate` עם
  /// merge (ריק = מחיקת השדה); ו-`audit`.
  Future<void> updateUser({
    required String uid,
    required String name,
    required Role role,
    String? phone,
    required AuditWrite audit,
  });

  /// batch: `users.active` + `audit`.
  Future<void> setUserActive({
    required String uid,
    required bool active,
    required AuditWrite audit,
  });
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

  /// `getDocFromServer(reports/{id})`: הדיווח כמו שהוא בשרת, או `null` אם אין.
  /// בלי קליטה נכשל (`unavailable`). התור בודק כך את הגרסה לפני תיקון.
  Future<Report?> fetchReport(String id);

  /// תיקון (FR-48.9): batch של `reports/{id}/versions/{n}` עם הגרסה הקודמת,
  /// ועדכון הדיווח עם `editedAt` של השרת. נראה מיד אצל המאזינים (`pending`),
  /// ובלי קליטה ממתין. דחייה (גם כשמישהו תיקן בינתיים) מבטלת את הכתיבה
  /// המקומית ונכשלת ב-`permission-denied`.
  Future<void> correctReport(CorrectionWrite c);

  /// `reports/{id}/versions`: הגרסאות הקודמות, בזמן אמת, בכל סדר.
  Stream<List<ReportVersion>> watchVersions(String reportId);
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
