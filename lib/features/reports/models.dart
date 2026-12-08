import 'dart:typed_data';
import 'dart:ui' show Color;

// `src/features/reports/types.ts` ו-`data.ts` (סעיף 5.6 במפרט), ו-`reports/{id}`
// בחלק 4. שמות השדות והערכים זהים למפרט.

/// עד כמה תמונות בדיווח. ה-Rules מתירים 20; אצלנו 15 (החלטת המשתמש, פער 19).
const maxPhotos = 15;

/// אחרי "אזעקה נדרכה" בסגירת שערים: מה נדרך. `ALARM_MODES`, לפי `ALARM_MODE_ORDER`.
enum AlarmMode {
  full('full', 'דריכה מלאה'),
  house2('house2', 'דרוכה לבית 2'),
  house1('house1', 'דרוכה לבית 1');

  const AlarmMode(this.value, this.label);

  final String value;
  final String label;

  static AlarmMode? parse(Object? v) {
    for (final m in values) {
      if (m.value == v) return m;
    }
    return null;
  }
}

/// `REPORT_TYPES`, לפי `TYPE_ORDER`.
enum ReportType {
  close(
    'close',
    'סגירת שערים',
    Color(0xFF2B74D0),
    'lock',
    photos: true,
    alarm: 'אזעקה נדרכה',
    alarmModes: true,
  ),
  open(
    'open',
    'פתיחת שערים',
    Color(0xFF1F8A50),
    'unlock',
    photos: true,
    alarm: 'אזעקה נוטרלה',
  ),
  patrol('patrol', 'סיור', Color(0xFF55687A), 'walk', photos: false),
  incident('incident', 'אירוע חריג', Color(0xFFD93A3F), 'alert', photos: true),
  problem('problem', 'בעיה / תקלה', Color(0xFFC9771A), 'wrench', photos: true);

  const ReportType(
    this.value,
    this.label,
    this.color,
    this.icon, {
    required this.photos,
    this.alarm,
    this.alarmModes = false,
  });

  final String value;
  final String label;
  final Color color;
  final String icon;
  final bool photos;

  /// תווית תיבת הסימון של האזעקה, לסוגים שיש בהם.
  final String? alarm;

  /// אחרי סימון האזעקה בוחרים גם סוג דריכה.
  final bool alarmModes;

  /// באירוע ובתקלה ההערה חובה, והתמונות רשות.
  bool get noteRequired => this == incident || this == problem;

  static ReportType? parse(Object? v) {
    for (final t in values) {
      if (t.value == v) return t;
    }
    return null;
  }
}

/// `{path, w, h}`. `path` הוא נתיב המסמך ב-`reportPhotos`.
class ReportPhoto {
  const ReportPhoto({required this.path, required this.w, required this.h});

  final String path;
  final int w;
  final int h;

  Map<String, Object?> toDoc() => {'path': path, 'w': w, 'h': h};

  factory ReportPhoto.fromDoc(Map<String, Object?> d) => ReportPhoto(
    path: d['path'] as String,
    w: (d['w'] as num).toInt(),
    h: (d['h'] as num).toInt(),
  );

  @override
  bool operator ==(Object other) =>
      other is ReportPhoto &&
      other.path == path &&
      other.w == w &&
      other.h == h;

  @override
  int get hashCode => Object.hash(path, w, h);
}

/// `reportPhotos/{reportId}-{n}`, ו-`n` מתחיל ב-1.
String photoPath(String reportId, int i) => 'reportPhotos/$reportId-${i + 1}';

/// דיווח כפי שנקרא מ-`reports/{id}`.
class Report {
  const Report({
    required this.id,
    required this.type,
    required this.guardUid,
    required this.guardName,
    required this.time,
    required this.shift,
    required this.note,
    required this.alarm,
    required this.alarmMode,
    required this.photos,
    required this.pending,
    this.createdAt,
    this.version = 1,
    this.editedBy,
    this.editedByName,
    this.editedAt,
    this.editReason,
    this.patrolId,
  });

  final String id;
  final ReportType type;
  final String guardUid;
  final String guardName;

  /// `clientTime`: מתי השומר שלח. לפיו ממיינים ומציגים.
  final DateTime time;

  /// `createdAt`: שעת השרת. חסר בדיווח שעוד לא הגיע לשרת.
  final DateTime? createdAt;

  /// מספר הגרסה (FR-48). חסר במסמך = 1, דיווח שלא תוקן.
  final int version;

