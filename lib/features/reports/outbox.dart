import 'dart:async';

import '../../data/profile.dart';
import '../../data/repositories.dart';
import '../checklist/models.dart';
import 'correction_data.dart';
import 'models.dart';
import 'outbox_store.dart';

// `outbox.ts` (סעיף 5.6 במפרט): תור הדיווחים עם תמונות. כל דיווח כזה נשמר קודם
// בטלפון, ונשלח כשיש קליטה: התמונות עולות אחת אחת ל-`reportPhotos` (מה שעלה
// מסומן), ואז נכתב הדיווח. אם השליחה נקטעת, ממשיכים מאותה נקודה.
// תיקון עם תמונות (FR-48.10) עובר באותה דרך, אבל קודם בודק בשרת שהדיווח לא
// תוקן בינתיים. תיקון שנדחה לא נשאר בתור (שונה מתקלה 3).

/// מה קרה לתיקון שנמחק מהתור בלי להישמר.
enum CorrectionNotice {
  /// מישהו אחר תיקן את הדיווח בינתיים.
  conflict,

  /// השרת דחה (למשל הדיווח כבר לא בטווח).
  rejected,
}

/// "הדיווח עודכן בינתיים. פתחו אותו שוב ובדקו." (FR-48, חלק 9).
const conflictMessage = 'הדיווח עודכן בינתיים. פתחו אותו שוב ובדקו.';

String correctionNoticeText(CorrectionNotice n) => switch (n) {
  CorrectionNotice.conflict => conflictMessage,
  CorrectionNotice.rejected => 'לא הצלחנו לשמור את התיקון. נסו שוב.',
};

/// `commitReport`, כשדחייה של דיווח שכבר שמור בשרת היא הצלחה: השרת שמר,
/// והתשובה לא הגיעה או שהכתיבה נשלחה פעמיים (FR-54.14).
Future<void> commitOnce(
  ReportsRepository reports,
  ReportWrite report, {
  CheckWrite? check,
}) async {
  try {
    await reports.commitReport(report, check: check);
  } on DataFailure catch (f) {
    if (f.code != 'permission-denied') rethrow;
    final saved = await reports
        .reportExistsOnServer(report.id)
        .then((v) => v, onError: (Object _) => false);
    if (!saved) rethrow;
  }
}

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
  final _notices = StreamController<CorrectionNotice>.broadcast();
  final _dropped = <String, CorrectionNotice>{};
  Future<void>? _running;

  /// תיקון שנמחק מהתור בלי להישמר. המעטפת מציגה הודעה.
  Stream<CorrectionNotice> get notices => _notices.stream;

  /// למה התיקון [id] נמחק מהתור, אם נמחק בלי להישמר. נקרא פעם אחת.
  CorrectionNotice? takeDropped(String id) => _dropped.remove(id);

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

  /// יש לדיווח [reportId] תיקון שממתין בתור (FR-48.15).
  bool hasCorrection(String reportId) =>
      _entries.any((e) => e.correction?.reportId == reportId);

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
    if (entry.correction != null) return _sendCorrection(profile, entry);
    var e = entry;
    for (var i = 0; i < e.photos.length; i++) {
      if (e.photos[i].uploaded) continue;
      await _reports
          .setPhoto(
            e.photoPathOf(i),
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
      await commitOnce(
        _reports,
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
                path: e.photoPathOf(i),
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
      ).timeout(timeout);
    }
    await _store.delete(e.id);
  }

  Future<void> _sendCorrection(Profile profile, OutboxEntry entry) async {
    final c = entry.correction!;
    var e = entry;
    final server = await _reports.fetchReport(c.reportId).timeout(timeout);
    if (server == null) return _drop(e, CorrectionNotice.rejected);
    if (server.version != c.baseVersion) {
      // נשמר בניסיון קודם, והמחיקה מהתור לא הספיקה.
      final mine =
          server.version == c.baseVersion + 1 &&
          server.editedBy == profile.uid &&
          server.editReason == c.reason &&
          server.photos.length == c.photoOffset + e.photos.length;
      if (mine) return _store.delete(e.id);
      return _drop(e, CorrectionNotice.conflict);
    }

    final write = CorrectionWrite.of(
      server,
      ReportContent(
        note: e.note,
        alarm: e.alarm,
        alarmMode: e.alarmMode,
        photos: [
          ...server.photos,
          for (var i = 0; i < e.photos.length; i++)
            ReportPhoto(
              path: e.photoPathOf(i),
              w: e.photos[i].w,
              h: e.photos[i].h,
            ),
        ],
      ),
      by: profile,
      reason: c.reason,
    );
    try {
      for (var i = 0; i < e.photos.length; i++) {
        if (e.photos[i].uploaded) continue;
        await _reports
            .setPhoto(
              e.photoPathOf(i),
              reportId: c.reportId,
              guardUid: profile.uid,
              data: e.photos[i].bytes,
            )
            .timeout(timeout);
        e = e.withUploaded(i);
        await _store.put(e);
      }
      await _reports.correctReport(write).timeout(timeout);
    } on DataFailure catch (f) {
      // דחייה (של תמונה או של התיקון) לא תשתנה בניסיון הבא: לא נשאר בתור.
      if (f.code != 'permission-denied') rethrow;
      // אולי ניסיון קודם שלנו כבר נשמר, ואולי מישהו תיקן בדיוק עכשיו.
      final now = await _reports.fetchReport(c.reportId).timeout(timeout);
      if (isSaved(write, now)) return _store.delete(e.id);
      return _drop(
        e,
        now != null && now.version != c.baseVersion
            ? CorrectionNotice.conflict
            : CorrectionNotice.rejected,
      );
    }
    await _store.delete(e.id);
  }

  Future<void> _drop(OutboxEntry e, CorrectionNotice why) async {
    await _store.delete(e.id);
    _dropped[e.id] = why;
    notify(why);
  }

  /// הודעה על תיקון שלא נשמר, גם כזה שלא עבר בתור (נכתב ישר ונדחה אחר כך).
  void notify(CorrectionNotice why) {
    if (!_notices.isClosed) _notices.add(why);
  }

  void dispose() {
    _changes.close();
    _notices.close();
  }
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
