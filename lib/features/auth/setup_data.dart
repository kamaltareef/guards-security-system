import '../../core/ids.dart';
import '../../data/mock/mock_backend.dart' show mockUsers;
import '../../data/profile.dart';
import '../../data/repositories.dart';
import '../admin/users_data.dart';

// הקמת האתר (S-32, FR-54.21 – FR-54.26). בלי Flutter.

/// הודעה אחת לקוד שגוי, מנוצל או שלא הוגדר, כדי לא לגלות מה מהם נכון.
const badSetupCode = 'קוד ההקמה שגוי או שכבר נוצל.';

/// הקוד כמו שהוא שמור (`XXXX-XXXX-XXXX-XXXX`), או `null` אם הוא לא במבנה
/// הזה. מקבל גם אותיות קטנות, ובלי מקפים או עם רווחים.
String? normalizeSetupCode(String raw) {
  final s = raw.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (!RegExp(r'^[A-Z2-9]{16}$').hasMatch(s)) return null;
  return [for (var i = 0; i < 16; i += 4) s.substring(i, i + 4)].join('-');
}

typedef OfficerSetup = ({NewUser user, String code});

/// אותן בדיקות והודעות כמו בטופס הרישום, ואחריהן הקוד. [realProject]: מספרי
/// הבדיקה מפורסמים במאגר, וכל אחד היה יכול להיכנס איתם.
({String err, OfficerSetup? setup}) checkSetup({
  required String name,
  required String idNumber,
  required String phone,
  required String code,
  required bool realProject,
}) {
  final checked = checkNewUser(
    name: name,
    idNumber: idNumber,
    phone: phone,
    role: Role.officer,
  );
  final user = checked.user;
  if (user == null) return (err: checked.err, setup: null);
  if (realProject && mockUsers.any((u) => u.idNumber == user.idNumber)) {
    return (err: 'זה מספר בדיקה שפורסם. צריך מספר אחר.', setup: null);
  }
  if (code.trim().isEmpty) return (err: 'יש להזין קוד הקמה.', setup: null);
  final c = normalizeSetupCode(code);
  if (c == null) return (err: badSetupCode, setup: null);
  return (err: '', setup: (user: user, code: c));
}

/// `errorMessage`, עם ההודעות של ההקמה.
String setupError(Object e) => switch (e) {
  DataFailure(code: 'permission-denied') => badSetupCode,
  DataFailure(code: 'already-exists') =>
    'כבר רשום קב"ט פעיל עם תעודת הזהות הזו. אפשר להיכנס כרגיל.',
  // חשבון קיים עם סיסמה אחרת.
  AuthFailure(code: 'auth/invalid-credential' || 'auth/wrong-password') =>
    accountTaken,
  _ => errorMessage(e),
};

/// בלי קליטה או בלי תשובה מהשרת נכשל, כמו הרישום של הקב"ט ([UserAdmin]).
Future<void> setUpOfficer(
  SetupRepository repo,
  NetworkStatus network,
  OfficerSetup s, {
  Duration timeout = const Duration(minutes: 1),
}) async {
  if (!network.online) throw const AppError(offlineMessage);
  await repo
      .setUpOfficer(
        email: idToEmail(s.user.idNumber),
        password: idToPassword(s.user.idNumber),
        name: s.user.name,
        idNumber: s.user.idNumber,
        phone: s.user.phone,
        code: s.code,
      )
      .timeout(timeout);
}
