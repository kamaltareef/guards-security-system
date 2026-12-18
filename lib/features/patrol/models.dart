import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

// מעקב בשטח (FR-43, FR-44): `patrols/{id}`, `checkpoints/{id}` ו-
// `checkpointCodes/{id}`, כמו בחלק 10 של PRD-field-tracking.

/// עד כמה נקודות מסלול בסיור (NFR-TRK-3).
const maxRoutePoints = 1500;

/// עד כמה סריקות, וכמה נקודות ביקורת, בסיור.
const maxScans = 100;

// ---- נקודות ביקורת ----

/// תחילת התוכן של כל קוד (FR-44.3).
const checkpointCodePrefix = 'NG1:';

final _codePattern = RegExp(r'^NG1:[A-Za-z0-9]{20}$');

const _codeChars =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// קוד חדש: `NG1:` ו-20 אותיות וספרות אקראיות.
String newCheckpointCode([Random? random]) {
  final r = random ?? Random.secure();
  return checkpointCodePrefix +
      String.fromCharCodes(
        List.generate(20, (_) => _codeChars.codeUnitAt(r.nextInt(62))),
      );
}

/// האם [text] בנוי כמו קוד שהאפליקציה יוצרת.
bool isCheckpointCode(String text) => _codePattern.hasMatch(text);

/// עד כמה תווים בקוד שנשמר (`checkpointCodes`, `patrolMarkerCodes`).
const maxCodeLength = 200;

/// מה שהכללים מקבלים כקוד: כל מחרוזת לא ריקה עד [maxCodeLength] תווים. קוד של
/// מדבקה קיימת נשמר כפי שנסרק (FR-44.3), ולכן אין פורמט.
bool isStoredCode(String text) =>
    text.isNotEmpty && text.length <= maxCodeLength;

/// `codeHash`: SHA-256 של הקוד, באותיות hex קטנות. כמו
/// `hashing.sha256(code).toHexString().lower()` בכללים.
String checkpointCodeHash(String code) =>
    sha256.convert(utf8.encode(code)).toString();

/// `checkpoints/{id}`. המזהה הוא המזהה של הנקודה במפה (`pointId`), כך שלכל
/// נקודה יש לכל היותר נקודת ביקורת אחת.
class Checkpoint {
  const Checkpoint({
    required this.id,
    required this.name,
    required this.codeHash,
    required this.active,
    this.pending = false,
  });

  final String id;
  String get pointId => id;
  final String name;
  final String codeHash;
  final bool active;

  /// נשמר במכשיר ועוד לא הגיע לשרת.
  final bool pending;

  /// האם [code] (מה שנסרק) הוא הקוד של הנקודה.
  bool matches(String code) => checkpointCodeHash(code) == codeHash;

  factory Checkpoint.fromDoc(
    String id,
    Map<String, Object?> d, {
    bool pending = false,
  }) => Checkpoint(
    id: id,
    name: d['name'] as String? ?? '',
    codeHash: d['codeHash'] as String? ?? '',
    active: d['active'] == true,
    pending: pending,
  );
}

/// כתיבה של נקודת ביקורת בידי קב"ט. [code] קוד חדש (`checkpointCodes`
/// באותו batch), או `null` כדי להשאיר את הקיים (למשל רק `active`).
class CheckpointWrite {
  const CheckpointWrite({
    required this.pointId,
    required this.name,
    required this.active,
    required this.updatedBy,
    this.code,
    this.codeHash,
  }) : assert(code != null || codeHash != null);

  /// נקודת ביקורת עם קוד חדש.
  factory CheckpointWrite.withCode({
    required String pointId,
    required String name,
    required bool active,
    required String updatedBy,
    required String code,
  }) => CheckpointWrite(
    pointId: pointId,
    name: name,
    active: active,
    updatedBy: updatedBy,
    code: code,
    codeHash: checkpointCodeHash(code),
  );

  final String pointId;
  final String name;
  final bool active;
  final String updatedBy;
  final String? code;

  /// ה-hash שנשמר. עם [code] הוא ה-hash שלו; בלי, ה-hash הקיים.
  final String? codeHash;

  /// `checkpoints/{pointId}`, בלי `updatedAt` (שעת השרת).
  Map<String, Object?> toDoc() => {
    'pointId': pointId,
    'name': name,
    'codeHash': codeHash ?? checkpointCodeHash(code!),
    'active': active,
    'updatedBy': updatedBy,
  };
}

