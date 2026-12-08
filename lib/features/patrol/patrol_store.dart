import 'dart:convert';
import 'dart:io';

import 'models.dart';

// הסיור הפעיל בטלפון (FR-43.9): נשמר אחרי כל סריקה וכל מיקום, כך שסגירה של
// האפליקציה לא מאבדת אותו. קובץ JSON אחד, כי יש לכל היותר סיור פעיל אחד.

/// נקודת ביקורת שהסיור צריך: המזהה והשם ברגע ההתחלה.
typedef ExpectedCheckpoint = ({String id, String name});

/// הסיור הפעיל, כמו שהוא בטלפון.
class ActivePatrol {
  const ActivePatrol({
    required this.id,
    required this.guardUid,
    required this.guardName,
    required this.shift,
    required this.start,
    required this.route,
    required this.expected,
    this.itemId,
    this.scans = const [],
    this.points = const [],
  });

  final String id;
  final String guardUid;
  final String guardName;
  final String shift;

  /// `clientStart`.
  final DateTime start;
  final bool route;
  final List<ExpectedCheckpoint> expected;

  /// משימת הצ'ק ליסט שממנה התחיל.
  final String? itemId;
  final List<PatrolScan> scans;
  final List<RoutePoint> points;

  List<String> get expectedIds => [for (final e in expected) e.id];
  List<String> get scannedIds => scannedIdsOf(scans);

  /// שמות הנקודות שעוד לא נסרקו, לפי הסדר.
  List<String> get missing => [
    for (final e in expected)
      if (!scannedIds.contains(e.id)) e.name,
  ];

  bool get complete => expected.isNotEmpty && missing.isEmpty;

  /// הסריקה של נקודה, אם נסרקה.
  PatrolScan? scanOf(String checkpointId) {
    for (final s in scans) {
      if (s.checkpointId == checkpointId) return s;
    }
    return null;
  }

  ActivePatrol withScans(List<PatrolScan> scans) => ActivePatrol(
    id: id,
    guardUid: guardUid,
    guardName: guardName,
    shift: shift,
    start: start,
    route: route,
    expected: expected,
    itemId: itemId,
    scans: List.unmodifiable(scans),
    points: points,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'guardUid': guardUid,
    'guardName': guardName,
    'shift': shift,
    'start': start.millisecondsSinceEpoch,
    'route': route,
    'expected': [
      for (final e in expected) {'id': e.id, 'name': e.name},
    ],
    'itemId': itemId,
    'scans': [
      for (final s in scans)
        {
          'checkpointId': s.checkpointId,
          'name': s.name,
          't': s.time.millisecondsSinceEpoch,
          'method': s.method.value,
          'distM': s.distM,
        },
    ],
    'points': [
      for (final p in points) [p.x, p.y, p.time.millisecondsSinceEpoch],
    ],
  };

  factory ActivePatrol.fromJson(Map<String, Object?> j) {
    DateTime time(Object? ms) =>
        DateTime.fromMillisecondsSinceEpoch((ms! as num).toInt());
    return ActivePatrol(
      id: j['id']! as String,
      guardUid: j['guardUid']! as String,
      guardName: j['guardName']! as String,
      shift: j['shift']! as String,
      start: time(j['start']),
      route: j['route'] == true,
      expected: [
        for (final e in (j['expected']! as List).cast<Map<String, Object?>>())
          (id: e['id']! as String, name: e['name']! as String),
      ],
      itemId: j['itemId'] as String?,
      scans: [
        for (final s in (j['scans']! as List).cast<Map<String, Object?>>())
          PatrolScan(
            checkpointId: s['checkpointId']! as String,
            name: s['name']! as String,
            time: time(s['t']),
            method: ScanMethod.parse(s['method']),
            distM: (s['distM'] as num?)?.toDouble(),
          ),
      ],
      points: [
        for (final p in (j['points']! as List).cast<List<Object?>>())
          RoutePoint(
            (p[0]! as num).toDouble(),
            (p[1]! as num).toDouble(),
            time(p[2]),
          ),
      ],
    );
  }
}

abstract interface class PatrolStore {
  /// הסיור שנשמר, או `null`. קובץ פגום נחשב כאין.
  Future<ActivePatrol?> load();

  Future<void> save(ActivePatrol patrol);

  Future<void> clear();
}

/// בבדיקות.
class MemoryPatrolStore implements PatrolStore {
  MemoryPatrolStore([this.saved]);

  ActivePatrol? saved;

  @override
  Future<ActivePatrol?> load() async => saved;

  @override
  Future<void> save(ActivePatrol patrol) async => saved = patrol;

  @override
  Future<void> clear() async => saved = null;
}

/// `active.json` בתיקייה של האפליקציה. כתיבה לקובץ זמני ואז שינוי שם, כך
/// שסגירה באמצע לא משאירה קובץ חצוי.
class FilePatrolStore implements PatrolStore {
  FilePatrolStore(this._dir);

  final Future<Directory> Function() _dir;
  Directory? _resolved;

  Future<File> _file() async {
    final d = _resolved ??= await (await _dir()).create(recursive: true);
    return File('${d.path}/active.json');
  }

  @override
  Future<ActivePatrol?> load() async {
    final f = await _file();
    if (!await f.exists()) return null;
    try {
      return ActivePatrol.fromJson(
        jsonDecode(await f.readAsString()) as Map<String, Object?>,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(ActivePatrol patrol) async {
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(patrol.toJson()), flush: true);
    await tmp.rename(f.path);
  }

  @override
  Future<void> clear() async {
    final f = await _file();
    if (await f.exists()) await f.delete();
  }
}
