import 'dart:math';

import '../../data/profile.dart';
import '../checklist/models.dart';
import '../checklist/shift.dart';
import '../reports/models.dart';
import 'checkpoint_register.dart';
import 'models.dart';

// הלוגיקה של הסיור (FR-43, FR-44), בלי תצוגה: מתי אפשר להתחיל, מתי הסיור
// נגמר לבד, מה סריקה מחזירה, ואיזו משימה מסתמנת.

const notInShiftHours = 'אפשר להתחיל סיור רק בשעות המשמרת.';
const noActiveCheckpoints =
    'אין נקודות ביקורת פעילות באתר. אי אפשר להתחיל סיור.';
const hasActivePatrol = 'יש לך סיור פעיל';

/// שעות המשמרת לסיור: 21:00–05:00 (FR-43.2).
bool inShiftHours(DateTime t) => t.hour >= 21 || t.hour < 5;

/// למה אי אפשר להתחיל סיור עכשיו, או `null` אם אפשר (FR-43.2).
String? startProblem(
  DateTime now,
  List<Checkpoint> checkpoints, {
  required bool hasActive,
  List<PatrolMarker>? markers,
}) {
  if (hasActive) return hasActivePatrol;
  if (!inShiftHours(now)) return notInShiftHours;
  // בלי ברקוד התחלה רשום אי אפשר להתחיל (FR-44.15). `null`: לא נבדק.
  if (markers != null &&
      !markers.any(
        (m) => m.kind == MarkerKind.start && m.codeHash.isNotEmpty,
      )) {
    return startMarkerMissing;
  }
  if (!checkpoints.any((c) => c.active)) return noActiveCheckpoints;
  return null;
}

/// נקודות הביקורת שהסיור צריך: כל הפעילות ברגע ההתחלה (FR-43.18).
List<Checkpoint> expectedAtStart(List<Checkpoint> all) => [
  for (final c in all)
    if (c.active) c,
];

/// סיור מסתיים לבד אחרי 3 שעות או ב-05:30, המוקדם ביניהם (FR-43.10).
const maxPatrolLength = Duration(hours: 3);

DateTime patrolDeadline(DateTime start) {
  final night = shiftKey(start);
  final p = addNights(night, 1).split('-').map(int.parse).toList();
  final morning = DateTime(p[0], p[1], p[2], 5, 30);
  final limit = start.add(maxPatrolLength);
  return limit.isBefore(morning) ? limit : morning;
}

/// `00:23:41`.
String fmtElapsed(Duration d) {
  final s = max(0, d.inSeconds);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(s ~/ 3600)}:${two(s ~/ 60 % 60)}:${two(s % 60)}';
}

// ---- סריקה (FR-44.6, FR-44.7) ----

const scanUnknown = 'הקוד לא שייך לנקודת ביקורת באתר.';
const scanAgain = 'נקודת הביקורת הזו כבר נסרקה בסיור הזה.';
const scanInactive = 'נקודת הביקורת הזו לא פעילה.';
const scanNotInPatrol = 'נקודת הביקורת הזו נוספה אחרי שהסיור התחיל.';

sealed class ScanOutcome {
  const ScanOutcome();
}

class ScanOk extends ScanOutcome {
  const ScanOk(this.checkpoint);

  final Checkpoint checkpoint;
}

class ScanError extends ScanOutcome {
  const ScanError(this.message);

  final String message;
}

/// ברקוד הסיום (FR-43.20). אם כל הנקודות נסרקו, הסיור נשמר.
class ScanEnd extends ScanOutcome {
  const ScanEnd();
}

/// ברקוד הסיום שמר את הסיור. [queued]: בלי קליטה, יישלח כשתחזור.
class ScanSaved extends ScanOutcome {
  const ScanSaved({required this.queued});

  final bool queued;
}

const scanStartFirst = 'קודם סורקים את ברקוד ההתחלה.';
const scanAlreadyStarted = 'הסיור כבר התחיל.';

/// ההודעות במצלמה (FR-43.19, FR-44.5).
const scanStartHint = 'סרקו את ברקוד ההתחלה';
const scanPointHint = 'כוונו את המצלמה לקוד שעל הנקודה';

/// איזה ברקוד (התחלה או סיום) הוא [code], אם בכלל.
MarkerKind? markerOf(String code, List<PatrolMarker> markers) {
  for (final m in markers) {
    if (m.matches(code)) return m.kind;
  }
  return null;
}

