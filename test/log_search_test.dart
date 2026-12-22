import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/features/log/log_data.dart';
import 'package:guards_security_system/features/log/log_search.dart';
import 'package:guards_security_system/features/reports/models.dart';

// PRD-log-search: FR-50.3 – FR-50.16 וסעיף 8.

const _me = Profile(uid: 'me', name: 'שומר א', role: Role.guard, active: true);

Report _r(
  String id, {
  String note = '',
  String shift = '2026-11-04',
  String uid = 'other',
  String name = 'שומר ב',
  ReportType type = ReportType.incident,
  AlarmMode? mode,
  int hour = 22,
  int photos = 0,
  int version = 1,
  String? reason,
}) => Report(
  id: id,
  type: type,
  guardUid: uid,
  guardName: name,
  time: DateTime(2026, 11, 4, hour),
  shift: shift,
  note: note,
  alarm: mode == null ? null : true,
  alarmMode: mode,
  photos: [
    for (var i = 0; i < photos; i++) const ReportPhoto(path: 'p', w: 1, h: 1),
  ],
  pending: false,
  version: version,
  editReason: reason,
);

bool _match(Report r, String q) => matchesReport(r, searchTerms(q), _me);

LogModel _log(
  List<Report> sent, {
  String query = '',
  String night = '2026-11-04',
  ReportType? type,
  String? guard,
  bool photos = false,
  bool edited = false,
}) => buildLog(
  sent: sent,
  outbox: const [],
  profile: _me,
  night: night,
  tonight: '2026-11-07',
  typeFilter: type,
  guardFilter: guard,
  query: query,
  withPhotos: photos,
  editedOnly: edited,
);

