import 'dart:async';

import '../../core/ids.dart';
import '../../data/profile.dart';
import '../../data/repositories.dart';

// הלשונית "שומרים" (סעיף 5.9): בדיקת הטפסים, והפעולות של `api.ts`. בלי Flutter.

/// `fmtPhone`: `0501234567` ← `050-1234567`.
/// מספר קצר מדי (נתון לא תקין מהשרת) מוצג כמו שהוא.
String fmtPhone(String p) =>
    p.length <= 3 ? p : '${p.substring(0, 3)}-${p.substring(3)}';

/// השם הכי ארוך שה-Rules מקבלים (`validProfile`). השדות לא מקבלים יותר.
const maxNameLength = 60;

/// שגיאה עם הודעה בעברית שמוצגת כמו שהיא (`AppError`).
class AppError implements Exception {
  const AppError(this.message);

  final String message;

  @override
  String toString() => 'AppError($message)';
}

const accountTaken =
    'כבר קיים חשבון כניסה לתעודת הזהות הזו, ואי אפשר להשתמש בו. '
    'פנו למי שמתחזק את המערכת.';

const offlineMessage = 'אין חיבור לרשת. נסו שוב כשיש קליטה.';

/// `errorMessage`.
String errorMessage(Object e) {
  if (e is AppError) return e.message;
  // אחרי דקה בלי תשובה מהשרת (החלטה שלנו; במקור ממתין בלי סוף).
  if (e is TimeoutException) return offlineMessage;
  final code = switch (e) {
    DataFailure(:final code) => code,
    AuthFailure(:final code) => code,
    _ => '',
  };
  if (code.endsWith('unavailable') || code == 'auth/network-request-failed') {
    return offlineMessage;
  }
  if (code == 'permission-denied') return 'אין הרשאה לפעולה הזו.';
  return 'משהו השתבש. נסו שוב.';
}

typedef NewUser = ({String name, String idNumber, String phone, Role role});

/// בדיקת טופס הרישום, לפי הסדר: שם, ת.ז, טלפון (חובה).
({String err, NewUser? user}) checkNewUser({
  required String name,
  required String idNumber,
  required String phone,
  required Role role,
}) {
  final n = name.trim();
  final id = normalizeIsraeliId(idNumber);
  final mobile = normalizeIsraeliMobile(phone);
  if (n.length < 2) return (err: 'יש להזין שם מלא.', user: null);
  if (id == null) return (err: 'מספר תעודת הזהות לא תקין.', user: null);
  if (mobile == null) {
    return (err: 'מספר הנייד לא תקין (05X-XXXXXXX).', user: null);
  }
  return (err: '', user: (name: n, idNumber: id, phone: mobile, role: role));
}

/// האם הטלפון בכרטיס שונה מהשמור. לפי נרמול, כך ש-`050-1234567` ו-
/// `0501234567` זהים (פער 37).
bool phoneChanged(String input, String saved) =>
    (normalizeIsraeliMobile(input) ?? input.trim()) != saved;

/// "שמירת שינויים" מוצג רק כשיש שינוי.
bool cardChanged(
  Profile user, {
  required String name,
  required Role role,
  required String phone,
  required String savedPhone,
}) =>
    name.trim() != user.name ||
    role != user.role ||
    phoneChanged(phone, savedPhone);

/// בדיקת הכרטיס לפני שמירה. טלפון ריק מותר, והוא מוחק את השדה.
String checkEdit({required String name, required String phone}) {
  if (name.trim().length < 2) return 'יש להזין שם מלא.';
  if (phone.trim().isNotEmpty && normalizeIsraeliMobile(phone) == null) {
    return 'מספר הנייד לא תקין (05X-XXXXXXX).';
  }
  return '';
}

/// הפעולות של הקב"ט על משתמשים (`api.ts`). רצות באפליקציה עצמה, וה-Rules
/// אוכפים את ההרשאות.
class UserAdmin {
  UserAdmin({
    required this.auth,
    required this.users,
    required this.network,
    this.timeout = const Duration(minutes: 1),
  });

  final AuthRepository auth;
  final UsersRepository users;
  final NetworkStatus network;

  /// בלי תשובה מהשרת מוותרים אחרי [timeout] (במקור ממתין בלי סוף).
  final Duration timeout;

  void _requireOnline() {
    if (!network.online) throw const AppError(offlineMessage);
  }

  AuditWrite _audit(
    Profile actor,
    AuditAction action,
    String targetUid,
    String targetName,
  ) => AuditWrite(
    action: action,
    actorUid: actor.uid,
    actorName: actor.name,
    targetUid: targetUid,
    targetName: targetName,
  );

  /// `authAccountFor`: חשבון הכניסה לת.ז. אם כבר יש (רישום קודם שנקטע), משתמשים
  /// בו.
  Future<String> _accountFor(String idNumber) async {
    final email = idToEmail(idNumber);
    final password = idToPassword(idNumber);
    try {
      return await auth.createAccount(email, password);
    } on AuthFailure catch (e) {
      if (e.code != 'auth/email-already-in-use') rethrow;
    }
    try {
      return await auth.accountUid(email, password);
    } on AuthFailure {
      throw const AppError(accountTaken);
    }
  }

  /// `createUser`: מרגע זה המשתמש נכנס עם הת.ז.
  Future<void> createUser(Profile actor, NewUser u) => _limit(() async {
    _requireOnline();
    final uid = await _accountFor(u.idNumber);
    if (await users.userExists(uid)) {
      throw const AppError('כבר רשום משתמש עם תעודת הזהות הזו.');
    }
    await users.createUser(
      uid: uid,
      name: u.name,
      role: u.role,
      createdBy: actor.uid,
      idNumber: u.idNumber,
      phone: u.phone,
      audit: _audit(actor, AuditAction.create, uid, u.name),
    );
  });

  /// `updateUser`. [phone]: `null` = בלי שינוי, ריק = מחיקה.
  Future<void> updateUser(
    Profile actor,
    Profile target, {
    required String name,
    required Role role,
    String? phone,
  }) => _limit(() async {
    _requireOnline();
    if (target.uid == actor.uid && role != target.role) {
      throw const AppError('אי אפשר לשנות את התפקיד של עצמך.');
    }
    await users.updateUser(
      uid: target.uid,
      name: name,
      role: role,
      phone: phone,
      audit: _audit(actor, AuditAction.update, target.uid, name),
    );
  });

  /// `setUserActive`: השבתה חוסמת מיד, והמשתמש מתנתק.
  Future<void> setUserActive(Profile actor, Profile target, bool active) =>
      _limit(() async {
        _requireOnline();
        if (target.uid == actor.uid) {
          throw const AppError('אי אפשר להשבית את עצמך.');
        }
        await users.setUserActive(
          uid: target.uid,
          active: active,
          audit: _audit(
            actor,
            active ? AuditAction.activate : AuditAction.deactivate,
            target.uid,
            target.name,
          ),
        );
      });

  Future<void> _limit(Future<void> Function() action) =>
      action().timeout(timeout);
}