// ---- ברקוד התחלה וברקוד סיום (FR-43.19, FR-43.20, FR-44.13) ----

/// `patrolMarkers/{kind}`: לכל אתר ברקוד התחלה אחד וברקוד סיום אחד.
enum MarkerKind {
  start('start', 'ברקוד התחלה'),
  end('end', 'ברקוד סיום');

  const MarkerKind(this.value, this.label);

  /// מזהה המסמך.
  final String value;
  final String label;

  static MarkerKind? parse(Object? v) {
    for (final k in values) {
      if (k.value == v) return k;
    }
    return null;
  }
}

/// `patrolMarkers/{kind}`. כמו נקודת ביקורת: לשומר רק ה-hash.
class PatrolMarker {
  const PatrolMarker({
    required this.kind,
    required this.codeHash,
    this.pending = false,
  });

  final MarkerKind kind;
  final String codeHash;

  /// נשמר במכשיר ועוד לא הגיע לשרת.
  final bool pending;

  bool matches(String code) => checkpointCodeHash(code) == codeHash;

  factory PatrolMarker.fromDoc(
    MarkerKind kind,
    Map<String, Object?> d, {
    bool pending = false,
  }) => PatrolMarker(
    kind: kind,
    codeHash: d['codeHash'] as String? ?? '',
    pending: pending,
  );
}

/// קוד חדש לברקוד התחלה או סיום, בידי קב"ט ("החלפת קוד"), יחד עם
/// `patrolMarkerCodes/{kind}` באותו batch.
class MarkerWrite {
  const MarkerWrite({
    required this.kind,
    required this.updatedBy,
    required this.code,
  });

  final MarkerKind kind;
  final String updatedBy;
  final String code;

  /// `patrolMarkers/{kind}`, בלי `updatedAt` (שעת השרת).
  Map<String, Object?> toDoc() => {
    'kind': kind.value,
    'codeHash': checkpointCodeHash(code),
    'updatedBy': updatedBy,
  };
}

// ---- סיורים ----

enum PatrolStatus {
  active('active'),
  done('done'),
  cancelled('cancelled');

  const PatrolStatus(this.value);

  final String value;

  static PatrolStatus? parse(Object? v) {
    for (final s in values) {
      if (s.value == v) return s;
    }
    return null;
  }
}

/// איך נסרקה נקודת ביקורת.
enum ScanMethod {
  qr('qr'),
  nfc('nfc');

  const ScanMethod(this.value);

  final String value;

  static ScanMethod parse(Object? v) => v == 'nfc' ? nfc : qr;
}

/// סריקה בסיור (`scans[]`).
class PatrolScan {
  const PatrolScan({
    required this.checkpointId,
    required this.name,
    required this.time,
    this.method = ScanMethod.qr,
    this.distM,
  });

  final String checkpointId;
  final String name;
  final DateTime time;
  final ScanMethod method;

  /// המרחק מהנקודה במפה, כשיש מסלול (FR-44.8).
  final double? distM;

  Map<String, Object?> toDoc() => {
    'checkpointId': checkpointId,
    'name': name,
    't': time,
    'method': method.value,
    'distM': ?distM,
  };

  factory PatrolScan.fromDoc(Map<String, Object?> d) => PatrolScan(
    checkpointId: d['checkpointId'] as String? ?? '',
    name: d['name'] as String? ?? '',
    time: d['t'] as DateTime,
    method: ScanMethod.parse(d['method']),
    distM: (d['distM'] as num?)?.toDouble(),
  );
}

/// נקודה במסלול, בפיקסלים של תמונת האתר (`points[]`).
class RoutePoint {
  const RoutePoint(this.x, this.y, this.time);

  final double x;
  final double y;
  final DateTime time;

  Map<String, Object?> toDoc() => {'x': x, 'y': y, 't': time};

  factory RoutePoint.fromDoc(Map<String, Object?> d) => RoutePoint(
    (d['x'] as num).toDouble(),
    (d['y'] as num).toDouble(),
    d['t'] as DateTime,
  );
}

/// `patrols/{id}`.
class Patrol {
  const Patrol({
    required this.id,
    required this.guardUid,
    required this.guardName,
    required this.shift,
    required this.clientStart,
    required this.status,
    required this.route,
    required this.expected,
    required this.scannedIds,
    required this.scans,
    this.startedAt,
    this.points = const [],
    this.distanceM,
    this.clientEnd,
    this.endedAt,
    this.reportId,
    this.itemId,
    this.pending = false,
  });

