import 'dart:typed_data';

import '../../data/profile.dart';
import '../checklist/shift.dart';
import 'models.dart';

// תיקון דיווח (FR-48, `docs/prd/src/features/report-correction.html`): הלוגיקה
// בלי תצוגה ובלי שרת, כדי שאפשר יהיה לבדוק אותה לבד.

/// "למה מתקנים?" עד 200 תווים (FR-48.7).
const maxReasonLength = 200;

/// עד 20 תיקונים לדיווח, כלומר עד גרסה 21 (FR-48.12). גם הכללים דוחים.
const maxVersion = 21;

/// האם המשתמש יכול לתקן את הדיווח עכשיו, ואם לא, למה (FR-48.1).
enum CorrectAccess {
  allowed,

  /// הדיווח, או תיקון קודם שלו, עוד לא הגיע לשרת.
  pending,

  /// שומר, והלילה של הדיווח עבר.
  nightOver,

  /// שומר, ודיווח של שומר אחר.
  notMine,

  /// כבר תוקן 20 פעמים.
  tooMany,
}

/// [queued]: יש לדיווח תיקון שממתין בתור בטלפון (FR-48.15).
CorrectAccess correctAccess(
  Report r,
  Profile me,
  DateTime now, {
  bool queued = false,
}) {
  if (r.pending || queued) return CorrectAccess.pending;
  if (r.version >= maxVersion) return CorrectAccess.tooMany;
  if (me.isOfficer) return CorrectAccess.allowed;
  if (r.guardUid != me.uid) return CorrectAccess.notMine;
  // אותו גבול שמגדיר לילה ביומן: עד 12:00 בצהריים שאחרי המשמרת.
  return r.shift == shiftKey(now)
      ? CorrectAccess.allowed
      : CorrectAccess.nightOver;
}

/// השורה הקטנה בכרטיס, ליד "תיקון" או במקומו (FR-48.2, S-16). `null` = בלי.
String? correctHint(CorrectAccess a, Profile me) => switch (a) {
  CorrectAccess.allowed when !me.isOfficer => 'אפשר לתקן עד סוף המשמרת.',
  CorrectAccess.nightOver =>
    'אפשר לתקן רק עד סוף הלילה של הדיווח. לתיקון פנו לקב"ט.',
  CorrectAccess.pending => 'אפשר לתקן אחרי שהדיווח נשלח.',
  _ => null,
};

/// הטופס של S-17: מה שאפשר לשנות, התמונות החדשות והסיבה.
class CorrectionDraft {
  const CorrectionDraft({
    required this.note,
    required this.alarm,
    required this.alarmMode,
    this.newPhotos = const [],
    this.reason = '',
  });

  /// הטופס נפתח עם הערכים הנוכחיים (FR-48.4).
  factory CorrectionDraft.of(Report r) => CorrectionDraft(
    note: r.note,
    alarm: r.alarm == true,
    alarmMode: r.alarmMode,
  );

  final String note;
  final bool alarm;
  final AlarmMode? alarmMode;
  final List<DraftPhoto> newPhotos;
  final String reason;

  CorrectionDraft _copy({
    String? note,
    bool? alarm,
    AlarmMode? Function()? alarmMode,
    List<DraftPhoto>? newPhotos,
    String? reason,
  }) => CorrectionDraft(
    note: note ?? this.note,
    alarm: alarm ?? this.alarm,
    alarmMode: alarmMode != null ? alarmMode() : this.alarmMode,
    newPhotos: newPhotos ?? this.newPhotos,
    reason: reason ?? this.reason,
  );

  CorrectionDraft withNote(String note) => _copy(note: note);

  /// כמו בטופס הדיווח: החלפת האזעקה מאפסת את סוג הדריכה (FR-48.5).
  CorrectionDraft withAlarm(bool on) => _copy(alarm: on, alarmMode: () => null);

  CorrectionDraft withAlarmMode(AlarmMode mode) => _copy(alarmMode: () => mode);

  CorrectionDraft withPhotos(List<DraftPhoto> photos) =>
      _copy(newPhotos: photos);

  CorrectionDraft withReason(String reason) => _copy(reason: reason);
}

/// התוכן אחרי התיקון. [added]: התמונות החדשות, אחרי הקיימות.
ReportContent correctedContent(
  Report r,
  CorrectionDraft d, [
  List<ReportPhoto> added = const [],
]) => ReportContent(
  note: d.note.trim(),
  alarm: r.type.alarm != null ? d.alarm : null,
  alarmMode: r.type.alarmModes && d.alarm ? d.alarmMode : null,
  photos: [...r.photos, ...added],
);

final _placeholder = DraftPhoto(bytes: Uint8List(0), w: 0, h: 0);

/// יש בטופס משהו שיאבד בסגירה: שינוי בתוכן, תמונה חדשה או סיבה. לפי זה
/// שואלים לפני סגירה ("חזרה" או לחיצה בחוץ).
bool correctionTouched(Report r, CorrectionDraft d) {
  final start = CorrectionDraft.of(r);
  return d.newPhotos.isNotEmpty ||
      d.reason.trim().isNotEmpty ||
      d.note != start.note ||
      d.alarm != start.alarm ||
      d.alarmMode != start.alarmMode;
}

