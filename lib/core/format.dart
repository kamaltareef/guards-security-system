// `src/lib/format.ts` (סעיף 10 בהשלמות). הפלט כמו `he-IL` בדפדפן.

String _pad(int n) => n.toString().padLeft(2, '0');

/// `4.11.2026`: יום וחודש בלי אפס מוביל, שנה מלאה.
String fmtDate(DateTime d) => '${d.day}.${d.month}.${d.year}';

/// `02:05`: 24 שעות, עם אפס מוביל.
String fmtTime(DateTime d) => '${_pad(d.hour)}:${_pad(d.minute)}';

/// אות ראשונה של השם הפרטי ושל שם המשפחה.
String initials(String name) => name
    .split(' ')
    .where((w) => w.isNotEmpty)
    .take(2)
    .map((w) => String.fromCharCode(w.runes.first))
    .join();

/// `<bdi dir="ltr">`: טווח כמו `7.10–8.10` בתוך טקסט עברי, בלי שיתהפך.
String ltr(String s) => '\u2066$s\u2069';
