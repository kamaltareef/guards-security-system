import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/profile.dart';
import '../../data/providers.dart';
import '../checklist/shift.dart';
import '../reports/models.dart';
import '../reports/outbox_store.dart';

// הלוגיקה של `LogView.tsx` (סעיף 5.7 במפרט), בלי תצוגה, כדי שאפשר יהיה לבדוק
// אותה לבד.

/// דיווח ביומן. [local]: התמונות של דיווח שעוד ממתין בתור בטלפון.
typedef LogEntry = ({Report report, List<Uint8List>? local});

String photosLabel(int n) => n == 1 ? 'תמונה אחת' : '$n תמונות';

String countLabel(int n) => switch (n) {
  0 => 'אין דיווחים',
  1 => 'דיווח אחד',
  _ => '$n דיווחים',
};

/// `fromOutbox`: דיווח שממתין בתור, בצורה של דיווח רגיל, עם השם הנוכחי.
LogEntry fromOutbox(OutboxEntry e, Profile profile) => (
  report: Report(
    id: e.id,
    type: e.type,
    guardUid: e.guardUid,
    guardName: profile.name,
    time: e.clientTime,
    shift: e.shift,
    note: e.note,
    alarm: e.alarm,
    alarmMode: e.alarmMode,
    photos: [for (final p in e.photos) ReportPhoto(path: '', w: p.w, h: p.h)],
    pending: true,
  ),
  local: [for (final p in e.photos) p.bytes],
);

/// הכול מה שהמסך מציג, מחושב מהמצב.
class LogModel {
  const LogModel({
    required this.nights,
    required this.counts,
    required this.nightCount,
    required this.guards,
    required this.guardFilter,
    required this.list,
    required this.empty,
  });

  /// שבעת הלילות של השבוע שבו [night].
  final List<String> nights;

  /// מספר הדיווחים לכל לילה בשבוע.
  final Map<String, int> counts;

  /// כמה דיווחים בלילה הנבחר, לפני הסינון.
  final int nightCount;

  /// השומרים של הלילה (לפני סינון הסוג), ממוינים לפי שם. צ'יפים רק אם יותר מאחד.
  final List<({String uid, String name})> guards;

  /// המסנן שבפועל. שומר שלא מופיע בלילה הזה (או כשאין צ'יפים) הוא "כל
  /// השומרים", אחרת המסנן נתקע בלי דרך לבטל אותו (תקלה 4 בחלק 9).
  final String? guardFilter;

  /// הדיווחים אחרי הסינון, מהחדש לישן.
  final List<LogEntry> list;

  /// ההודעה כשהרשימה ריקה, או `''`. רק אחרי שהנתונים נטענו.
  final String empty;
}

/// [sent]: מהשרת לשבוע, או `null` בטעינה / בשגיאה. [typeFilter] ו-[guardFilter]
/// הם `null` ל"הכול".
LogModel buildLog({
  required List<Report>? sent,
  required List<OutboxEntry> outbox,
  required Profile profile,
  required String night,
  required String tonight,
  ReportType? typeFilter,
  String? guardFilter,
}) {
  final nights = weekNights(weekStart(night));
  final sentList = sent ?? const <Report>[];
  final sentIds = {for (final r in sentList) r.id};
  // מהתור: רק של המשתמש, בשבוע הזה, וכל עוד לא הגיע מהשרת (פער 30).
  final week = <LogEntry>[
    for (final e in outbox)
      // תיקון בתור הוא לא דיווח נוסף (FR-48.16).
      if (e.correction == null &&
          e.guardUid == profile.uid &&
          nights.contains(e.shift) &&
          !sentIds.contains(e.id))
        fromOutbox(e, profile),
    for (final r in sentList) (report: r, local: null),
  ];
  final counts = {
    for (final k in nights) k: week.where((e) => e.report.shift == k).length,
  };

  final nightEntries = week.where((e) => e.report.shift == night).toList()
    ..sort((a, b) => b.report.time.compareTo(a.report.time));

  final byUid = <String, String>{};
  for (final e in nightEntries) {
    byUid.putIfAbsent(e.report.guardUid, () => e.report.guardName);
  }
  final guards = [for (final g in byUid.entries) (uid: g.key, name: g.value)]
    ..sort((a, b) => a.name.compareTo(b.name));

  final effectiveGuard =
      guards.length > 1 && guards.any((g) => g.uid == guardFilter)
      ? guardFilter
      : null;

  final list = [
    for (final e in nightEntries)
      if ((typeFilter == null || e.report.type == typeFilter) &&
          (effectiveGuard == null || e.report.guardUid == effectiveGuard))
        e,
  ];

  var empty = '';
  if (sent != null && list.isEmpty) {
    if (nightEntries.isNotEmpty) {
      empty = 'אין דיווחים שמתאימים לסינון.';
    } else if (night == tonight) {
      empty = 'עדיין אין דיווחים הלילה. דיווח חדש נשלח מהלשונית "דיווח".';
    } else {
      empty = 'אין דיווחים בלילה הזה.';
    }
  }

  return LogModel(
    nights: nights,
    counts: counts,
    nightCount: nightEntries.length,
    guards: guards,
    guardFilter: effectiveGuard,
    list: list,
    empty: empty,
  );
}

/// "השבוע הקודם" / "השבוע הבא": שבוע אחורה או קדימה, ולא אחרי הלילה הנוכחי.
String goWeek(String night, int direction, String tonight) {
  final target = addNights(night, 7 * direction);
  return target.compareTo(tonight) > 0 ? tonight : target;
}

/// `useShiftReports(from, to)` לשבוע. חוזר ל"טוען…" רק כשהשבוע משתנה (פער 29).
final weekReportsProvider = StreamProvider.autoDispose
    .family<List<Report>, String>((ref, weekStart) {
      final to = addNights(weekStart, 6);
      return ref
          .watch(reportsRepositoryProvider)
          .watchShiftReports(weekStart, to);
    });

/// תמונה של דיווח מהשרת. אחרי כישלון, `ref.invalidate` מנסה שוב (פער 24).
final reportPhotoProvider = FutureProvider.autoDispose
    .family<Uint8List, String>(
      (ref, path) => ref.watch(reportsRepositoryProvider).loadPhoto(path),
      // בלי ניסיון חוזר אוטומטי: את הניסיון החוזר עושה השומר בלחיצה.
      retry: (_, _) => null,
    );

/// `reports/{id}/versions`, רק כשפותחים את ההיסטוריה (NFR-COR-3).
final reportVersionsProvider = StreamProvider.autoDispose
    .family<List<ReportVersion>, String>(
      (ref, id) => ref.watch(reportsRepositoryProvider).watchVersions(id),
    );
