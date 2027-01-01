import 'package:cloud_firestore/cloud_firestore.dart';

import '../../features/checklist/models.dart';
import '../../features/patrol/models.dart';
import '../../features/reports/models.dart';
import '../repositories.dart';
import 'convert.dart';
import 'firestore_checklist_repository.dart';
import 'firestore_reports_repository.dart';

/// `patrols` ב-Firestore. בלי קליטה הכתיבות מחכות במטמון, ונשלחות לפי הסדר:
/// ההתחלה, הסריקות, והסוף.
class FirestorePatrolRepository implements PatrolRepository {
  FirestorePatrolRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _patrol(String id) =>
      _db.doc('patrols/$id');

  @override
  String newPatrolId() => _db.collection('patrols').doc().id;

  @override
  Future<void> startPatrol(PatrolStart p) => translated(
    () => _patrol(p.id)
        .set({...docTo(p.toDoc()), 'startedAt': FieldValue.serverTimestamp()}),
  );

  @override
  Future<void> recordScans(String patrolId, List<PatrolScan> scans) =>
      translated(
        () => _patrol(patrolId).update(
          docTo({
            'scans': [for (final s in scans) s.toDoc()],
            'scannedIds': scannedIdsOf(scans),
          }),
        ),
      );

  @override
  Future<void> finishPatrol(
    PatrolFinish f, {
    required ReportWrite report,
    CheckWrite? check,
  }) => translated(() {
    final b = _db.batch()
      ..update(_patrol(f.patrolId), {
        ...docTo(f.toUpdate()),
        'endedAt': FieldValue.serverTimestamp(),
      });
    addReport(b, _db, report);
    if (check != null) addCheck(b, _db, check);
    return b.commit();
  });

  @override
  Future<void> cancelPatrol(String patrolId, {required DateTime clientEnd}) =>
      translated(
        () => _patrol(patrolId).update({
          ...docTo({
            'status': PatrolStatus.cancelled.value,
            'clientEnd': clientEnd,
          }),
          'endedAt': FieldValue.serverTimestamp(),
        }),
      );

  @override
  Stream<Patrol?> watchPatrol(String id) =>
      _patrol(id)
          .snapshots(includeMetadataChanges: true)
          .map(
            (s) => s.exists
                ? Patrol.fromDoc(
                    s.id,
                    docFrom(s.data()!),
                    pending: s.metadata.hasPendingWrites,
                  )
                : null,
          )
          .translateErrors();
}