/// סריקה לפני שהסיור התחיל (FR-43.19): `null` אם [code] הוא ברקוד ההתחלה,
/// ואחרת ההודעה.
String? checkStartScan(String code, List<PatrolMarker> markers) {
  final text = code.trim();
  if (text.isEmpty) return scanUnknown;
  final kind = markerOf(text, markers);
  if (kind == MarkerKind.start) return null;
  // נקודת ביקורת, ברקוד הסיום, או קוד שלא מכירים. הזיהוי הוא לפי hash בלבד.
  return scanStartFirst;
}

/// מה שנסרק ([code]) מול נקודות הביקורת. [expected]: הנקודות של הסיור,
/// [scanned]: מה שכבר נסרק בו.
///
/// ברקוד ההתחלה וברקוד הסיום ([markers]) נסרקים באותה מצלמה, בכל סדר.
ScanOutcome checkScan(
  String code,
  List<Checkpoint> all, {
  required List<String> expected,
  required List<String> scanned,
  List<PatrolMarker> markers = const [],
}) {
  final text = code.trim();
  if (text.isEmpty) return const ScanError(scanUnknown);
  switch (markerOf(text, markers)) {
    case MarkerKind.start:
      return const ScanError(scanAlreadyStarted);
    case MarkerKind.end:
      return const ScanEnd();
    case null:
  }
  Checkpoint? hit;
  for (final c in all) {
    if (c.matches(text)) hit = c;
  }
  if (hit == null) return const ScanError(scanUnknown);
  if (scanned.contains(hit.id)) return const ScanError(scanAgain);
  if (!expected.contains(hit.id)) {
    return ScanError(hit.active ? scanNotInPatrol : scanInactive);
  }
  return ScanOk(hit);
}

/// "חסרות: …" בסיכום (FR-43.18). [missing] הם שמות הנקודות.
String missingText(List<String> missing) =>
    'סיור נרשם רק אחרי שכל נקודות הביקורת נסרקו. '
    'חסרות: ${missing.join(', ')}.';

// ---- משימות הסיור בצ'ק ליסט (FR-43.1, FR-43.17) ----

bool _open(ChecklistItem i, Map<String, Check> done, Set<String> pending) =>
    !done.containsKey(i.id) && !pending.contains(i.id);

/// המשימה שמסתמנת בשמירת הסיור: זו שממנה התחיל ([from]) אם עוד לא בוצעה,
/// ואחרת משימת הסיור הראשונה שלא בוצעה. `null` כשכולן בוצעו.
ChecklistItem? patrolItemToMark(
  ChecklistTemplate? template,
  List<Check>? checks,
  Set<String> pending, {
  String? from,
}) {
  if (template == null || checks == null) return null;
  final done = doneByItem(checks);
  final patrols = [
    for (final i in template.items)
      if (i.link == ReportType.patrol) i,
  ];
  for (final i in patrols) {
    if (i.id == from && _open(i, done, pending)) return i;
  }
  for (final i in patrols) {
    if (_open(i, done, pending)) return i;
  }
  return null;
}

/// "סיור מתועד · 6/6".
String patrolCountTag(Patrol p) =>
    'סיור מתועד · ${p.scannedIds.length}/${p.expected.length}';

/// "6 מתוך 6 נקודות".
String patrolCountText(Patrol p) =>
    '${p.scannedIds.length} מתוך ${p.expected.length} נקודות';

// ---- ביומן (FR-43.12 – FR-43.14, T1.4) ----

const scansLoading = 'טוען סריקות…';
const scansFailed = 'לא הצלחנו לטעון את הסריקות. לחצו לנסות שוב.';
const scansHidden = 'הסריקות גלויות רק לקב"ט ולשומר שסייר.';

/// הסיור נקרא רק בידי הקב"ט והשומר שסייר (`patrols` ב-Rules, FR-43.13).
bool canSeePatrol(Report r, Profile p) => p.isOfficer || r.guardUid == p.uid;

/// "6 נקודות", "נקודה אחת" (FR-43.14).
String pointsText(int n) => n == 1 ? 'נקודה אחת' : '$n נקודות';

/// משך הסיור (FR-43.12): "פחות מדקה", "דקה אחת", "37 דקות", ומשעה "1:12 שעות".
String patrolDurationText(Duration d) {
  final m = max(0, d.inMinutes);
  if (m == 0) return 'פחות מדקה';
  if (m == 1) return 'דקה אחת';
  if (m < 60) return '$m דקות';
  return '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')} שעות';
}