  final String id;
  final String guardUid;
  final String guardName;
  final String shift;
  final DateTime clientStart;

  /// שעת השרת. חסרה עד שההתחלה הגיעה לשרת.
  final DateTime? startedAt;
  final PatrolStatus status;

  /// האם תועד מסלול (FR-43.3, FR-43.4).
  final bool route;
  final List<RoutePoint> points;
  final double? distanceM;

  /// נקודות הביקורת הפעילות בתחילת הסיור. לא משתנה (FR-43.18).
  final List<String> expected;
  final List<String> scannedIds;
  final List<PatrolScan> scans;
  final DateTime? clientEnd;
  final DateTime? endedAt;
  final String? reportId;

  /// משימת הצ'ק ליסט שממנה התחיל (FR-43.17).
  final String? itemId;

  /// נשמר במכשיר ועוד לא הגיע לשרת.
  final bool pending;

  /// כל הנקודות שנקבעו בתחילת הסיור נסרקו.
  bool get complete =>
      expected.isNotEmpty && expected.every(scannedIds.contains);

  factory Patrol.fromDoc(
    String id,
    Map<String, Object?> d, {
    bool pending = false,
  }) => Patrol(
    id: id,
    guardUid: d['guardUid'] as String? ?? '',
    guardName: d['guardName'] as String? ?? '',
    shift: d['shift'] as String? ?? '',
    clientStart: d['clientStart'] as DateTime,
    startedAt: d['startedAt'] as DateTime?,
    status: PatrolStatus.parse(d['status']) ?? PatrolStatus.active,
    route: d['route'] == true,
    points: [
      for (final p in (d['points'] as List?) ?? const [])
        RoutePoint.fromDoc((p as Map).cast<String, Object?>()),
    ],
    distanceM: (d['distanceM'] as num?)?.toDouble(),
    expected: [...((d['expected'] as List?) ?? const []).cast<String>()],
    scannedIds: [...((d['scannedIds'] as List?) ?? const []).cast<String>()],
    scans: [
      for (final s in (d['scans'] as List?) ?? const [])
        PatrolScan.fromDoc((s as Map).cast<String, Object?>()),
    ],
    clientEnd: d['clientEnd'] as DateTime?,
    endedAt: d['endedAt'] as DateTime?,
    reportId: d['reportId'] as String?,
    itemId: d['itemId'] as String?,
    pending: pending,
  );
}

/// תחילת סיור (`status: active`), בלי `startedAt` (שעת השרת).
class PatrolStart {
  const PatrolStart({
    required this.id,
    required this.guardUid,
    required this.guardName,
    required this.shift,
    required this.clientStart,
    required this.route,
    required this.expected,
    this.itemId,
  });

  final String id;
  final String guardUid;
  final String guardName;
  final String shift;
  final DateTime clientStart;
  final bool route;
  final List<String> expected;
  final String? itemId;

  Map<String, Object?> toDoc() => {
    'guardUid': guardUid,
    'guardName': guardName,
    'shift': shift,
    'clientStart': clientStart,
    'status': PatrolStatus.active.value,
    'route': route,
    'expected': expected,
    'scannedIds': const <String>[],
    'scans': const <Map<String, Object?>>[],
    'itemId': ?itemId,
  };
}

/// סיום סיור שנשמר (`status: done`), בלי `endedAt` (שעת השרת). נכתב באותו
/// batch עם דיווח הסיור, שה-`patrolId` שלו מצביע עליו (FR-43.11).
class PatrolFinish {
  const PatrolFinish({
    required this.patrolId,
    required this.reportId,
    required this.scans,
    required this.points,
    required this.distanceM,
    required this.clientEnd,
  });

  final String patrolId;
  final String reportId;
  final List<PatrolScan> scans;
  final List<RoutePoint> points;
  final double distanceM;
  final DateTime clientEnd;

  /// השדות שמשתנים במסמך הסיור.
  Map<String, Object?> toUpdate() => {
    'status': PatrolStatus.done.value,
    'scans': [for (final s in scans) s.toDoc()],
    'scannedIds': scannedIdsOf(scans),
    'points': [for (final p in points) p.toDoc()],
    'distanceM': distanceM,
    'clientEnd': clientEnd,
    'reportId': reportId,
  };
}

/// `scannedIds` מתוך הסריקות, לפי הסדר.
List<String> scannedIdsOf(List<PatrolScan> scans) => [
  for (final s in scans) s.checkpointId,
];