/// בדיקות לפני שמירה (FR-48.8). מחזיר הודעת שגיאה או `''`.
String validateCorrection(Report r, CorrectionDraft d) {
  // אותן בדיקות של טופס הדיווח, על התוכן החדש. התמונות הקיימות נספרות.
  final content = validateDraft(
    Draft(
      type: r.type,
      note: d.note,
      alarm: d.alarm,
      alarmMode: d.alarmMode,
      photos: List.filled(r.photos.length + d.newPhotos.length, _placeholder),
    ),
  );
  if (content.isNotEmpty) return content;
  if (d.newPhotos.isEmpty && correctedContent(r, d) == r.content) {
    return 'לא שינית כלום.';
  }
  final reason = d.reason.trim();
  if (reason.isEmpty) return 'צריך לכתוב למה מתקנים.';
  if (reason.length > maxReasonLength) {
    return 'הסיבה ארוכה מדי (עד $maxReasonLength תווים).';
  }
  return '';
}

/// ה-batch של FR-48.9: הגרסה הקודמת נשמרת ב-`versions/{n}` כמו שהייתה,
/// והדיווח מקבל את התוכן החדש עם `version = n + 1`. `editedAt` הוא שעת השרת,
/// ונוסף בשכבת הנתונים.
class CorrectionWrite {
  const CorrectionWrite({
    required this.reportId,
    required this.previous,
    required this.next,
    required this.editedBy,
    required this.editedByName,
    required this.editReason,
  });

  /// [server]: הדיווח כמו שהוא בשרת עכשיו, שעליו התיקון נכתב.
  factory CorrectionWrite.of(
    Report server,
    ReportContent next, {
    required Profile by,
    required String reason,
  }) => CorrectionWrite(
    reportId: server.id,
    previous: ReportVersion.current(server),
    next: next,
    editedBy: by.uid,
    editedByName: by.name,
    editReason: reason.trim(),
  );

  final String reportId;

  /// הגרסה שהתיקון מחליף, ונשמרת ב-`versions/{previous.n}`.
  final ReportVersion previous;
  final ReportContent next;
  final String editedBy;
  final String editedByName;
  final String editReason;

  int get version => previous.n + 1;

  /// השדות שמשתנים בדיווח, בלי `editedAt`.
  Map<String, Object?> toUpdate() => {
    ...next.toDoc(),
    'version': version,
    'editedBy': editedBy,
    'editedByName': editedByName,
    'editReason': editReason,
  };
}

/// התיקון [c] כבר שמור: [server] הוא הגרסה שהוא יצר. קורה כשהשרת שמר, אבל
/// התשובה לא הגיעה או שהכתיבה נשלחה פעמיים, ולכן הניסיון הנוסף נדחה (FR-54.14).
bool isSaved(CorrectionWrite c, Report? server) =>
    server != null &&
    server.version == c.version &&
    server.editedBy == c.editedBy &&
    server.editReason == c.editReason &&
    server.content == c.next;

/// שינוי אחד בין שתי גרסאות. [before] ו-[after] `null` כשיש רק תיאור
/// (תמונות שנוספו).
typedef Change = ({String label, String? before, String? after});

String _yesNo(bool? v) => v == true ? 'כן' : 'לא';

String _orDash(String s) => s.isEmpty ? '—' : s;

/// מה השתנה מ-[a] ל-[b] (FR-48.14): ערך ישן מחוק ← ערך חדש.
List<Change> changes(ReportType type, ReportContent a, ReportContent b) {
  final added = b.photos.length - a.photos.length;
  return [
    if (type.alarm case final alarm? when a.alarm != b.alarm)
      (label: alarm, before: _yesNo(a.alarm), after: _yesNo(b.alarm)),
    if (a.alarmMode != b.alarmMode)
      (
        label: 'סוג דריכה',
        before: a.alarmMode?.label ?? '—',
        after: b.alarmMode?.label ?? '—',
      ),
    if (a.note != b.note)
      (label: 'הערה', before: _orDash(a.note), after: _orDash(b.note)),
    if (added > 0)
      (
        label: added == 1 ? 'נוספה תמונה אחת' : 'נוספו $added תמונות',
        before: null,
        after: null,
      ),
  ];
}

/// שורת התוכן של הגרסה המקורית בהיסטוריה (S-18).
String contentSummary(ReportType type, ReportContent c) {
  final n = c.photos.length;
  return [
    if (type.alarm case final alarm?)
      '$alarm: ${_yesNo(c.alarm)}'
          '${c.alarmMode == null ? '' : ' · ${c.alarmMode!.label}'}',
    if (n > 0) n == 1 ? 'תמונה אחת' : '$n תמונות',
    if (c.note.isNotEmpty) '"${c.note}"',
  ].join(' · ');
}

/// גרסה בהיסטוריה, עם מה שהשתנה לעומת הקודמת.
typedef HistoryEntry = ({
  ReportVersion version,
  bool current,
  List<Change> changes,
});

/// כל הגרסאות, מהחדשה לישנה (FR-48.14). [stored]: מ-`versions`, בכל סדר.
/// הגרסה הנוכחית היא הדיווח עצמו.
List<HistoryEntry> history(Report r, List<ReportVersion> stored) {
  final all = [
    ...[
      for (final v in stored)
        if (v.n < r.version) v,
    ]..sort((a, b) => a.n.compareTo(b.n)),
    ReportVersion.current(r),
  ];
  return [
    for (var i = all.length - 1; i >= 0; i--)
      (
        version: all[i],
        current: i == all.length - 1,
        changes: i == 0
            ? const <Change>[]
            : changes(r.type, all[i - 1].content, all[i].content),
      ),
  ];
}
