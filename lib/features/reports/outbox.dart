import 'dart:async';

import '../../data/profile.dart';
import '../../data/repositories.dart';
import '../checklist/models.dart';
import 'models.dart';
import 'outbox_store.dart';

// `outbox.ts` (סעיף 5.6 במפרט): תור הדיווחים עם תמונות. כל דיווח כזה נשמר קודם
// בטלפון, ונשלח כשיש קליטה: התמונות עולות אחת אחת ל-`reportPhotos` (מה שעלה
// מסומן), ואז נכתב הדיווח. אם השליחה נקטעת, ממשיכים מאותה נקודה.

class Outbox {
  Outbox({
    required this._store,
    required this._reports,
    required this._network,
    this.timeout = const Duration(minutes: 1),
  }) {
    ready = _refresh();
  }

  final OutboxStore _store;
  final ReportsRepository _reports;
  final NetworkStatus _network;

  /// בלי קליטה אמיתית Firestore מחכה לשרת בלי סוף. אחרי [timeout] מוותרים,
  /// והדיווח נשאר בתור לבדיקה הבאה (`withTimeout`).
  final Duration timeout;

  /// הטעינה הראשונה מהטלפון.
  late final Future<void> ready;

  List<OutboxEntry> _entries = const [];
  final _changes = StreamController<List<OutboxEntry>>.broadcast(sync: true);
  Future<void>? _running;

  /// הרשומות, לפי `clientTime`.
  List<OutboxEntry> get entries => _entries;

  /// `useOutbox()`: הרשומות עכשיו, ואחר כך כל שינוי.
  Stream<List<OutboxEntry>> watch() => Stream.multi((c) {
    c.add(_entries);
    final sub = _changes.stream.listen(c.add);
    // בלי להחזיר את ה-Future של cancel: firstWhere מחכה לו, והוא מגיע מה-root zone.
    c.onCancel = () {
      sub.cancel();
    };
  });

  Future<void> _refresh() async {
    try {
      final list = await _store.load();
      list.sort((a, b) => a.clientTime.compareTo(b.clientTime));
      _entries = List.unmodifiable(list);
    } catch (_) {
      _entries = const [];
    }
    // אחרי dispose (יציאה באמצע שליחה) אין למי לשדר.
    if (!_changes.isClosed) _changes.add(_entries);
  }

  Future<void> enqueue(OutboxEntry entry) async {
    await _store.put(entry);
    await _refresh();
  }

  Future<void> clear() async {
    try {
      await _store.clear();
    } catch (_) {
      // אין אחסון: אין מה למחוק.
    }
    await _refresh();
  }

  bool isQueued(String id) => _entries.any((e) => e.id == id);

  /// שולח את כל מה שממתין של [profile]. בטוח לקרוא לזה הרבה פעמים: בלי קליטה
  /// לא עושה כלום, ובכל רגע רצה רק שליחה אחת (קריאה נוספת מקבלת את הקיימת).
  Future<void> flush(Profile profile) {
    if (!_network.online) return Future.value();
    final running = _running;
    if (running != null) return running;
    final run = _run(profile);
    _running = run;
    run.whenComplete(() {
      if (identical(_running, run)) _running = null;
    });
    return run;
  }

  Future<void> _run(Profile profile) async {
    try {
      for (final entry in _entries.where((e) => e.guardUid == profile.uid)) {
        try {
          await _send(profile, entry);
        } catch (_) {
          // נשאר בתור. ננסה שוב בפעם הבאה (חזרת קליטה, חזרה לאפליקציה, כל דקה).
        }
      }
    } finally {
      await _refresh();
    }
  }

  Future<void> _send(Profile profile, OutboxEntry entry) async {
    var e = entry;
    for (var i = 0; i < e.photos.length; i++) {
      if (e.photos[i].uploaded) continue;
      await _reports
          .setPhoto(
            photoPath(e.id, i),
            reportId: e.id,
            guardUid: e.guardUid,
            data: e.photos[i].bytes,
          )
          .timeout(timeout);
      e = e.withUploaded(i);
      await _store.put(e);
    }

    // אם הדיווח כבר נכתב בניסיון קודם (והמחיקה מהתור לא הספיקה), לא כותבים שוב.
    final exists = await _reports.reportExistsOnServer(e.id).timeout(timeout);
    if (!exists) {
      final item = e.checkItem;
      await _reports
          .commitReport(
            ReportWrite(
              id: e.id,
              type: e.type,
              guardUid: profile.uid,
              guardName: profile.name,
              note: e.note,
              alarm: e.alarm,
              alarmMode: e.alarmMode,
              photos: [
                for (var i = 0; i < e.photos.length; i++)
                  ReportPhoto(
                    path: photoPath(e.id, i),
                    w: e.photos[i].w,
                    h: e.photos[i].h,
                  ),
              ],
              shift: e.shift,
              clientTime: e.clientTime,
            ),
            check: item == null
                ? null
                : CheckWrite(
                    shift: e.shift,
                    item: item,
                    guardUid: profile.uid,
                    guardName: profile.name,
                    clientTime: e.clientTime,
                    reportId: e.id,
                  ),
          )
          .timeout(timeout);
    }
    await _store.delete(e.id);
  }

  void dispose() => _changes.close();
}

/// משימות של המשמרת שמחכות בתור בטלפון (`pendingItemIds`). רק של [guardUid]:
/// רשומה שנשארה בטלפון ממשתמש אחר לא תישלח מהחשבון הזה, ולכן היא לא נחשבת.
Set<String> pendingItemIds(
  List<OutboxEntry> outbox,
  String shift, {
  required String guardUid,
}) => {
  for (final e in outbox)
    if (e.guardUid == guardUid && e.shift == shift && e.checkItem != null)
      e.checkItem!.id,
};
