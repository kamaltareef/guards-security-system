import '../reports/models.dart';

// `src/features/checklist/types.ts`, ו-`checklist/main` ו-`checks/{id}` בחלק 4.
// כאן רק מה שהדיווחים צריכים. מסך הצ'ק ליסט ייבנה בשלב 7.

/// משימה ברשימה. `link` קובע איך היא מסומנת:
/// - `null`: סימון "בוצע" פשוט.
/// - `patrol`: "התחלת סיור", ומסתמנת כשהסיור נשמר (FR-43.1).
/// - `close` / `open`: רק דרך דיווח עם תמונות; המשימה מסתמנת כשהדיווח נשלח.
class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.title,
    required this.time,
    required this.link,
  });

  final String id;
  final String title;

  /// שעה להכוונה בלבד (`21:30`).
  final String time;
  final ReportType? link;

  Map<String, Object?> toDoc() => {
    'id': id,
    'title': title,
    'time': time,
    'link': link?.value,
  };

  factory ChecklistItem.fromDoc(Map<String, Object?> d) => ChecklistItem(
    id: d['id'] as String? ?? '',
    title: d['title'] as String? ?? '',
    time: d['time'] as String? ?? '',
    link: ReportType.parse(d['link']),
  );
}

/// `checklist/main`.
class ChecklistTemplate {
  const ChecklistTemplate(this.items);

  final List<ChecklistItem> items;
}

/// עד שהקב"ט שומר רשימה משלו.
const defaultTemplate = ChecklistTemplate([
  ChecklistItem(
    id: 'close',
    title: 'סגירת שערים',
    time: '21:30',
    link: ReportType.close,
  ),
  ChecklistItem(
    id: 'patrol',
    title: 'סיור',
    time: '22:00',
    link: ReportType.patrol,
  ),
  // כמה סיורים בלילה, כל אחד מסתמן בנפרד (FR-43.1).
  ChecklistItem(
    id: 'patrol-2',
    title: 'סיור',
    time: '00:30',
    link: ReportType.patrol,
  ),
  ChecklistItem(
    id: 'patrol-3',
    title: 'סיור',
    time: '03:00',
    link: ReportType.patrol,
  ),
  ChecklistItem(
    id: 'open',
    title: 'פתיחת שערים',
    time: '05:00',
    link: ReportType.open,
  ),
]);

/// `checks/{id}`: סימון "בוצע" של משימה במשמרת.
class Check {
  const Check({
    required this.id,
    required this.shift,
    required this.itemId,
    required this.title,
    required this.guardName,
    required this.time,
    this.reportId,
    this.pending = false,
  });

  final String id;
  final String shift;
  final String itemId;
  final String title;
  final String guardName;
  final DateTime time;
  final String? reportId;

  /// נשמר במכשיר ועוד לא הגיע לשרת (`hasPendingWrites`, פער 28).
  final bool pending;

  factory Check.fromDoc(
    String id,
    Map<String, Object?> d, {
    bool pending = false,
  }) => Check(
    id: id,
    shift: d['shift'] as String? ?? '',
    itemId: d['itemId'] as String? ?? '',
    title: d['title'] as String? ?? '',
    guardName: d['guardName'] as String? ?? '',
    time: d['clientTime'] as DateTime,
    reportId: d['reportId'] as String?,
    pending: pending,
  );
}

/// סימון חדש לכתיבה, בלי `at` (שעת השרת). `addCheck` במקור.
class CheckWrite {
  const CheckWrite({
    required this.shift,
    required this.item,
    required this.guardUid,
    required this.guardName,
    required this.clientTime,
    this.reportId,
  });

  final String shift;
  final ChecklistItem item;
  final String guardUid;
  final String guardName;
  final DateTime clientTime;
  final String? reportId;

  Map<String, Object?> toDoc() => {
    'shift': shift,
    'itemId': item.id,
    'title': item.title,
    'guardUid': guardUid,
    'guardName': guardName,
    'clientTime': clientTime,
    'reportId': ?reportId,
  };
}

/// הסימון הראשון של כל משימה. [checks] ממוינים לפי זמן.
Map<String, Check> doneByItem(List<Check> checks) {
  final m = <String, Check>{};
  for (final c in checks) {
    m.putIfAbsent(c.itemId, () => c);
  }
  return m;
}

/// המשימה הראשונה שעוד לא בוצעה (וגם לא ממתינה בתור) ומסומנת דרך דיווח מהסוג
/// הזה. רץ על כל סוג, גם על סיור מהטופס (פער 21).
ChecklistItem? itemForReport(
  ChecklistTemplate? template,
  List<Check>? checks,
  Set<String> pending,
  ReportType type,
) {
  if (template == null || checks == null) return null;
  final done = doneByItem(checks);
  for (final i in template.items) {
    if (i.link == type && !done.containsKey(i.id) && !pending.contains(i.id)) {
      return i;
    }
  }
  return null;
}
