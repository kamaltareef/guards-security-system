import '../map/map_coords.dart';
import '../patrol/models.dart';
import '../map/models.dart';

// הטיוטה של טופס הנקודה (`PointForm.tsx` בסעיף 5.9): לוגיקה טהורה, בלי Flutter.

typedef Detail = ({String k, String v});

/// מיקום שנבחר במפה, והמערך שבו נבחר. נשמר בטיוטה, כך ש"חזרה לטופס" לא מוחקת
/// אותו (פער 6; במקור הוא נמחק).
typedef Placed = ({int x, int y, String areaId});

class PointDraft {
  const PointDraft({
    this.subId,
    this.areaId,
    this.name = '',
    this.desc = '',
    this.details = const [],
    this.placed,
    this.checkpoint = false,
  });

  final String? subId;
  final String? areaId;
  final String name;
  final String desc;
  final List<Detail> details;
  final Placed? placed;

  /// "נקודת ביקורת בסיור" (FR-44.1).
  final bool checkpoint;

  PointDraft copyWith({
    String? subId,
    String? areaId,
    String? name,
    String? desc,
    List<Detail>? details,
    Placed? placed,
    bool? checkpoint,
  }) => PointDraft(
    subId: subId ?? this.subId,
    areaId: areaId ?? this.areaId,
    name: name ?? this.name,
    desc: desc ?? this.desc,
    details: details ?? this.details,
    placed: placed ?? this.placed,
    checkpoint: checkpoint ?? this.checkpoint,
  );

  /// המיקום שנבחר, אם נבחר במערך הנוכחי של הטיוטה.
  Placed? get placedHere => placed?.areaId == areaId ? placed : null;
}

const _checks = ['בדיקה אחרונה', 'בדיקה הבאה'];
const _alarm = ['אזור כיסוי', 'שיוך ללוח אזעקה'];

/// `FIELDS`: הפרטים שרלוונטיים לכל סוג. כולם רשות.
const pointFields = <String, List<String>>{
  'cabinet': _checks,
  'hose': _checks,
  'cart': _checks,
  'cannon': _checks,
  'magnet': _alarm,
  'volume': _alarm,
  'laser': _alarm,
  'cam': ['סוג (מצלמה / שופר)', 'כיסוי', 'מקליט ב'],
  'smoke': ['מחובר לרכזת', 'בדיקה אחרונה'],
  'gate': ['סוג', 'הפעלה', 'פתיחה בחירום ובהפסקת חשמל', 'מצלמה / אינטרקום'],
};

/// `fieldsOf`: לפי תת-השכבה, ואם אין לה, לפי השכבה.
List<String> fieldsOf(Layer layer, String? subId) =>
    pointFields[subId ?? ''] ?? pointFields[layer.id] ?? const [];

/// `withFields`: שדות הסוג, עם מה שכבר מולא בהם, ואחריהם פרטים שלא שייכים
/// לסוג, אם יש בהם תוכן.
List<Detail> withFields(Layer layer, String? subId, List<Detail> details) {
  final names = fieldsOf(layer, subId);
  String valueOf(String k) {
    for (final d in details) {
      if (d.k == k) return d.v;
    }
    return '';
  }

  return [
    for (final k in names) (k: k, v: valueOf(k)),
    for (final d in details)
      if (!names.contains(d.k) &&
          (d.k.trim().isNotEmpty || d.v.trim().isNotEmpty))
        d,
  ];
}

/// `emptyDraft`: נקודה חדשה, במערך של הסינון (אם נבחר).
PointDraft emptyDraft(Layer layer, String? areaId) =>
    PointDraft(areaId: areaId, details: withFields(layer, null, const []));

/// `draftFromPoint`.
PointDraft draftFromPoint(
  MapPoint p,
  Layer layer, {
  Checkpoint? checkpoint,
}) => PointDraft(
  checkpoint: checkpoint?.active ?? false,
  subId: p.subId,
  areaId: p.areaId,
  name: p.name,
  desc: p.desc,
  details: withFields(layer, p.subId, p.details),
);

/// בחירת סוג: גם השדות מתחלפים.
PointDraft withSub(PointDraft d, Layer layer, String subId) =>
    d.copyWith(subId: subId, details: withFields(layer, subId, d.details));

/// `validateDraft`. במקור לא נבדק שהסוג שייך לשכבה (תקלה 8); כאן כן, כי
/// ה-Rules לא בודקים.
String validateDraft(PointDraft d, Layer layer) {
  if (layer.subs.isNotEmpty && layer.sub(d.subId) == null) {
    return 'צריך לבחור סוג.';
  }
  if (d.areaId == null) return 'צריך לבחור באיזה מערך זה נמצא.';
  if (d.name.trim().isEmpty) return 'צריך לכתוב שם.';
  return '';
}

