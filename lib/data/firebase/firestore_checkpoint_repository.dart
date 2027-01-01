import 'package:cloud_firestore/cloud_firestore.dart';

import '../../features/patrol/models.dart';
import '../repositories.dart';
import 'convert.dart';

/// `checkpoints`, `patrolMarkers` והקודים שלהם ב-Firestore.
class FirestoreCheckpointRepository implements CheckpointRepository {
  FirestoreCheckpointRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<List<Checkpoint>> watchCheckpoints() => _db
      .collection('checkpoints')
      .snapshots(includeMetadataChanges: true)
      .map(
        (q) => [
          for (final d in q.docs)
            Checkpoint.fromDoc(
              d.id,
              docFrom(d.data()),
              pending: d.metadata.hasPendingWrites,
            ),
        ],
      )
      .translateErrors();

  /// ההתחלה לפני הסיום, כמו ב-[MarkerKind].
  @override
  Stream<List<PatrolMarker>> watchMarkers() => _db
      .collection('patrolMarkers')
      .snapshots(includeMetadataChanges: true)
      .map(
        (q) => [
          for (final kind in MarkerKind.values)
            for (final d in q.docs)
              if (d.id == kind.value)
                PatrolMarker.fromDoc(
                  kind,
                  docFrom(d.data()),
                  pending: d.metadata.hasPendingWrites,
                ),
        ],
      )
      .translateErrors();

  @override
  Future<void> setCheckpoint(CheckpointWrite w) => _commit(
    doc: 'checkpoints/${w.pointId}',
    data: w.toDoc(),
    codeDoc: 'checkpointCodes/${w.pointId}',
    code: w.code,
  );

  @override
  Future<void> setMarker(MarkerWrite w) => _commit(
    doc: 'patrolMarkers/${w.kind.value}',
    data: w.toDoc(),
    codeDoc: 'patrolMarkerCodes/${w.kind.value}',
    code: w.code,
  );

  /// ה-hash והקוד ב-batch אחד: הכללים בודקים שהם תואמים (FR-54.9).
  Future<void> _commit({
    required String doc,
    required Map<String, Object?> data,
    required String codeDoc,
    required String? code,
  }) => translated(() {
    final b = _db.batch()
      ..set(_db.doc(doc), {
        ...docTo(data),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    if (code != null) b.set(_db.doc(codeDoc), {'code': code});
    return b.commit();
  });

  @override
  Future<String?> loadCode(String id) => _code('checkpointCodes/$id');

  @override
  Future<String?> loadMarkerCode(MarkerKind kind) =>
      _code('patrolMarkerCodes/${kind.value}');

  Future<String?> _code(String path) => translated(() async {
    final d = await _db.doc(path).get(const GetOptions(source: Source.server));
    return d.data()?['code'] as String?;
  });
}
