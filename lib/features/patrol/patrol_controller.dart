import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:path_provider/path_provider.dart';

import '../../core/widgets/toast.dart';
import '../../data/profile.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../checklist/checklist_data.dart';
import '../checklist/models.dart';
import '../checklist/shift.dart';
import '../reports/models.dart';
import '../reports/outbox.dart';
import '../reports/report_data.dart';
import 'models.dart';
import 'patrol_data.dart';
import 'patrol_store.dart';

// הסיור הפעיל של המשתמש (FR-43): ההתחלה, הסריקות, השמירה והביטול. המקור הוא
// הקובץ בטלפון ([PatrolStore]); השרת מקבל את ההתחלה, כל סריקה, והסוף.

/// האחסון של הסיור הפעיל. בבדיקות מחליפים ב-[MemoryPatrolStore].
final patrolStoreProvider = Provider<PatrolStore>(
  (ref) => FilePatrolStore(
    () async =>
        Directory('${(await getApplicationSupportDirectory()).path}/patrol'),
  ),
);

/// נקודות הביקורת, בזמן אמת.
final checkpointsProvider = StreamProvider<List<Checkpoint>>((ref) {
  ref.reloadPerUser();
  return ref.watch(checkpointRepositoryProvider).watchCheckpoints();
});

/// ברקוד ההתחלה וברקוד הסיום (FR-43.19, FR-43.20).
final markersProvider = StreamProvider<List<PatrolMarker>>((ref) {
  ref.reloadPerUser();
  return ref.watch(checkpointRepositoryProvider).watchMarkers();
});

/// `patrols/{id}`. שומר אחר מקבל שגיאה (`permission-denied`).
final patrolProvider = StreamProvider.autoDispose.family<Patrol?, String>(
  (ref, id) => ref.watch(patrolRepositoryProvider).watchPatrol(id),
);

/// כל כמה זמן בודקים אם הגיע הסוף האוטומטי (FR-43.10).
const patrolCheckInterval = Duration(seconds: 30);

/// כמה מחכים לשרת בסוף סיור. אחר כך הכתיבה נשארת במטמון ונשלחת לבד.
const _serverWait = Duration(seconds: 10);

const autoEndSaved = 'הסיור הסתיים אוטומטית';
const autoEndCancelled = 'הסיור הסתיים בלי תיעוד ולא נרשם.';
const saveFailed = 'לא הצלחנו לשמור את הסיור. נסו שוב.';

/// מה קרה לסיור שנגמר לבד, או ב"לסיים עכשיו".
enum PatrolEnd { saved, cancelled }

final patrolControllerProvider =
    NotifierProvider<PatrolController, ActivePatrol?>(PatrolController.new);

class PatrolController extends Notifier<ActivePatrol?> {
  Timer? _timer;

  @override
  ActivePatrol? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  DateTime _now() => ref.read(clockProvider)();

  /// `ref.read(x.future)` של stream שאף מסך לא מאזין לו לא נגמר ב-Riverpod 3
  /// (הוא מושהה), ולכן מאזינים עד שהערך מגיע.
  Future<T> _read<T>(ProviderListenable<Future<T>> provider) async {
    final sub = ref.listen(provider, (_, _) {});
    try {
      return await sub.read();
    } finally {
      sub.close();
    }
  }

  PatrolStore get _store => ref.read(patrolStoreProvider);
  PatrolRepository get _repo => ref.read(patrolRepositoryProvider);

  void _watchDeadline() {
    _timer?.cancel();
    _timer = Timer.periodic(patrolCheckInterval, (_) => _checkDeadline());
  }

  Future<void> _checkDeadline() async {
    final p = state;
    if (p == null || _now().isBefore(patrolDeadline(p.start))) return;
    final end = await endNow();
    toast(end == PatrolEnd.saved ? autoEndSaved : autoEndCancelled);
  }

  /// בפתיחה: הסיור שנשאר בטלפון (FR-43.9). של משתמש אחר נמחק. סיור שעבר
  /// את הזמן שלו מסתיים מיד, ואז מחזירים `null`.
  Future<ActivePatrol?> restore(Profile profile) async {
    if (state != null) return state;
    final saved = await _store.load();
    if (saved == null) return null;
    if (saved.guardUid != profile.uid) {
      await _store.clear();
      return null;
    }
    state = saved;
    if (!_now().isBefore(patrolDeadline(saved.start))) {
      final end = await endNow();
      toast(end == PatrolEnd.saved ? autoEndSaved : autoEndCancelled);
      return null;
    }
    _watchDeadline();
    return saved;
  }

