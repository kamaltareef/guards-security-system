import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/profile.dart';
import '../../data/repositories.dart';
import '../reports/models.dart';
import '../reports/report_data.dart';
import 'models.dart';

// `checklist/data.ts` ו-`ChecklistView.tsx` / `TemplateEditor.tsx` (סעיף 5.8
// במפרט), בלי תצוגה.

/// שורה ברשימה: משימה והמצב שלה בלילה.
class ChecklistRow {
  const ChecklistRow({
    required this.item,
    required this.done,
    required this.waiting,
    required this.autoHint,
    required this.missed,
    required this.canAct,
  });

  final ChecklistItem item;

  /// הסימון הראשון, אם בוצעה.
  final Check? done;

  /// לא בוצעה, ומחכה בתור עם דיווח עם תמונות.
  final bool waiting;

  /// "מסתמן אוטומטית כשנשלח הדיווח." (סגירה / פתיחה בלילה הנוכחי).
  final bool autoHint;

  /// לילה קודם ולא בוצעה: "לא בוצע".
  final bool missed;

  /// יש כפתור פעולה (רק בלילה הנוכחי, כשלא בוצעה ולא ממתינה).
  final bool canAct;
}

class ChecklistModel {
  const ChecklistModel({
    required this.rows,
    required this.orphans,
    required this.doneCount,
  });

  final List<ChecklistRow> rows;

  /// סימונים של משימות שהוסרו מהרשימה (פער 32: גם בלילה הנוכחי).
  final List<Check> orphans;

  /// "בוצעו X מתוך Y".
  final int doneCount;
}

ChecklistModel buildChecklist({
  required ChecklistTemplate template,
  required List<Check> checks,
  required Set<String> pending,
  required bool isCurrent,
}) {
  final done = doneByItem(checks);
  final ids = {for (final i in template.items) i.id};
  final rows = [
    for (final item in template.items)
      () {
        final c = done[item.id];
        final waiting = c == null && pending.contains(item.id);
        final open = c == null && !waiting;
        final photoLink =
            item.link == ReportType.close || item.link == ReportType.open;
        return ChecklistRow(
          item: item,
          done: c,
          waiting: waiting,
          autoHint: open && isCurrent && photoLink,
          missed: open && !isCurrent,
          canAct: open && isCurrent,
        );
      }(),
  ];
  return ChecklistModel(
    rows: rows,
    orphans: [
      for (final c in done.values)
        if (!ids.contains(c.itemId)) c,
    ],
    doneCount: rows.where((r) => r.done != null).length,
  );
}

/// הכפתור של משימה.
String actionLabel(ChecklistItem item) => switch (item.link) {
  ReportType.close || ReportType.open => 'לדיווח עם תמונות',
  ReportType.patrol => 'ביצעתי סיור',
  _ => 'סימון בוצע',
};

/// `markDone`: סימון "בוצע" בלי דיווח. בלי קליטה Firestore שומר במכשיר ושולח
/// אחר כך ([SendResult.queued]).
Future<SendResult> markDone({
  required ChecklistRepository checklist,
  required NetworkStatus network,
  required Profile profile,
  required String shift,
  required ChecklistItem item,
  DateTime? now,
}) async {
  final write = checklist.commitCheck(
    CheckWrite(
      shift: shift,
      item: item,
      guardUid: profile.uid,
      guardName: profile.name,
      clientTime: now ?? DateTime.now(),
    ),
  );
  if (!network.online) {
    write.ignore();
    return SendResult.queued;
  }
  await write;
  return SendResult.sent;
}

// ---- עורך הרשימה ----

final _time = RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$');

/// הבדיקות לפני שמירה. מחזיר את הרשימה אחרי `trim`, או הודעת שגיאה.
({List<ChecklistItem>? items, String error}) validateTemplate(
  List<ChecklistItem> items,
) {
  final cleaned = [
    for (final it in items)
      ChecklistItem(
        id: it.id,
        title: it.title.trim(),
        time: it.time.trim(),
        link: it.link,
      ),
  ];
  if (cleaned.any((it) => it.title.isEmpty)) {
    return (items: null, error: 'לכל משימה צריך שם.');
  }
  if (cleaned.any((it) => it.time.isNotEmpty && !_time.hasMatch(it.time))) {
    return (items: null, error: 'שעה בפורמט 21:30, או ריק.');
  }
  return (items: cleaned, error: '');
}

/// מקלדת המספרים של הטלפון (סמסונג, למשל) בלי נקודתיים, ולכן הן נוספות לבד:
/// `2230` → `22:30`, ו-`930` → `9:30` (כש-`93` לא יכול להיות שעה). גם הדבקה
/// של `21:30` עובדת. הבדיקה של הפורמט עצמו נשארת ב-[validateTemplate].
String formatTimeInput(String raw) {
  final d = raw.replaceAll(RegExp(r'\D'), '');
  final digits = d.length > 4 ? d.substring(0, 4) : d;
  if (digits.length <= 2) return digits;
  if (digits.length == 3 && int.parse(digits.substring(0, 2)) > 23) {
    return '${digits[0]}:${digits.substring(1)}';
  }
  return '${digits.substring(0, 2)}:${digits.substring(2)}';
}

final _random = Random();

/// `item-{time}{random}`, כמו במקור.
String newItemId([DateTime? now]) {
  final t = (now ?? DateTime.now()).millisecondsSinceEpoch.toRadixString(36);
  final r = List.generate(
    3,
    (_) => '0123456789abcdefghijklmnopqrstuvwxyz'[_random.nextInt(36)],
  ).join();
  return 'item-$t$r';
}

/// שמירת הרשימה. במקור בלי קליטה היא ממתינה בלי סוף, והכפתור נשאר "שומר…"
/// (תקלה 5). כאן אחרי [timeout] מוותרים ומציגים "השמירה נכשלה".
Future<void> saveTemplate({
  required ChecklistRepository checklist,
  required Profile profile,
  required List<ChecklistItem> items,
  Duration timeout = const Duration(minutes: 1),
}) => checklist.saveTemplate(items, by: profile.uid).timeout(timeout);

// ---- הפתיחה של טופס הדיווח מהצ'ק ליסט ----

/// `ReportPreset`: בקשה לפתוח את טופס הדיווח על סוג מסוים. `n` מתחלף בכל
/// בקשה, כך שגם אותו סוג פעמיים נחשב בקשה חדשה.
typedef ReportPreset = ({ReportType type, int n});

class ReportPresetNotifier extends Notifier<ReportPreset?> {
  @override
  ReportPreset? build() => null;

  void request(ReportType type) => state = (type: type, n: (state?.n ?? 0) + 1);
}

final reportPresetProvider =
    NotifierProvider<ReportPresetNotifier, ReportPreset?>(
      ReportPresetNotifier.new,
    );

/// שעון לבדיקה של מעבר הלילה (פער 27). בבדיקות מחליפים.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// כל כמה זמן בודקים אם הלילה התחלף כשהמסך פתוח.
const nightCheckInterval = Duration(minutes: 1);