/// `savePoint`: שם ותיאור בלי רווחים בקצוות, ורק פרטים עם שם וגם תוכן.
PointWrite pointWrite(
  PointDraft d, {
  required Layer layer,
  required XY at,
  required String by,
}) => PointWrite(
  areaId: d.areaId!,
  layerId: layer.id,
  subId: layer.subs.isEmpty ? null : d.subId,
  x: at.x.round(),
  y: at.y.round(),
  name: d.name.trim(),
  desc: d.desc.trim(),
  details: [
    for (final e in d.details)
      if (e.k.trim().isNotEmpty && e.v.trim().isNotEmpty)
        (k: e.k.trim(), v: e.v.trim()),
  ],
  updatedBy: by,
);

/// "נקודת ביקורת בסיור" (FR-44.1): מה לכתוב ל-`checkpoints` אחרי ששמרו את
/// הנקודה, או `null` אם אין מה לשנות. סימון יוצר נקודת ביקורת עם קוד אקראי
/// חדש; ביטול הופך אותה ללא פעילה (הקוד נשאר, והסריקות הישנות נשארות).
/// שינוי שם הנקודה מעדכן גם את שם נקודת הביקורת, עם אותו קוד.
CheckpointWrite? checkpointWriteFor({
  required PointDraft draft,
  required String pointId,
  required Checkpoint? existing,
  required String updatedBy,
  String Function()? newCode,
}) {
  final name = draft.name.trim();
  if (existing == null) {
    if (!draft.checkpoint) return null;
    return CheckpointWrite.withCode(
      pointId: pointId,
      name: name,
      active: true,
      updatedBy: updatedBy,
      code: (newCode ?? newCheckpointCode)(),
    );
  }
  if (existing.active == draft.checkpoint && existing.name == name) {
    return null;
  }
  return CheckpointWrite(
    pointId: pointId,
    name: name,
    active: draft.checkpoint,
    updatedBy: updatedBy,
    codeHash: existing.codeHash,
  );
}

// ---- מיקום במפה (`PlaceOnMap`) ----

/// אמצע המלבן התוחם של הפוליגון, או אמצע `focus` בשטח בלי פוליגון.
XY areaCenter(SiteMap site, Area area) {
  final poly = area.poly;
  if (poly == null) {
    final f = site.focus;
    return XY(((f.x1 + f.x2) / 2).round(), ((f.y1 + f.y2) / 2).round());
  }
  final xs = poly.map((p) => p.x);
  final ys = poly.map((p) => p.y);
  num lo(Iterable<num> v) => v.reduce((a, b) => a < b ? a : b);
  num hi(Iterable<num> v) => v.reduce((a, b) => a > b ? a : b);
  return XY(((lo(xs) + hi(xs)) / 2).round(), ((lo(ys) + hi(ys)) / 2).round());
}

/// המיקום ההתחלתי ב-`PlaceOnMap`, והאם הוא כבר נחשב "נבחר" (`moved`).
/// מיקום מהטיוטה באותו מערך (פער 6), אחרת נקודה קיימת באותו מערך, אחרת אמצע
/// המערך.
({XY pos, bool moved}) startPosition(
  SiteMap site,
  Area area,
  PointDraft draft,
  MapPoint? point,
) {
  if (draft.placedHere case final p?) return (pos: XY(p.x, p.y), moved: true);
  if (point != null && point.areaId == area.id) {
    return (pos: point.xy, moved: false);
  }
  return (pos: areaCenter(site, area), moved: false);
}

/// נקודה חדשה, או שהוחלף לה המערך, לא נשמרת עד שהמיקום נבחר בפועל.
bool needsMove({
  required bool moved,
  required MapPoint? point,
  required String areaId,
}) => !moved && !(point != null && point.areaId == areaId);

/// ההודעה מעל המפה.
({String text, bool danger}) placeHint({
  required bool needsMove,
  required bool outside,
  bool imageError = false,
}) {
  if (imageError) return (text: 'לא הצלחנו לטעון את המפה.', danger: false);
  if (outside) {
    return (
      text: 'הסימון מחוץ למערך. אפשר לשמור, אבל כדאי לבדוק.',
      danger: true,
    );
  }
  return (
    text: needsMove
        ? 'לחצו במפה במקום הנכון, או גררו את הסימון.'
        : 'אפשר להמשיך לדייק, ואז לשמור.',
    danger: false,
  );
}
