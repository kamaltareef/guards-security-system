// תעודת זהות וטלפון, כמו `src/lib/ids.ts` במערכת ה-Web (סעיף 5.3 במפרט).

/// ת.ז ל-9 ספרות, או `null` אם לא תקינה (כולל ספרת ביקורת).
String? normalizeIsraeliId(String? raw) {
  final s = (raw ?? '').replaceAll(RegExp(r'\D'), '');
  if (s.length < 5 || s.length > 9) return null;
  final id = s.padLeft(9, '0');
  var sum = 0;
  for (var i = 0; i < 9; i++) {
    var d = int.parse(id[i]) * (i % 2 + 1);
    if (d > 9) d -= 9;
    sum += d;
  }
  return sum % 10 == 0 ? id : null;
}

// הכניסה היא עם ת.ז בלבד. Firebase Auth דורש אימייל וסיסמה, ולכן שניהם נגזרים
// מהת.ז. זה לא סוד: מה שחוסם גישה הוא `users/{uid}` עם `active`.
String idToEmail(String id) => '$id@guards.invalid';
String idToPassword(String id) => 'pkh-$id';

/// נייד ישראלי כ-10 ספרות (`05XXXXXXXX`), או `null`. מקבל גם `+972` / `972` ומקפים.
String? normalizeIsraeliMobile(String? raw) {
  var s = (raw ?? '').replaceAll(RegExp(r'[^\d+]'), '');
  if (s.startsWith('+972')) {
    s = '0${s.substring(4)}';
  } else if (s.startsWith('972')) {
    s = '0${s.substring(3)}';
  }
  return RegExp(r'^05\d{8}$').hasMatch(s) ? s : null;
}
