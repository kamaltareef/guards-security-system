import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../checklist/models.dart';
import 'models.dart';

// האחסון של התור בטלפון. במקור IndexedDB (`pkh-outbox`, טבלה `reports`, המפתח
// הוא מזהה הדיווח). כאן תיקייה עם קובץ JSON לכל דיווח ותמונה לכל תמונה.

/// תמונה בתור. `uploaded`: כבר נכתבה ל-`reportPhotos`, וממשיכים מהבאה.
class OutboxPhoto {
  const OutboxPhoto({
    required this.bytes,
    required this.w,
    required this.h,
    this.uploaded = false,
  });

  final Uint8List bytes;
  final int w;
  final int h;
  final bool uploaded;
}

/// תיקון של דיווח קיים שממתין בתור (FR-48.10): על איזו גרסה הוא נכתב, ומאיזה
/// מספר התמונות החדשות מתחילות.
typedef OutboxCorrection = ({
  String reportId,
  int baseVersion,
  int photoOffset,
  String reason,
});

/// `OutboxEntry`: דיווח עם תמונות שממתין בטלפון, או תיקון עם תמונות.
class OutboxEntry {
  const OutboxEntry({
    required this.id,
    required this.guardUid,
    required this.type,
    required this.note,
    required this.alarm,
    required this.alarmMode,
    required this.photos,
    required this.shift,
    required this.clientTime,
    this.checkItem,
    this.correction,
  });

  /// מזהה הדיווח ב-Firestore, קבוע מהרגע שנשמר. בתיקון: [correctionId].
  final String id;
  final String guardUid;
  final ReportType type;
  final String note;
  final bool? alarm;
  final AlarmMode? alarmMode;
  final List<OutboxPhoto> photos;
  final String shift;
  final DateTime clientTime;

  /// משימה בצ'ק ליסט שמסתמנת יחד עם הדיווח.
  final ChecklistItem? checkItem;

  /// לא `null`: תיקון של דיווח קיים. [guardUid] הוא מי שמתקן, והתוכן הוא
  /// התוכן החדש (בלי התמונות הקיימות).
  final OutboxCorrection? correction;

  /// הנתיב ב-`reportPhotos` של תמונה [i] ברשומה.
  String photoPathOf(int i) => switch (correction) {
    final c? => photoPath(c.reportId, c.photoOffset + i),
    null => photoPath(id, i),
  };

  OutboxEntry withUploaded(int i) => OutboxEntry(
    id: id,
    guardUid: guardUid,
    type: type,
    note: note,
    alarm: alarm,
    alarmMode: alarmMode,
    photos: [
      for (var j = 0; j < photos.length; j++)
        j == i
            ? OutboxPhoto(
                bytes: photos[j].bytes,
                w: photos[j].w,
                h: photos[j].h,
                uploaded: true,
              )
            : photos[j],
    ],
    shift: shift,
    clientTime: clientTime,
    checkItem: checkItem,
    correction: correction,
  );

  /// הכול חוץ מהבתים של התמונות.
  Map<String, Object?> toJson() => {
    'id': id,
    'guardUid': guardUid,
    'type': type.value,
    'note': note,
    'alarm': alarm,
    'alarmMode': alarmMode?.value,
    'photos': [
      for (final p in photos) {'w': p.w, 'h': p.h, 'uploaded': p.uploaded},
    ],
    'shift': shift,
    'clientTime': clientTime.millisecondsSinceEpoch,
    'checkItem': checkItem?.toDoc(),
    if (correction case final c?)
      'correction': {
        'reportId': c.reportId,
        'baseVersion': c.baseVersion,
        'photoOffset': c.photoOffset,
        'reason': c.reason,
      },
  };

  factory OutboxEntry.fromJson(
    Map<String, Object?> j,
    List<Uint8List> photoBytes,
  ) {
    final photos = (j['photos'] as List).cast<Map<String, Object?>>();
    final check = j['checkItem'] as Map<String, Object?>?;
    final fix = j['correction'] as Map<String, Object?>?;
    return OutboxEntry(
      id: j['id'] as String,
      guardUid: j['guardUid'] as String,
      type: ReportType.parse(j['type'])!,
      note: j['note'] as String,
      alarm: j['alarm'] as bool?,
      alarmMode: AlarmMode.parse(j['alarmMode']),
      photos: [
        for (var i = 0; i < photos.length; i++)
          OutboxPhoto(
            bytes: photoBytes[i],
            w: photos[i]['w'] as int,
            h: photos[i]['h'] as int,
            uploaded: photos[i]['uploaded'] as bool,
          ),
      ],
      shift: j['shift'] as String,
      clientTime: DateTime.fromMillisecondsSinceEpoch(j['clientTime'] as int),
      checkItem: check == null ? null : ChecklistItem.fromDoc(check),
      correction: fix == null
          ? null
          : (
              reportId: fix['reportId'] as String,
              baseVersion: fix['baseVersion'] as int,
              photoOffset: fix['photoOffset'] as int,
              reason: fix['reason'] as String,
            ),
    );
  }
}

