import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../features/checklist/models.dart';
import '../../features/reports/correction_data.dart';
import '../../features/reports/models.dart';
import '../repositories.dart';
import 'convert.dart';
import 'firestore_checklist_repository.dart';

typedef _Doc = DocumentSnapshot<Map<String, dynamic>>;

/// דיווח חדש בתוך [b], עם `createdAt` של השרת. לבד, או יחד עם סיור.
void addReport(WriteBatch b, FirebaseFirestore db, ReportWrite report) => b.set(
  db.doc('reports/${report.id}'),
  {...docTo(report.toDoc()), 'createdAt': FieldValue.serverTimestamp()},
);

/// `reports`, `versions` ו-`reportPhotos` ב-Firestore.
class FirestoreReportsRepository implements ReportsRepository {
  FirestoreReportsRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// תמונות שממתינות לשרת במטמון. התור מוותר אחרי דקה ומנסה שוב, ובלי זה
  /// Wi-Fi בלי אינטרנט היה מוסיף למטמון עותק של אותה תמונה בכל ניסיון.
  final _uploading = <String, ({Uint8List data, Future<void> done})>{};

  DocumentReference<Map<String, dynamic>> _report(String id) =>
      _db.doc('reports/$id');

  @override
  String newReportId() => _db.collection('reports').doc().id;

  @override
  Stream<List<Report>> watchShiftReports(String from, String to) => _db
      .collection('reports')
      .where('shift', isGreaterThanOrEqualTo: from)
      .where('shift', isLessThanOrEqualTo: to)
      .orderBy('shift')
      .snapshots(includeMetadataChanges: true)
      .map((q) => [for (final d in q.docs) _toReport(d)])
      .translateErrors();

  static Report _toReport(_Doc s) {
    final pending = s.metadata.hasPendingWrites;
    final d = docFrom(s.data()!);
    return Report.fromDoc(s.id, {
      ...d,
      // תיקון שעוד לא הגיע: שעת הטלפון במקום שעת השרת.
      if (pending && d['version'] != null && d['editedAt'] == null)
        'editedAt': DateTime.now(),
    }, pending: pending);
  }

  @override
  Future<void> setPhoto(
    String path, {
    required String reportId,
    required String guardUid,
    required Uint8List data,
  }) {
    final waiting = _uploading[path];
    if (waiting != null && listEquals(waiting.data, data)) return waiting.done;
    late final Future<void> done;
    done =
        translated(
          () => _db
              .doc(path)
              .set(
                docTo({
                  'reportId': reportId,
                  'guardUid': guardUid,
                  'data': data,
                }),
              ),
        ).whenComplete(() {
          if (identical(_uploading[path]?.done, done)) _uploading.remove(path);
        });
    _uploading[path] = (data: data, done: done);
    return done;
  }

  /// המסמך כמו שהוא בשרת. Firestore מוסיף גם לקריאה מהשרת את מה שעוד ממתין
  /// במטמון, ולכן קודם מחכים שהשרת יענה על הכתיבות האלה.
  Future<_Doc> _fromServer(String id) => translated(() async {
    const server = GetOptions(source: Source.server);
    var s = await _report(id).get(server);
    while (s.metadata.hasPendingWrites) {
      await _db.waitForPendingWrites();
      s = await _report(id).get(server);
    }
    return s;
  });

  @override
  Future<bool> reportExistsOnServer(String id) async =>
      (await _fromServer(id)).exists;

  @override
  Future<Report?> fetchReport(String id) async {
    final s = await _fromServer(id);
    return s.exists ? _toReport(s) : null;
  }

  @override
  Future<void> commitReport(ReportWrite report, {CheckWrite? check}) =>
      translated(() {
        final b = _db.batch();
        addReport(b, _db, report);
        if (check != null) addCheck(b, _db, check);
        return b.commit();
      });

  /// קודם מהמטמון: תמונה שנשמרה לא משתנה (FR-54.11).
  @override
  Future<Uint8List> loadPhoto(String path) => translated(() async {
    final ref = _db.doc(path);
    try {
      final s = await ref.get(const GetOptions(source: Source.cache));
      if (s.data()?['data'] case final Blob photo) return photo.bytes;
    } on FirebaseException {
      // אין במטמון.
    }
    final s = await ref.get(const GetOptions(source: Source.server));
    if (s.data()?['data'] case final Blob photo) return photo.bytes;
    throw const DataFailure('not-found');
  });

  @override
  Future<void> correctReport(CorrectionWrite c) => translated(() {
    final b = _db.batch()
      ..set(
        _report(c.reportId).collection('versions').doc('${c.previous.n}'),
        docTo(c.previous.toDoc()),
      )
      ..update(_report(c.reportId), {
        ...docTo(c.toUpdate()),
        'editedAt': FieldValue.serverTimestamp(),
      });
    return b.commit();
  });

  @override
  Stream<List<ReportVersion>> watchVersions(String reportId) =>
      _report(reportId)
          .collection('versions')
          .snapshots()
          .map(
            (q) => [
              for (final d in q.docs)
                ReportVersion.fromDoc(int.parse(d.id), docFrom(d.data())),
            ],
          )
          .translateErrors();
}