  /// מי תיקן אחרון, מתי ולמה. רק אחרי תיקון.
  final String? editedBy;
  final String? editedByName;
  final DateTime? editedAt;
  final String? editReason;

  /// דיווח סיור מתועד: הסיור שמאחוריו (`patrols/{id}`, FR-43.18).
  final String? patrolId;

  bool get edited => version > 1;

  /// התוכן שתיקון יכול לשנות.
  ReportContent get content => ReportContent(
    note: note,
    alarm: alarm,
    alarmMode: alarmMode,
    photos: photos,
  );

  /// `YYYY-MM-DD` של תחילת הלילה.
  final String shift;
  final String note;
  final bool? alarm;

  /// רק בסגירת שערים כשהאזעקה נדרכה. חסר בדיווחים ישנים.
  final AlarmMode? alarmMode;
  final List<ReportPhoto> photos;

  /// נשמר במכשיר ועוד לא הגיע לשרת (`hasPendingWrites`).
  final bool pending;

  factory Report.fromDoc(
    String id,
    Map<String, Object?> d, {
    required bool pending,
  }) => Report(
    id: id,
    type: ReportType.parse(d['type']) ?? ReportType.patrol,
    guardUid: d['guardUid'] as String? ?? '',
    guardName: d['guardName'] as String? ?? '',
    time: d['clientTime'] as DateTime,
    shift: d['shift'] as String? ?? '',
    note: d['note'] as String? ?? '',
    alarm: d['alarm'] as bool?,
    alarmMode: AlarmMode.parse(d['alarmMode']),
    photos: [
      for (final p in (d['photos'] as List?) ?? const [])
        ReportPhoto.fromDoc((p as Map).cast<String, Object?>()),
    ],
    pending: pending,
    createdAt: d['createdAt'] as DateTime?,
    version: (d['version'] as num?)?.toInt() ?? 1,
    editedBy: d['editedBy'] as String?,
    editedByName: d['editedByName'] as String?,
    editedAt: d['editedAt'] as DateTime?,
    editReason: d['editReason'] as String?,
    patrolId: d['patrolId'] as String?,
  );
}

/// מה שתיקון משנה בדיווח, ומה שנשמר בכל גרסה (`reports/{id}/versions/{n}`).
class ReportContent {
  const ReportContent({
    required this.note,
    required this.alarm,
    required this.alarmMode,
    required this.photos,
  });

  final String note;
  final bool? alarm;
  final AlarmMode? alarmMode;
  final List<ReportPhoto> photos;

  Map<String, Object?> toDoc() => {
    'note': note,
    'alarm': alarm,
    'alarmMode': alarmMode?.value,
    'photos': [for (final p in photos) p.toDoc()],
  };

  factory ReportContent.fromDoc(Map<String, Object?> d) => ReportContent(
    note: d['note'] as String? ?? '',
    alarm: d['alarm'] as bool?,
    alarmMode: AlarmMode.parse(d['alarmMode']),
    photos: [
      for (final p in (d['photos'] as List?) ?? const [])
        ReportPhoto.fromDoc((p as Map).cast<String, Object?>()),
    ],
  );

  @override
  bool operator ==(Object other) =>
      other is ReportContent &&
      other.note == note &&
      other.alarm == alarm &&
      other.alarmMode == alarmMode &&
      _samePhotos(other.photos, photos);

  @override
  int get hashCode => Object.hash(note, alarm, alarmMode, photos.length);
}

