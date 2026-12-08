import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/features/reports/correction_data.dart';
import 'package:guards_security_system/features/reports/models.dart';

// תיקון דיווח (FR-48): מי יכול, הבדיקות של הטופס, ומה השתנה בין גרסאות.

const _guard = Profile(
  uid: 'u-guard',
  name: 'שומר לדוגמה',
  role: Role.guard,
  active: true,
);
const _other = Profile(
  uid: 'u-guard2',
  name: 'שומר שני',
  role: Role.guard,
  active: true,
);
const _officer = Profile(
  uid: 'u-officer',
  name: 'קב"ט לדוגמה',
  role: Role.officer,
  active: true,
);

const _p1 = ReportPhoto(path: 'reportPhotos/r1-1', w: 10, h: 10);
const _p2 = ReportPhoto(path: 'reportPhotos/r1-2', w: 10, h: 10);

Report _close({
  String note = 'שער 3 נסגר.',
  bool alarm = true,
  AlarmMode? mode = AlarmMode.house2,
  List<ReportPhoto> photos = const [_p1, _p2],
  bool pending = false,
  int version = 1,
  String shift = '2026-12-08',
}) => Report(
  id: 'r1',
  type: ReportType.close,
  guardUid: 'u-guard',
  guardName: 'שומר לדוגמה',
  time: DateTime(2026, 12, 8, 22, 41),
  createdAt: DateTime(2026, 12, 8, 22, 41, 2),
  shift: shift,
  note: note,
  alarm: alarm,
  alarmMode: mode,
  photos: photos,
  pending: pending,
  version: version,
);

Report _incident(String note) => Report(
  id: 'r2',
  type: ReportType.incident,
  guardUid: 'u-guard',
  guardName: 'שומר לדוגמה',
  time: DateTime(2026, 12, 8, 23),
  shift: '2026-12-08',
  note: note,
  alarm: null,
  alarmMode: null,
  photos: const [],
  pending: false,
);

final _tonight = DateTime(2026, 12, 9, 3);
final _nextDay = DateTime(2026, 12, 9, 12, 1);

final _photo = DraftPhoto(bytes: Uint8List(3), w: 4, h: 3);

