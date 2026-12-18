import '../../data/repositories.dart';
import 'models.dart';

// רישום קוד לנקודת ביקורת או לברקוד התחלה וסיום (FR-44.2, FR-44.14), בלי
// תצוגה: למי שייך קוד שנסרק, ומה כותבים. הזיהוי הוא לפי ה-hash של התוכן
// המלא (FR-44.3), ולכן כאן אין שום הנחה על הקידומת `NG1:`.

const codeRegistered = 'רשום';
const codeMissing = 'חסר';

const registerHint = 'סרקו את המדבקה שבאתר';
const registerUnknown = 'לא זוהה קוד. נסו שוב.';
const registerReplaceWarning = 'הקוד הנוכחי יפסיק לעבוד. להמשיך?';
const startMarkerMissing = 'ברקוד ההתחלה של האתר עוד לא נרשם. פנו לקב"ט.';

/// עד כמה תווים בקוד שנסרק: כמו הכללים ([maxCodeLength]).
const maxScannedCodeLength = maxCodeLength;

String duplicateMessage(String owner) => 'הקוד הזה כבר רשום ל$owner.';

String registeredMessage(String name) => 'הקוד נרשם לנקודה $name.';

/// הודעת ההצלחה של ברקוד התחלה או סיום.
String registeredMarkerMessage(MarkerKind kind) => 'הקוד נרשם: ${kind.label}.';

/// מה רושמים: נקודת ביקורת (לפי מזהה הנקודה במפה), או ברקוד התחלה או סיום.
sealed class CodeTarget {
  const CodeTarget();

  /// השם שמוצג למשתמש.
  String get title;
}

class PointTarget extends CodeTarget {
  const PointTarget({required this.pointId, required this.name});

  final String pointId;
  final String name;

  @override
  String get title => name;
}

class MarkerTarget extends CodeTarget {
  const MarkerTarget(this.kind);

  final MarkerKind kind;

  @override
  String get title => kind.label;
}

/// הקוד כמו שנשמר: בלי רווחים בקצוות. הסריקה בסיור מקצצת אותם גם היא, כך
/// שמה שנרשם הוא מה שיזוהה.
String normalizeScanned(String raw) => raw.trim();

/// למי שייך [code] כבר: שם הנקודה, "ברקוד התחלה" או "ברקוד סיום", או `null`
/// אם אף אחד. הבדיקה היא ל-hash של [code] מול כל מה שרשום באתר (הכללים לא
/// יכולים לשאול אם hash כבר קיים במסמך אחר, R-TRK-7).
String? codeOwner(
  String code,
  List<Checkpoint> checkpoints,
  List<PatrolMarker> markers,
) {
  final hash = checkpointCodeHash(code);
  for (final m in markers) {
    if (m.codeHash == hash) return m.kind.label;
  }
  for (final c in checkpoints) {
    if (c.codeHash == hash) return c.name;
  }
  return null;
}

/// תוצאת סריקה לרישום.
sealed class RegisterOutcome {
  const RegisterOutcome();
}

/// אפשר לרשום: [code] הוא מה שייכתב.
class RegisterOk extends RegisterOutcome {
  const RegisterOk(this.code);

  final String code;
}

class RegisterError extends RegisterOutcome {
  const RegisterError(this.message);

  final String message;
}

/// בודק את מה שנסרק ([raw]) לפני הכתיבה (FR-44.14): לא ריק, לא ארוך מדי,
/// ולא רשום כבר, גם לא ל-target עצמו (אין מה להחליף).
RegisterOutcome checkRegistration(
  String raw, {
  required List<Checkpoint> checkpoints,
  required List<PatrolMarker> markers,
}) {
  final code = normalizeScanned(raw);
  if (code.isEmpty || code.length > maxScannedCodeLength) {
    return const RegisterError(registerUnknown);
  }
  final owner = codeOwner(code, checkpoints, markers);
  if (owner != null) return RegisterError(duplicateMessage(owner));
  return RegisterOk(code);
}

/// נקודת הביקורת של [pointId], אם יש.
Checkpoint? checkpointOf(String pointId, List<Checkpoint> all) {
  for (final c in all) {
    if (c.id == pointId) return c;
  }
  return null;
}

/// ברקוד ההתחלה או הסיום הרשום, אם יש.
PatrolMarker? markerOfKind(MarkerKind kind, List<PatrolMarker> all) {
  for (final m in all) {
    if (m.kind == kind) return m;
  }
  return null;
}

/// האם כבר רשום ל-[target] קוד (ואז החלפה צריכה אישור בשתי לחיצות).
bool hasCode(
  CodeTarget target,
  List<Checkpoint> checkpoints,
  List<PatrolMarker> markers,
) => switch (target) {
  PointTarget(:final pointId) =>
    (checkpointOf(pointId, checkpoints)?.codeHash ?? '').isNotEmpty,
  MarkerTarget(:final kind) =>
    (markerOfKind(kind, markers)?.codeHash ?? '').isNotEmpty,
};

/// סטטוס בכרטיס "ברקודי הסיור": "רשום" או "חסר".
String markerStatus(MarkerKind kind, List<PatrolMarker> markers) =>
    (markerOfKind(kind, markers)?.codeHash ?? '').isEmpty
    ? codeMissing
    : codeRegistered;

/// כותב [code] כקוד של [target] (FR-44.14), בדיוק כמו יצירת קוד: `checkpoints`
/// ו-`checkpointCodes` באותו batch (לברקוד: `patrolMarkers` ו-
/// `patrolMarkerCodes`). בנקודה נשמרים השם וה-`active` הקיימים.
Future<void> saveCode(
  CheckpointRepository repo,
  CodeTarget target, {
  required String code,
  required String updatedBy,
  required List<Checkpoint> checkpoints,
}) => switch (target) {
  PointTarget(:final pointId, :final name) => repo.setCheckpoint(
    CheckpointWrite.withCode(
      pointId: pointId,
      name: name,
      active: checkpointOf(pointId, checkpoints)?.active ?? true,
      updatedBy: updatedBy,
      code: code,
    ),
  ),
  MarkerTarget(:final kind) => repo.setMarker(
    MarkerWrite(kind: kind, updatedBy: updatedBy, code: code),
  ),
};
