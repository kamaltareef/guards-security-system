import '../../data/profile.dart';
import '../reports/models.dart';

// חיפוש ביומן (PRD-log-search, FR-50.3 – FR-50.5 וסעיף 8): נרמול של טקסט,
// התאמה של כמה מילים, ומיקומי ההדגשה. בלי תצוגה, כדי שאפשר לבדוק לבד.

/// אורך מקסימלי של מה שמקלידים בשדה (FR-50.1).
const searchMaxLength = 50;

const _finals = {'ך': 'כ', 'ם': 'מ', 'ן': 'נ', 'ף': 'פ', 'ץ': 'צ'};
const _quotes = {'״': '"', '“': '"', '”': '"', '׳': "'", '‘': "'", '’': "'"};

bool _isMark(int c) => c >= 0x0591 && c <= 0x05C7;

bool _isBidi(int c) =>
    c == 0x200E ||
    c == 0x200F ||
    (c >= 0x202A && c <= 0x202E) ||
    (c >= 0x2066 && c <= 0x2069);

bool _isSpace(int c) =>
    c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0xA0;

/// טקסט מנורמל, ולכל תו בו המיקום של התו המקורי שממנו בא.
typedef Normalized = ({String text, List<int> source});

/// הנרמול של סעיף 8: אותיות סופיות כרגילות, בלי ניקוד ותווי כיוון, מירכאות
/// וגרש בצורה אחת, אנגלית באותיות קטנות, וכל רצף רווחים כרווח אחד (בלי רווח
/// בהתחלה ובסוף).
Normalized normalizeWithSource(String s) {
  final out = StringBuffer();
  final source = <int>[];
  var pendingSpace = false;
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    if (_isMark(c) || _isBidi(c)) continue;
    if (_isSpace(c)) {
      pendingSpace = source.isNotEmpty;
      continue;
    }
    if (pendingSpace) {
      out.write(' ');
      source.add(i);
      pendingSpace = false;
    }
    final ch = s[i];
    final mapped = (_finals[ch] ?? _quotes[ch] ?? ch).toLowerCase();
    for (var k = 0; k < mapped.length; k++) {
      out.write(mapped[k]);
      source.add(i);
    }
  }
  return (text: out.toString(), source: source);
}

String normalizeForSearch(String s) => normalizeWithSource(s).text;

/// המילים של החיפוש, מנורמלות. ריק = אין חיפוש (FR-50.2).
List<String> searchTerms(String query) {
  final n = normalizeForSearch(query);
  return n.isEmpty ? const [] : n.split(' ');
}

// הטקסט המנורמל של כל דיווח מחושב פעם אחת (NFR-SRCH-2). דיווח חדש מהשרת הוא
// אובייקט חדש, ולכן תיקון מחושב מחדש.
final _haystacks = Expando<String>('log-search');

/// כל השדות שבהם מחפשים (FR-50.3), מנורמלים ומופרדים ברווח.
String _haystack(Report r) => _haystacks[r] ??= normalizeForSearch(
  [
    r.note,
    r.guardName,
    r.type.label,
    r.alarmMode?.label ?? '',
    r.editReason ?? '',
  ].join(' '),
);

/// האם [r] מתאים לכל המילים (FR-50.4). דיווח של [profile] מתאים גם ל"אני".
bool matchesReport(Report r, List<String> terms, Profile profile) {
  if (terms.isEmpty) return true;
  final h = r.guardUid == profile.uid ? '${_haystack(r)} אני' : _haystack(r);
  return terms.every(h.contains);
}

/// טווח בטקסט המקורי: `[start, end)`.
typedef MatchRange = ({int start, int end});

/// כל המקומות ב-[text] (המקורי) שבהם מופיעה אחת המילים, ממוינים ומאוחדים.
List<MatchRange> highlightRanges(String text, List<String> terms) {
  if (terms.isEmpty || text.isEmpty) return const [];
  final n = normalizeWithSource(text);
  final found = <MatchRange>[];
  for (final term in terms) {
    var from = 0;
    while (true) {
      final at = n.text.indexOf(term, from);
      if (at < 0) break;
      final last = at + term.length - 1;
      found.add((start: n.source[at], end: n.source[last] + 1));
      from = at + 1;
    }
  }
  found.sort((a, b) => a.start.compareTo(b.start));
  final merged = <MatchRange>[];
  for (final r in found) {
    if (merged.isNotEmpty && r.start <= merged.last.end) {
      final prev = merged.removeLast();
      merged.add((start: prev.start, end: r.end > prev.end ? r.end : prev.end));
    } else {
      merged.add(r);
    }
  }
  return merged;
}

/// כמה תווים להשאיר לפני ההתאמה הראשונה בקטע של ההערה.
const _snippetLead = 14;

/// התאמה שנגמרת עד כאן נראית בשורה גם בלי לחתוך (שורה בטלפון: כ-40 תווים).
const _visibleChars = 36;

bool _startsLtr(String s) {
  for (final c in s.runes) {
    if (c >= 0x0590 && c <= 0x05FF) return false;
    if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) return true;
  }
  return false;
}

/// הקטע של ההערה להצגה בשורה (FR-50.10): מתחיל קצת לפני ההתאמה הראשונה,
/// בתחילת מילה, עם "…" אם נחתך. [ranges] מוזזים לקטע. בלי התאמה: `null`.
({String text, List<MatchRange> ranges})? noteSnippet(
  String note,
  List<String> terms,
) {
  final ranges = highlightRanges(note, terms);
  if (ranges.isEmpty) return null;
  var start = ranges.first.start - _snippetLead;
  if (start <= 0 || ranges.first.end <= _visibleChars) {
    return (text: note, ranges: ranges);
  }
  // מתחילים במילה שלמה: אחרי הרווח הראשון בתוך הקטע, אם יש כזה לפני ההתאמה.
  final space = note.indexOf(RegExp(r'\s'), start);
  if (space >= 0 && space < ranges.first.start) start = space + 1;
  // בשורה מימין לשמאל, "…" לפני טקסט באנגלית היה מופיע בצד הלא נכון. LRM
  // מצרף אותו לטקסט באנגלית, משמאלו.
  final prefix = _startsLtr(note.substring(start)) ? '\u200E…' : '…';
  final shift = start - prefix.length;
  return (
    text: '$prefix${note.substring(start)}',
    ranges: [
      for (final r in ranges) (start: r.start - shift, end: r.end - shift),
    ],
  );
}

/// "תוצאה אחת" / "{N} תוצאות" / "אין תוצאות" (FR-50.7).
String resultsLabel(int n) => switch (n) {
  0 => 'אין תוצאות',
  1 => 'תוצאה אחת',
  _ => '$n תוצאות',
};