void main() {
  group('correctAccess', () {
    test('a guard corrects own report until the night ends', () {
      expect(correctAccess(_close(), _guard, _tonight), CorrectAccess.allowed);
      expect(
        correctAccess(_close(), _guard, DateTime(2026, 12, 9, 11, 59)),
        CorrectAccess.allowed,
      );
      expect(
        correctAccess(_close(), _guard, _nextDay),
        CorrectAccess.nightOver,
      );
    });

    test("a guard never corrects another guard's report", () {
      expect(correctAccess(_close(), _other, _tonight), CorrectAccess.notMine);
    });

    test('an officer corrects any report, any time', () {
      expect(
        correctAccess(_close(), _officer, DateTime(2027, 1, 1)),
        CorrectAccess.allowed,
      );
    });

    test('nothing is corrected before it reaches the server', () {
      expect(
        correctAccess(_close(pending: true), _officer, _tonight),
        CorrectAccess.pending,
      );
      expect(
        correctAccess(_close(), _guard, _tonight, queued: true),
        CorrectAccess.pending,
      );
    });

    test('at most 20 corrections', () {
      expect(
        correctAccess(_close(version: 20), _officer, _tonight),
        CorrectAccess.allowed,
      );
      expect(
        correctAccess(_close(version: 21), _officer, _tonight),
        CorrectAccess.tooMany,
      );
    });

    test('hints', () {
      expect(
        correctHint(CorrectAccess.allowed, _guard),
        'אפשר לתקן עד סוף המשמרת.',
      );
      expect(correctHint(CorrectAccess.allowed, _officer), isNull);
      expect(
        correctHint(CorrectAccess.nightOver, _guard),
        'אפשר לתקן רק עד סוף הלילה של הדיווח. לתיקון פנו לקב"ט.',
      );
      expect(
        correctHint(CorrectAccess.pending, _guard),
        'אפשר לתקן אחרי שהדיווח נשלח.',
      );
      expect(correctHint(CorrectAccess.notMine, _guard), isNull);
    });
  });

  test('correctionTouched: anything that closing would lose', () {
    final r = _close();
    final start = CorrectionDraft.of(r);
    expect(correctionTouched(r, start), isFalse);
    expect(correctionTouched(r, start.withReason('  ')), isFalse);
    expect(correctionTouched(r, start.withReason('סיבה')), isTrue);
    expect(correctionTouched(r, start.withNote('שער 3 נסגר')), isTrue);
    expect(correctionTouched(r, start.withAlarm(false)), isTrue);
    expect(correctionTouched(r, start.withAlarmMode(AlarmMode.full)), isTrue);
    expect(correctionTouched(r, start.withPhotos([_photo])), isTrue);
  });

  group('validateCorrection', () {
    test('opens with the current values', () {
      final d = CorrectionDraft.of(_close());
      expect(d.note, 'שער 3 נסגר.');
      expect(d.alarm, isTrue);
      expect(d.alarmMode, AlarmMode.house2);
    });

    test('unchanged: "לא שינית כלום."', () {
      final r = _close();
      expect(
        validateCorrection(r, CorrectionDraft.of(r).withReason('סיבה')),
        'לא שינית כלום.',
      );
      // רווחים בסוף ההערה לא נחשבים שינוי.
      expect(
        validateCorrection(
          r,
          CorrectionDraft.of(r).withNote('שער 3 נסגר.  ').withReason('סיבה'),
        ),
        'לא שינית כלום.',
      );
    });

    test('the reason is required and short', () {
      final r = _close();
      final d = CorrectionDraft.of(r).withAlarmMode(AlarmMode.full);
      expect(validateCorrection(r, d), 'צריך לכתוב למה מתקנים.');
      expect(
        validateCorrection(r, d.withReason('   ')),
        'צריך לכתוב למה מתקנים.',
      );
      expect(
        validateCorrection(r, d.withReason('א' * 201)),
        'הסיבה ארוכה מדי (עד 200 תווים).',
      );
      expect(validateCorrection(r, d.withReason('א' * 200)), '');
    });

    test('the report form checks apply to the new content', () {
      final r = _close();
      // החלפת האזעקה מאפסת את סוג הדריכה (US-COR-1).
      final d = CorrectionDraft.of(r)
          .withAlarm(false)
          .withAlarm(true)
          .withReason('סיבה');
      expect(d.alarmMode, isNull);
      expect(validateCorrection(r, d), 'צריך לבחור איך האזעקה נדרכה.');
      expect(
        validateCorrection(
          _incident('נפל עץ'),
          CorrectionDraft.of(_incident('נפל עץ')).withNote(' ').withReason('ס'),
        ),
        'צריך לכתוב מה קרה.',
      );
    });

    test('existing photos count for close and open', () {
      final r = _close();
      expect(
        validateCorrection(
          r,
          CorrectionDraft.of(r).withNote('').withReason('ס'),
        ),
        '',
      );
    });

    test('adding a photo is a change', () {
      final r = _close();
      expect(
        validateCorrection(
          r,
          CorrectionDraft.of(r).withPhotos([_photo]).withReason('שכחתי'),
        ),
        '',
      );
    });
  });

  test('correctedContent keeps the old photos first', () {
    final r = _close();
    const added = ReportPhoto(path: 'reportPhotos/r1-3', w: 4, h: 3);
    final c = correctedContent(
      r,
      CorrectionDraft.of(r).withNote('  חדש ').withAlarm(false),
      [added],
    );
    expect(c.note, 'חדש');
    expect(c.alarm, isFalse);
    expect(c.alarmMode, isNull);
    expect(c.photos, [_p1, _p2, added]);
    // בסוג בלי אזעקה האזעקה נשארת null.
    expect(
      correctedContent(
        _incident('א'),
        CorrectionDraft.of(_incident('א')).withAlarm(true),
      ).alarm,
      isNull,
    );
  });

  test('CorrectionWrite saves the version it replaces', () {
    final r = _close();
    final w = CorrectionWrite.of(
      r,
      correctedContent(r, CorrectionDraft.of(r).withAlarmMode(AlarmMode.full)),
      by: _officer,
      reason: ' השומר ביקש ',
    );
    expect(w.previous.n, 1);
    expect(w.previous.by, 'u-guard');
    expect(w.previous.at, r.createdAt);
    expect(w.previous.reason, isNull);
    expect(w.previous.content, r.content);
    expect(w.version, 2);
    expect(w.toUpdate(), {
      'note': 'שער 3 נסגר.',
      'alarm': true,
      'alarmMode': 'full',
      'photos': [_p1.toDoc(), _p2.toDoc()],
      'version': 2,
      'editedBy': 'u-officer',
      'editedByName': 'קב"ט לדוגמה',
      'editReason': 'השומר ביקש',
    });
  });

  group('history', () {
    final v1 = ReportVersion(
      n: 1,
      content: _close().content,
      by: 'u-guard',
      byName: 'שומר לדוגמה',
      at: DateTime(2026, 12, 8, 22, 41),
    );
    final now = Report(
      id: 'r1',
      type: ReportType.close,
      guardUid: 'u-guard',
      guardName: 'שומר לדוגמה',
      time: DateTime(2026, 12, 8, 22, 41),
      createdAt: DateTime(2026, 12, 8, 22, 41),
      shift: '2026-12-08',
      note: 'שער 3 נסגר אחרי בדיקה חוזרת.',
      alarm: true,
      alarmMode: AlarmMode.full,
      photos: const [
        _p1,
        _p2,
        ReportPhoto(path: 'reportPhotos/r1-3', w: 1, h: 1),
      ],
      pending: false,
      version: 2,
      editedBy: 'u-officer',
      editedByName: 'קב"ט לדוגמה',
      editedAt: DateTime(2026, 12, 9, 7, 12),
      editReason: 'השומר ביקש',
    );

    test('newest first, with what changed', () {
      final h = history(now, [v1]);
      expect(h.map((e) => e.version.n), [2, 1]);
      expect(h.first.current, isTrue);
      expect(h.first.version.byName, 'קב"ט לדוגמה');
      expect(h.first.version.reason, 'השומר ביקש');
      expect(h.first.changes, [
        (label: 'סוג דריכה', before: 'דרוכה לבית 2', after: 'דריכה מלאה'),
        (
          label: 'הערה',
          before: 'שער 3 נסגר.',
          after: 'שער 3 נסגר אחרי בדיקה חוזרת.',
        ),
        (label: 'נוספה תמונה אחת', before: null, after: null),
      ]);
      expect(h.last.current, isFalse);
      expect(h.last.changes, isEmpty);
    });

    test('a report that was never corrected is its own original', () {
      final h = history(_close(), const []);
      expect(h, hasLength(1));
      expect(h.single.version.n, 1);
      expect(h.single.version.at, DateTime(2026, 12, 8, 22, 41, 2));
    });

    test('versions newer than the report are ignored', () {
      // גרסה שנכתבה בלי שהדיווח התעדכן (לא אמור לקרות) לא מבלבלת.
      final stray = ReportVersion(
        n: 2,
        content: _close().content,
        by: 'x',
        byName: 'x',
        at: DateTime(2026),
      );
      expect(history(_close(), [stray]), hasLength(1));
    });

    test('changes and summaries', () {
      expect(
        changes(
          ReportType.close,
          _close(alarm: true).content,
          _close(alarm: false, mode: null).content,
        ),
        [
          (label: 'אזעקה נדרכה', before: 'כן', after: 'לא'),
          (label: 'סוג דריכה', before: 'דרוכה לבית 2', after: '—'),
        ],
      );
      expect(
        changes(
          ReportType.close,
          _close(photos: const [_p1]).content,
          _close().content,
        ).single.label,
        'נוספה תמונה אחת',
      );
      expect(
        changes(
          ReportType.close,
          _close(photos: const []).content,
          _close().content,
        ).single.label,
        'נוספו 2 תמונות',
      );
      expect(
        contentSummary(ReportType.close, _close().content),
        'אזעקה נדרכה: כן · דרוכה לבית 2 · 2 תמונות · "שער 3 נסגר."',
      );
      expect(contentSummary(ReportType.incident, _incident('').content), '');
    });
  });
}