abstract interface class OutboxStore {
  Future<List<OutboxEntry>> load();

  /// שומר או מחליף את הרשומה (`set(entry.id, entry)`).
  Future<void> put(OutboxEntry entry);

  Future<void> delete(String id);

  Future<void> clear();
}

/// בזיכרון, לבדיקות.
class MemoryOutboxStore implements OutboxStore {
  final entries = <String, OutboxEntry>{};

  @override
  Future<List<OutboxEntry>> load() async => entries.values.toList();

  @override
  Future<void> put(OutboxEntry entry) async => entries[entry.id] = entry;

  @override
  Future<void> delete(String id) async => entries.remove(id);

  @override
  Future<void> clear() async => entries.clear();
}

/// מזהה של דיווח: אותיות וספרות בלבד (כמו `reportPhotos` ב-`firestore.rules`).
/// המזהה נכנס לשמות קבצים, ולכן מזהה אחר (למשל עם `/` או `..`) נדחה.
final _safeId = RegExp(r'^[A-Za-z0-9]{1,40}$');

bool isSafeOutboxId(String id) => _safeId.hasMatch(id);

/// המזהה של תיקון בתור: הדיווח והגרסה שהתיקון יוצר. אותיות וספרות, כמו דיווח.
String correctionId(String reportId, int version) => '${reportId}v$version';

/// בתיקייה בטלפון: `{id}.json`, ולצידו `{id}-{n}.jpg` לכל תמונה (`n` מ-1).
/// התמונות לא משתנות, ולכן נכתבות פעם אחת. ה-JSON נכתב לקובץ זמני ומוחלף,
/// כדי שכיבוי באמצע לא ישאיר רשומה שבורה.
class FileOutboxStore implements OutboxStore {
  FileOutboxStore(this._dir);

  final Future<Directory> Function() _dir;
  Directory? _resolved;

  Future<Directory> _folder() async =>
      _resolved ??= await (await _dir()).create(recursive: true);

  File _photo(Directory d, String id, int i) =>
      File('${d.path}/$id-${i + 1}.jpg');

  @override
  Future<List<OutboxEntry>> load() async {
    final d = await _folder();
    final out = <OutboxEntry>[];
    await for (final f in d.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        final j = jsonDecode(await f.readAsString()) as Map<String, Object?>;
        final id = j['id'] as String;
        // קובץ שהשם שלו לא תואם למזהה שבתוכו נערך מבחוץ.
        if (!isSafeOutboxId(id) || f.uri.pathSegments.last != '$id.json') {
          continue;
        }
        final count = (j['photos'] as List).length;
        final bytes = [
          for (var i = 0; i < count; i++) await _photo(d, id, i).readAsBytes(),
        ];
        out.add(OutboxEntry.fromJson(j, bytes));
      } catch (_) {
        // רשומה פגומה לא מפילה את כל התור.
      }
    }
    return out;
  }

  @override
  Future<void> put(OutboxEntry entry) async {
    if (!isSafeOutboxId(entry.id)) {
      throw ArgumentError.value(entry.id, 'entry.id', 'not a report id');
    }
    final d = await _folder();
    for (var i = 0; i < entry.photos.length; i++) {
      final f = _photo(d, entry.id, i);
      if (!await f.exists()) await f.writeAsBytes(entry.photos[i].bytes);
    }
    final tmp = File('${d.path}/${entry.id}.json.tmp');
    await tmp.writeAsString(jsonEncode(entry.toJson()), flush: true);
    await tmp.rename('${d.path}/${entry.id}.json');
  }

  @override
  Future<void> delete(String id) async {
    if (!isSafeOutboxId(id)) return;
    final d = await _folder();
    final json = File('${d.path}/$id.json');
    if (await json.exists()) await json.delete();
    await for (final f in d.list()) {
      if (f is File && f.uri.pathSegments.last.startsWith('$id-')) {
        await f.delete();
      }
    }
  }

  @override
  Future<void> clear() async {
    final d = await _folder();
    await for (final f in d.list()) {
      await f.delete(recursive: true);
    }
  }
}
