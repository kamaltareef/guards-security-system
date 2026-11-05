// `src/features/checklist/shift.ts` (סעיף 10 בהשלמות).
// משמרת אחת בלילה, 21:00–05:00. משמרת מזוהה לפי תאריך תחילתה (YYYY-MM-DD).
// כל מה שקורה לפני 12:00 בצהריים שייך ללילה של אתמול. לפי השעון המקומי.

const shiftHours = '21:00–05:00';
const _cutoffHour = 12;

String _pad(int n) => n.toString().padLeft(2, '0');

String _toKey(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

// תאריך מקומי בחצות. חשבון ימים דרך `DateTime(y, m, d + n)` ולא `add`,
// כדי ששעון קיץ לא יזיז את התאריך.
DateTime _fromKey(String key) {
  final p = key.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String shiftKey([DateTime? at]) {
  final d = at ?? DateTime.now();
  final day = d.hour < _cutoffHour ? d.day - 1 : d.day;
  return _toKey(DateTime(d.year, d.month, day));
}

String addNights(String key, int n) {
  final d = _fromKey(key);
  return _toKey(DateTime(d.year, d.month, d.day + n));
}

/// `7.10–8.10` (en dash). להציג בכיוון LTR כדי שלא יתהפך בעברית.
String shiftDates(String key) {
  final s = _fromKey(key);
  final e = _fromKey(addNights(key, 1));
  return '${s.day}.${s.month}–${e.day}.${e.month}';
}

const _dayLetters = ['א׳', 'ב׳', 'ג׳', 'ד׳', 'ה׳', 'ו׳', 'ש׳'];

/// היום בשבוע כמו `getDay()`: 0 = ראשון.
int _jsDay(DateTime d) => d.weekday % 7;

/// יום ראשון של השבוע שבו מתחיל הלילה.
String weekStart(String key) {
  final d = _fromKey(key);
  return _toKey(DateTime(d.year, d.month, d.day - _jsDay(d)));
}

/// שבעת הלילות של השבוע, מראשון עד שבת.
List<String> weekNights(String start) =>
    List.generate(7, (i) => addNights(start, i));

/// אות היום ותאריך קצר של תחילת הלילה: `(day: 'ה׳', date: '8.10')`.
({String day, String date}) nightLabel(String key) {
  final d = _fromKey(key);
  return (day: _dayLetters[_jsDay(d)], date: '${d.day}.${d.month}');
}
