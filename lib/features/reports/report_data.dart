import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/profile.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../checklist/models.dart';
import '../checklist/shift.dart';
import 'correction_data.dart';
import 'models.dart';
import 'outbox.dart';
import 'outbox_store.dart';

// `src/features/reports/data.ts` (סעיף 5.6 במפרט), והחלק של הצ'ק ליסט שהטופס
// צריך (`useTemplate`, `useChecks`).

enum SendResult { sent, queued }

/// שולח דיווח. [checkItem]: משימה בצ'ק ליסט שמסתמנת יחד איתו.
/// עם תמונות: נשמר קודם בתור בטלפון ונשלח משם, כך שגם בלי קליטה הוא לא הולך
/// לאיבוד. בלי תמונות: נכתב ישר, ו-Firestore מחזיק את הכתיבה עד שחוזרת קליטה.
/// [SendResult.queued]: נשמר בטלפון ויישלח כשתחזור הקליטה.
Future<SendResult> sendReport({
  required ReportsRepository reports,
  required Outbox outbox,
  required NetworkStatus network,
  required Profile profile,
  required Draft draft,
  ChecklistItem? checkItem,
  DateTime? now,
}) async {
  final type = draft.type!;
  final id = reports.newReportId();
  final time = now ?? DateTime.now();
  final shift = shiftKey(time);
  final note = draft.note.trim();
  final alarm = type.alarm != null ? draft.alarm : null;
  final alarmMode = type.alarmModes && draft.alarm ? draft.alarmMode : null;
  // תמונה שסיימה להידחס אחרי מעבר לסוג בלי תמונות לא נשלחת.
  final photos = type.photos ? draft.photos : const <DraftPhoto>[];

  if (photos.isNotEmpty) {
    await outbox.enqueue(
      OutboxEntry(
        id: id,
        guardUid: profile.uid,
        type: type,
        note: note,
        alarm: alarm,
        alarmMode: alarmMode,
        photos: [
          for (final p in photos) OutboxPhoto(bytes: p.bytes, w: p.w, h: p.h),
        ],
        shift: shift,
        clientTime: time,
        checkItem: checkItem,
      ),
    );
    await outbox.flush(profile);
    return outbox.isQueued(id) ? SendResult.queued : SendResult.sent;
  }

  final write = commitOnce(
    reports,
    ReportWrite(
      id: id,
      type: type,
      guardUid: profile.uid,
      guardName: profile.name,
      note: note,
      alarm: alarm,
      alarmMode: alarmMode,
      photos: const [],
      shift: shift,
      clientTime: time,
    ),
    check: checkItem == null
        ? null
        : CheckWrite(
            shift: shift,
            item: checkItem,
            guardUid: profile.uid,
            guardName: profile.name,
            clientTime: time,
            reportId: id,
          ),
  );
  if (!network.online) {
    write.ignore();
    return SendResult.queued;
  }
  await write;
  return SendResult.sent;
}

enum CorrectionResult {
  sent,
  queued,

  /// נמחק מהתור בלי להישמר. ההודעה מגיעה מ-[Outbox.notices].
  dropped,
}

/// שומר תיקון (FR-48.9 – FR-48.11). [server]: הדיווח כמו שהוא מוצג, שכבר בשרת.
/// בלי תמונות חדשות נכתב ישר (המטמון של Firestore); עם תמונות עובר דרך התור.
/// דחייה של השרת: [DataFailure], או [CorrectionConflict] אם הדיווח תוקן
/// בינתיים.
Future<CorrectionResult> sendCorrection({
  required ReportsRepository reports,
  required Outbox outbox,
  required NetworkStatus network,
  required Profile profile,
  required Report server,
  required CorrectionDraft draft,
  DateTime? now,
}) async {
  final reason = draft.reason.trim();
  if (draft.newPhotos.isNotEmpty) {
    final id = correctionId(server.id, server.version + 1);
    final next = correctedContent(server, draft);
    await outbox.enqueue(
      OutboxEntry(
        id: id,
        guardUid: profile.uid,
        type: server.type,
        note: next.note,
        alarm: next.alarm,
        alarmMode: next.alarmMode,
        photos: [
          for (final p in draft.newPhotos)
            OutboxPhoto(bytes: p.bytes, w: p.w, h: p.h),
        ],
        shift: server.shift,
        clientTime: now ?? DateTime.now(),
        correction: (
          reportId: server.id,
          baseVersion: server.version,
          photoOffset: server.photos.length,
          reason: reason,
        ),
      ),
    );
    await outbox.flush(profile);
    if (outbox.isQueued(id)) return CorrectionResult.queued;
    return outbox.takeDropped(id) == null
        ? CorrectionResult.sent
        : CorrectionResult.dropped;
  }

  final correction = CorrectionWrite.of(
    server,
    correctedContent(server, draft),
    by: profile,
    reason: reason,
  );
  final write = reports.correctReport(correction);
  if (!network.online) {
    // נשלח כשהקליטה חוזרת. אם נדחה, ההודעה מגיעה דרך המעטפת.
    write.then(
      (_) {},
      onError: (Object _) async {
        final now = await reports
            .fetchReport(server.id)
            .then<Report?>((r) => r, onError: (Object _) => null);
        if (isSaved(correction, now)) return;
        outbox.notify(
          now != null && now.version != server.version
              ? CorrectionNotice.conflict
              : CorrectionNotice.rejected,
        );
      },
    );
    return CorrectionResult.queued;
  }
  try {
    await write;
  } on DataFailure catch (f) {
    if (f.code == 'permission-denied') {
      final now = await reports
          .fetchReport(server.id)
          .then<Report?>((r) => r, onError: (Object _) => null);
      if (isSaved(correction, now)) return CorrectionResult.sent;
      if (now != null && now.version != server.version) {
        throw const CorrectionConflict();
      }
    }
    rethrow;
  }
  return CorrectionResult.sent;
}

/// מישהו תיקן את הדיווח בין הפתיחה לשמירה.
class CorrectionConflict implements Exception {
  const CorrectionConflict();
}

/// האחסון של התור. בבדיקות מחליפים ב-[MemoryOutboxStore].
final outboxStoreProvider = Provider<OutboxStore>(
  (ref) => FileOutboxStore(
    () async =>
        Directory('${(await getApplicationSupportDirectory()).path}/outbox'),
  ),
);

final outboxProvider = Provider<Outbox>((ref) {
  final outbox = Outbox(
    store: ref.watch(outboxStoreProvider),
    reports: ref.watch(reportsRepositoryProvider),
    network: ref.watch(networkProvider),
  );
  ref.onDispose(outbox.dispose);
  return outbox;
});

/// `useOutbox()`.
final outboxEntriesProvider = StreamProvider<List<OutboxEntry>>(
  (ref) => ref.watch(outboxProvider).watch(),
);

/// `useTemplate()`.
final templateProvider = StreamProvider<ChecklistTemplate>((ref) {
  ref.reloadPerUser();
  return ref.watch(checklistRepositoryProvider).watchTemplate();
});

/// `useChecks(shift)`.
final checksProvider = StreamProvider.family<List<Check>, String>((ref, shift) {
  ref.reloadPerUser();
  return ref.watch(checklistRepositoryProvider).watchChecks(shift);
});