  /// "התחלת סיור", לפני המצלמה: למה אי אפשר להתחיל (FR-43.2), או `null`.
  Future<String?> canStart() async {
    try {
      final all = await _read(checkpointsProvider.future);
      final markers = await _read(markersProvider.future);
      return startProblem(
        _now(),
        all,
        hasActive: state != null,
        markers: markers,
      );
    } catch (_) {
      return noActiveCheckpoints;
    }
  }

  /// סריקה של ברקוד ההתחלה (FR-43.19): מחזיר למה הסיור לא התחיל, או `null`
  /// כשהתחיל. שעת הסריקה היא שעת ההתחלה. [itemId]: משימת הצ'ק ליסט שממנה
  /// התחיל.
  Future<String?> start(
    Profile profile, {
    required String code,
    String? itemId,
  }) async {
    final now = _now();
    final List<Checkpoint> all;
    final List<PatrolMarker> markers;
    try {
      all = await _read(checkpointsProvider.future);
      markers = await _read(markersProvider.future);
    } catch (_) {
      return noActiveCheckpoints;
    }
    final problem =
        startProblem(now, all, hasActive: state != null, markers: markers) ??
        checkStartScan(code, markers);
    if (problem != null) return problem;
    final expected = expectedAtStart(all);
    final p = ActivePatrol(
      id: _repo.newPatrolId(),
      guardUid: profile.uid,
      guardName: profile.name,
      shift: shiftKey(now),
      start: now,
      // המסלול נוסף בשלב T2. בינתיים כל סיור בלי מסלול.
      route: false,
      expected: [for (final c in expected) (id: c.id, name: c.name)],
      itemId: itemId,
    );
    await _store.save(p);
    state = p;
    _watchDeadline();
    // נשמר במטמון גם בלי קליטה. השמירה בסוף מכילה את כל הסריקות.
    _repo
        .startPatrol(
          PatrolStart(
            id: p.id,
            guardUid: p.guardUid,
            guardName: p.guardName,
            shift: p.shift,
            clientStart: p.start,
            route: p.route,
            expected: p.expectedIds,
            itemId: itemId,
          ),
        )
        .ignore();
    return null;
  }

  /// סריקה בסיור הפעיל (FR-44.6, FR-44.7). ברקוד הסיום שומר את הסיור אם
  /// כל הנקודות נסרקו ([ScanSaved]), ואחרת אומר מה חסר (FR-43.20).
  Future<ScanOutcome> scan(
    String code, {
    ScanMethod method = ScanMethod.qr,
  }) async {
    final p = state;
    if (p == null) return const ScanError(scanUnknown);
    final List<Checkpoint> all;
    final List<PatrolMarker> markers;
    try {
      all = await _read(checkpointsProvider.future);
      markers = await _read(markersProvider.future);
    } catch (_) {
      return const ScanError(scanUnknown);
    }
    final outcome = checkScan(
      code,
      all,
      expected: p.expectedIds,
      scanned: p.scannedIds,
      markers: markers,
    );
    if (outcome is ScanEnd) {
      if (!p.complete) return ScanError(missingText(p.missing));
      try {
        final r = await finish();
        return ScanSaved(queued: r.result == SendResult.queued);
      } catch (_) {
        return const ScanError(saveFailed);
      }
    }
    if (outcome is ScanOk) {
      final c = outcome.checkpoint;
      final next = p.withScans([
        ...p.scans,
        PatrolScan(
          checkpointId: c.id,
          name: c.name,
          // אלפיות שנייה, כמו בקובץ. הכללים דוחים סריקה ששעתה השתנתה, וכך היה
          // קורה אחרי סגירה של האפליקציה באמצע סיור.
          time: DateTime.fromMillisecondsSinceEpoch(
            _now().millisecondsSinceEpoch,
          ),
          method: method,
        ),
      ]);
      state = next;
      await _store.save(next);
      _repo.recordScans(next.id, next.scans).ignore();
    }
    return outcome;
  }