void main() {
  group('normalize (section 8)', () {
    test('final letters, niqqud, quotes, case, spaces and bidi marks', () {
      expect(normalizeForSearch('חלון'), 'חלונ');
      expect(normalizeForSearch('שַׁעַר'), 'שער');
      expect(normalizeForSearch('קב״ט'), normalizeForSearch('קב"ט'));
      expect(normalizeForSearch('צ׳ק'), normalizeForSearch("צ'ק"));
      expect(normalizeForSearch('DVR-2'), 'dvr-2');
      expect(normalizeForSearch('  שער \n\t 3  '), 'שער 3');
      expect(normalizeForSearch('\u2066שם\u2069\u200f'), 'שמ');
    });

    test('whitespace-only query is no search (FR-50.2)', () {
      expect(searchTerms('   '), isEmpty);
      expect(searchTerms(' שער  מזרחי '), ['שער', 'מזרחי']);
    });
  });

  group('match (FR-50.3, FR-50.4)', () {
    final r = _r(
      'a',
      note: 'השער המזרחי לא ננעל. הוחלף מנעול',
      type: ReportType.close,
      mode: AlarmMode.full,
      version: 2,
      reason: 'תוקנה השעה',
    );

    test('all words, any order, part of a word', () {
      expect(_match(r, 'מזרחי שער'), isTrue);
      expect(_match(r, 'שער מערבי'), isFalse);
      expect(_match(r, 'מנעו'), isTrue);
    });

    test('searches name, type, alarm mode and edit reason', () {
      expect(_match(r, 'שומר ב'), isTrue);
      expect(_match(r, 'סגירת'), isTrue);
      expect(_match(r, 'דריכה מלאה'), isTrue);
      expect(_match(r, 'תוקנה'), isTrue);
    });

    test('a word only matches inside one field, not across two', () {
      // ההערה מסתיימת ב"מנעול", ואחריה "שומר": אין התאמה ל"מנעולשומר".
      expect(_match(r, 'מנעולשומר'), isFalse);
    });

    test('my report matches "אני"', () {
      expect(_match(_r('m', uid: 'me', name: 'שומר א'), 'אני'), isTrue);
      expect(_match(r, 'אני'), isFalse);
    });

    test('Hebrew with English and quotes (US-SRCH-4)', () {
      expect(_match(_r('d', note: 'המצלמה DVR-2 לא מקליטה'), 'dvr'), isTrue);
      expect(_match(_r('q', note: 'דיבר עם הקב"ט'), 'קב״ט'), isTrue);
      expect(_match(_r('f', note: 'החלונות פתוחים'), 'חלון'), isTrue);
    });
  });

  group('highlight and snippet (FR-50.10)', () {
    test('ranges are in the original text, merged and sorted', () {
      expect(highlightRanges('שערים 1–3, שער 3', searchTerms('שער')), [
        (start: 0, end: 3),
        (start: 11, end: 14),
      ]);
      // הניקוד בתוך ההתאמה נכלל בטווח.
      expect(highlightRanges('שַׁעַר', searchTerms('שער')), [
        (start: 0, end: 6),
      ]);
      expect(highlightRanges('abcd', ['ab', 'bc']), [(start: 0, end: 3)]);
    });

    test('a match near the start keeps the whole note', () {
      final s = noteSnippet('השער המזרחי לא ננעל', searchTerms('מזרחי'))!;
      expect(s.text, 'השער המזרחי לא ננעל');
      expect(s.ranges, [(start: 6, end: 11)]);
    });

    test('a late match starts at a word, with "…"', () {
      const note = 'סיור רגיל בכל המתחם, הכול תקין חוץ מהגדר הדרומית';
      final s = noteSnippet(note, searchTerms('גדר'))!;
      expect(s.text.startsWith('…'), isTrue);
      expect(s.text, contains('מהגדר'));
      final r = s.ranges.single;
      expect(s.text.substring(r.start, r.end), 'גדר');
    });

    test('a short note that fits on one line is not cut', () {
      final s = noteSnippet('South fence cut behind the gate', ['gate'])!;
      expect(s.text, 'South fence cut behind the gate');
    });

    test('an English excerpt gets "…" on its left (LRM)', () {
      const note = 'Checked all buildings and the yard, then the south fence';
      final s = noteSnippet(note, ['fence'])!;
      expect(s.text.startsWith('\u200E…'), isTrue);
      final r = s.ranges.single;
      expect(s.text.substring(r.start, r.end), 'fence');
    });

    test('no match in the note: null', () {
      expect(noteSnippet('שער 3', searchTerms('גדר')), isNull);
    });
  });

  group('the log while searching (FR-50.6 – FR-50.16)', () {
    final week = [
      _r('a', note: 'השער המזרחי נתקע', shift: '2026-11-02', hour: 23),
      _r(
        'b',
        note: 'שערים 1–3 נסגרו',
        shift: '2026-11-05',
        type: ReportType.close,
      ),
      _r(
        'c',
        note: 'השער המזרחי לא ננעל',
        shift: '2026-11-05',
        hour: 23,
        photos: 2,
      ),
      _r(
        'd',
        note: 'תאורה בחניה',
        shift: '2026-11-04',
        uid: 'g3',
        name: 'שומר ג',
      ),
    ];

    test('whole week, grouped by night, newest first', () {
      final m = _log(week, query: 'שער');
      expect(m.searching, isTrue);
      expect([for (final g in m.groups) g.night], ['2026-11-05', '2026-11-02']);
      expect([for (final e in m.groups.first.entries) e.report.id], ['c', 'b']);
      expect([for (final e in m.list) e.report.id], ['c', 'b', 'a']);
      expect(m.resultCount, 3);
    });

    test('the board counts matches (FR-50.8)', () {
      final m = _log(week, query: 'מזרחי');
      expect(m.counts['2026-11-02'], 1);
      expect(m.counts['2026-11-05'], 1);
      expect(m.counts['2026-11-04'], 0);
    });

    test('without search, filters do not change the counts (FR-50.15)', () {
      final m = _log(week, night: '2026-11-05', photos: true);
      expect(m.counts['2026-11-05'], 2);
      expect([for (final e in m.list) e.report.id], ['c']);
      expect(m.nightCount, 2);
    });

    test(
      '"יש תמונות" and "נערך" with search and type (FR-50.12, FR-50.13)',
      () {
        final edited = [
          ...week,
          _r('e', note: 'שער 5', shift: '2026-11-03', version: 2),
        ];
        expect(
          [
            for (final e in _log(edited, query: 'שער', photos: true).list)
              e.report.id,
          ],
          ['c'],
        );
        expect(
          [
            for (final e in _log(edited, query: 'שער', edited: true).list)
              e.report.id,
          ],
          ['e'],
        );
        expect(
          [
            for (final e in _log(
              edited,
              query: 'שער',
              type: ReportType.close,
            ).list)
              e.report.id,
          ],
          ['b'],
        );
      },
    );

    test('guards come from the whole week while searching (FR-50.14)', () {
      final m = _log(week, query: 'ת', night: '2026-11-05');
      expect([for (final g in m.guards) g.uid], containsAll(['other', 'g3']));
      // הלילה 5.11 לבדו: שומר אחד, בלי צ'יפים, ולכן המסנן "כל השומרים".
      expect(_log(week, night: '2026-11-05', guard: 'g3').guardFilter, isNull);
      expect(_log(week, query: 'ת', guard: 'g3').guardFilter, 'g3');
    });

    test('no results: message, clear button and hint (FR-50.16)', () {
      final plain = _log(week, query: 'מצלמה');
      expect(plain.empty, 'לא נמצאו דיווחים שמתאימים לחיפוש בשבוע הזה.');
      expect(plain.clear, 'ניקוי החיפוש והסינון');
      expect(plain.hint, 'אפשר לחפש גם בשבוע הקודם.');
      expect(plain.groups, isEmpty);
      final withFilter = _log(week, query: 'מצלמה', photos: true);
      expect(
        withFilter.empty,
        'לא נמצאו דיווחים שמתאימים לחיפוש ולסינון בשבוע הזה.',
      );
    });

    test('a filter with no results offers "ניקוי הסינון" (FR-50.17)', () {
      final m = _log(week, night: '2026-11-04', edited: true);
      expect(m.empty, 'אין דיווחים שמתאימים לסינון.');
      expect(m.clear, 'ניקוי הסינון');
      expect(m.hint, '');
    });

    test('labels', () {
      expect(resultsLabel(0), 'אין תוצאות');
      expect(resultsLabel(1), 'תוצאה אחת');
      expect(resultsLabel(4), '4 תוצאות');
    });
  });
}
