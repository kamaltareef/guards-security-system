import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/profile.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../checklist/models.dart';
import '../checklist/shift.dart';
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

  final write = reports.commitReport(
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
final templateProvider = StreamProvider<ChecklistTemplate>(
  (ref) => ref.watch(checklistRepositoryProvider).watchTemplate(),
);

/// `useChecks(shift)`.
final checksProvider = StreamProvider.family<List<Check>, String>(
  (ref, shift) => ref.watch(checklistRepositoryProvider).watchChecks(shift),
);
