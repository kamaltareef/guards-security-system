import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../features/checklist/models.dart';
import '../repositories.dart';
import 'convert.dart';

/// סימון חדש בתוך [b], עם `at` של השרת. לבד, או יחד עם דיווח או סיור.
void addCheck(WriteBatch b, FirebaseFirestore db, CheckWrite check) => b.set(
  db.collection('checks').doc(),
  {...docTo(check.toDoc()), 'at': FieldValue.serverTimestamp()},
);

/// `checklist/main` ו-`checks` ב-Firestore.
class FirestoreChecklistRepository implements ChecklistRepository {
  FirestoreChecklistRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> get _main =>
      _db.doc('checklist/main');

  @override
  Stream<ChecklistTemplate> watchTemplate() => _main
      .snapshots()
      .map((s) {
        final items = s.exists ? docFrom(s.data()!)['items'] : null;
        if (items is! List) return defaultTemplate;
        return ChecklistTemplate([
          for (final i in items)
            ChecklistItem.fromDoc(i as Map<String, Object?>),
        ]);
      })
      .transform(
        StreamTransformer.fromHandlers(
          handleError: (_, _, sink) => sink.add(defaultTemplate),
        ),
      );

  @override
  Future<void> saveTemplate(List<ChecklistItem> items, {required String by}) =>
      translated(
        () => _main.set({
          'items': [for (final i in items) i.toDoc()],
          'updatedBy': by,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );

  /// המיון לפי שעה בטלפון: סינון ומיון לפי שני שדות היו דורשים אינדקס.
  @override
  Stream<List<Check>> watchChecks(String shift) => _db
      .collection('checks')
      .where('shift', isEqualTo: shift)
      .snapshots(includeMetadataChanges: true)
      .map(
        (q) => [
          for (final d in q.docs)
            Check.fromDoc(
              d.id,
              docFrom(d.data()),
              pending: d.metadata.hasPendingWrites,
            ),
        ]..sort((a, b) => a.time.compareTo(b.time)),
      )
      .translateErrors();

  @override
  Future<void> commitCheck(CheckWrite check) => translated(() {
    final b = _db.batch();
    addCheck(b, _db, check);
    return b.commit();
  });
}