  /// "שמירת הסיור" (FR-43.11): הסיור, דיווח הסיור והמשימה ב-batch אחד. רק
  /// כשכל הנקודות נסרקו. בלי קליטה, או כשהשרת לא עונה, [SendResult.queued].
  /// דחייה של השרת: [DataFailure], והסיור נשאר פעיל.
  Future<({SendResult result, ChecklistItem? item})> finish({
    String note = '',
  }) async {
    final p = state;
    if (p == null || !p.complete) {
      throw StateError('the patrol is not complete');
    }
    final profile = (uid: p.guardUid, name: p.guardName);
    final item = await _itemToMark(p);
    final reports = ref.read(reportsRepositoryProvider);
    // מזהה קבוע: אם האפליקציה נסגרה אחרי שהסיור נשלח, השמירה הבאה מזהה את
    // הדיווח שכבר קיים, ולא נשמר סיור פעמיים (FR-54.14).
    final reportId = p.id;
    final now = _now();
    final write = _repo.finishPatrol(
      PatrolFinish(
        patrolId: p.id,
        reportId: reportId,
        scans: p.scans,
        points: p.points,
        distanceM: 0,
        clientEnd: now,
      ),
      report: ReportWrite(
        id: reportId,
        type: ReportType.patrol,
        guardUid: profile.uid,
        guardName: profile.name,
        note: note.trim(),
        alarm: null,
        alarmMode: null,
        photos: const [],
        shift: p.shift,
        clientTime: now,
        patrolId: p.id,
      ),
      check: item == null
          ? null
          : CheckWrite(
              shift: p.shift,
              item: item,
              guardUid: profile.uid,
              guardName: profile.name,
              clientTime: now,
              reportId: reportId,
            ),
    );
    if (!ref.read(networkProvider).online) {
      write.ignore();
      await _clear();
      return (result: SendResult.queued, item: item);
    }
    var result = SendResult.sent;
    try {
      await write.timeout(_serverWait);
    } on TimeoutException {
      result = SendResult.queued;
    } on DataFailure {
      final saved = await reports
          .reportExistsOnServer(reportId)
          .timeout(_serverWait)
          .then((v) => v, onError: (Object _) => false);
      if (!saved) rethrow;
    }
    await _clear();
    return (result: result, item: item);
  }

  Future<ChecklistItem?> _itemToMark(ActivePatrol p) async {
    try {
      final template = await _read(templateProvider.future);
      final checks = await _read(checksProvider(p.shift).future);
      final pending = pendingItemIds(
        ref.read(outboxEntriesProvider).value ?? const [],
        p.shift,
        guardUid: p.guardUid,
      );
      return patrolItemToMark(template, checks, pending, from: p.itemId);
    } catch (_) {
      return null;
    }
  }

  /// "ביטול הסיור" (FR-43.18): לא נרשם ביומן ולא מסמן משימה. עם [wait]
  /// מחכה לשרת עד הזמן הזה (ביציאה מהחשבון, כשאחריה כבר אין בשם מי לכתוב).
  Future<void> cancel({Duration? wait}) async {
    final p = state;
    if (p == null) return;
    await _clear();
    final write = _repo.cancelPatrol(p.id, clientEnd: _now());
    if (wait == null) {
      write.ignore();
      return;
    }
    try {
      await write.timeout(wait);
    } catch (_) {
      // לא הגיע: נשאר במטמון, כמו כל כתיבה.
    }
  }

  /// סוף בלי "סיום סיור": אוטומטי, "לסיים עכשיו", או יציאה מהחשבון
  /// (FR-43.10). סיור שתועד נשמר כאילו נלחץ "סיום סיור"; אחר מתבטל.
  Future<PatrolEnd> endNow({Duration? wait}) async {
    final p = state;
    if (p == null) return PatrolEnd.cancelled;
    if (p.complete) {
      try {
        await finish();
        return PatrolEnd.saved;
      } catch (_) {
        // נדחה: הסיור לא יכול להישמר, ולכן מתבטל.
      }
    }
    await cancel(wait: wait);
    return PatrolEnd.cancelled;
  }

  /// יציאה מהחשבון: מסיים את הסיור לפני היציאה, ומחכה לשרת עד [_serverWait].
  Future<void> endForSignOut() async {
    try {
      await endNow(wait: _serverWait);
    } catch (_) {
      // היציאה לא נעצרת בגלל הסיור.
    }
    _timer?.cancel();
    state = null;
    try {
      await _store.clear();
    } catch (_) {
      // גם קובץ שלא נמחק לא עוצר את היציאה.
    }
  }

  Future<void> _clear() async {
    _timer?.cancel();
    state = null;
    await _store.clear();
  }
}