bool _samePhotos(List<ReportPhoto> a, List<ReportPhoto> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// `reports/{id}/versions/{n}`: גרסה קודמת של דיווח, כמו שהייתה, ומי יצר
/// אותה. בגרסה 1 זה השומר ו-`createdAt`, ובלי סיבה.
class ReportVersion {
  const ReportVersion({
    required this.n,
    required this.content,
    required this.by,
    required this.byName,
    required this.at,
    this.reason,
  });

  final int n;
  final ReportContent content;
  final String by;
  final String byName;
  final DateTime at;
  final String? reason;

  Map<String, Object?> toDoc() => {
    ...content.toDoc(),
    'by': by,
    'byName': byName,
    'at': at,
    'reason': ?reason,
  };

  factory ReportVersion.fromDoc(int n, Map<String, Object?> d) => ReportVersion(
    n: n,
    content: ReportContent.fromDoc(d),
    by: d['by'] as String? ?? '',
    byName: d['byName'] as String? ?? '',
    at: d['at'] as DateTime,
    reason: d['reason'] as String?,
  );

  /// הגרסה הנוכחית של [r], בצורה של גרסה: מי יצר אותה ומתי.
  factory ReportVersion.current(Report r) => ReportVersion(
    n: r.version,
    content: r.content,
    by: r.edited ? r.editedBy ?? '' : r.guardUid,
    byName: r.edited ? r.editedByName ?? '' : r.guardName,
    at: (r.edited ? r.editedAt : r.createdAt) ?? r.time,
    reason: r.edited ? r.editReason : null,
  );
}

/// דיווח חדש לכתיבה. `toDoc` בונה את המסמך בלי `createdAt`, שהוא שעת השרת
/// ונוסף בשכבת הנתונים (`reportDoc` במקור).
class ReportWrite {
  const ReportWrite({
    required this.id,
    required this.type,
    required this.guardUid,
    required this.guardName,
    required this.note,
    required this.alarm,
    required this.alarmMode,
    required this.photos,
    required this.shift,
    required this.clientTime,
    this.patrolId,
  });

  final String id;
  final ReportType type;
  final String guardUid;
  final String guardName;
  final String note;
  final bool? alarm;
  final AlarmMode? alarmMode;
  final List<ReportPhoto> photos;
  final String shift;
  final DateTime clientTime;

  /// רק בדיווח סיור: הסיור שנשמר באותו batch.
  final String? patrolId;

  Map<String, Object?> toDoc() => {
    'type': type.value,
    'guardUid': guardUid,
    'guardName': guardName,
    'note': note,
    'alarm': alarm,
    'alarmMode': alarmMode?.value,
    'photos': [for (final p in photos) p.toDoc()],
    'shift': shift,
    'clientTime': clientTime,
    'patrolId': ?patrolId,
  };
}

/// תמונה בטיוטה, אחרי דחיסה. `DraftPhoto` במקור, עם הבתים במקום Blob.
class DraftPhoto {
  const DraftPhoto({required this.bytes, required this.w, required this.h});

  final Uint8List bytes;
  final int w;
  final int h;
}

/// `Draft`. `emptyDraft()` הוא `const Draft()`.
class Draft {
  const Draft({
    this.type,
    this.note = '',
    this.alarm = false,
    this.alarmMode,
    this.photos = const [],
  });

  final ReportType? type;
  final String note;
  final bool alarm;
  final AlarmMode? alarmMode;
  final List<DraftPhoto> photos;

  Draft _copy({
    String? note,
    bool? alarm,
    AlarmMode? Function()? alarmMode,
    List<DraftPhoto>? photos,
  }) => Draft(
    type: type,
    note: note ?? this.note,
    alarm: alarm ?? this.alarm,
    alarmMode: alarmMode != null ? alarmMode() : this.alarmMode,
    photos: photos ?? this.photos,
  );

  Draft withNote(String note) => _copy(note: note);

  /// סימון או ביטול של האזעקה מאפס את סוג הדריכה.
  Draft withAlarm(bool on) => _copy(alarm: on, alarmMode: () => null);

  Draft withAlarmMode(AlarmMode mode) => _copy(alarmMode: () => mode);

  Draft withPhotos(List<DraftPhoto> photos) => _copy(photos: photos);

  /// החלפת סוג (`withType`): מה שלא שייך לסוג החדש לא עובר איתו. תמונות נשארות
  /// רק בסוג שיש בו תמונות (סיור עם תמונות נדחה ב-Rules ונתקע בתור, תקלה 1),
  /// וסימון האזעקה מתאפס כי המשמעות שלו אחרת בכל סוג (תקלה 6). ההערה נשארת.
  Draft withType(ReportType next) {
    if (type == next) return this;
    return Draft(
      type: next,
      note: note,
      photos: next.photos ? photos : const [],
    );
  }
}

/// בדיקות הטופס. מחזיר הודעת שגיאה או `''`.
String validateDraft(Draft d) {
  final type = d.type;
  if ((type == ReportType.close || type == ReportType.open) &&
      d.photos.isEmpty) {
    return 'צריך לצרף לפחות תמונה אחת של השערים.';
  }
  if (type != null && type.alarmModes && d.alarm && d.alarmMode == null) {
    return 'צריך לבחור איך האזעקה נדרכה.';
  }
  if (type == ReportType.incident && d.note.trim().isEmpty) {
    return 'צריך לכתוב מה קרה.';
  }
  if (type == ReportType.problem && d.note.trim().isEmpty) {
    return 'צריך לכתוב מה הבעיה.';
  }
  return '';
}
