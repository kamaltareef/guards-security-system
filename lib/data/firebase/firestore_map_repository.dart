import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/painting.dart';

import '../../features/map/models.dart';
import '../repositories.dart';
import 'convert.dart';

/// `maps/site`, `mapImages`, `areas`, `layers` ו-`points` ב-Firestore.
class FirestoreMapRepository implements MapRepository {
  FirestoreMapRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// ארבעה מאזינים שמתאחדים. הערך הראשון מגיע כשלכולם יש תשובה, ואחר כך בכל
  /// שינוי. השגיאה הראשונה סוגרת את כולם, כמו מאזין שנדחה.
  @override
  Stream<MapData> watchMap() {
    final subs = <StreamSubscription<void>>[];
    late final StreamController<MapData> out;
    SiteMap? site;
    List<Area>? areas;
    List<Layer>? layers;
    List<MapPoint>? points;

    Future<void> stop() => Future.wait([for (final s in subs) s.cancel()]);

    void emit() {
      if (out.isClosed) return;
      if ((site, areas, layers, points) case (
        final s?,
        final a?,
        final l?,
        final p?,
      )) {
        out.add(MapData(site: s, areas: a, layers: l, points: p));
      }
    }

    void fail(Object e, StackTrace st) {
      if (out.isClosed) return;
      out.addError(failure(e), st);
      unawaited(stop());
      unawaited(out.close());
    }

    void listen<T>(Stream<T> source, void Function(T) set) => subs.add(
      source.listen((v) {
        set(v);
        emit();
      }, onError: fail),
    );

    out = StreamController<MapData>(
      onListen: () {
        listen(_watchSite(), (v) => site = v);
        listen(_list('areas', Area.fromDoc, order: 'order'), (v) => areas = v);
        listen(
          _list('layers', Layer.fromDoc, order: 'order'),
          (v) => layers = v,
        );
        listen(_list('points', MapPoint.fromDoc), (v) => points = v);
      },
      onCancel: stop,
    );
    return out.stream;
  }

  /// מסמך שחסר במטמון אולי קיים בשרת, ולכן מחכים לו. חסר גם בשרת: נתוני
  /// האתר לא נטענו, והמפה מציגה שגיאה.
  Stream<SiteMap> _watchSite() => _db
      .doc('maps/site')
      .snapshots(includeMetadataChanges: true)
      .where((s) => s.exists || !s.metadata.isFromCache)
      .map(
        (s) => s.exists
            ? SiteMap.fromDoc(docFrom(s.data()!))
            : throw const DataFailure('not-found'),
      );

  Stream<List<T>> _list<T>(
    String collection,
    T Function(String, Map<String, Object?>) fromDoc, {
    String? order,
  }) {
    Query<Map<String, dynamic>> q = _db.collection(collection);
    if (order != null) q = q.orderBy(order);
    return q.snapshots().map(
      (s) => [for (final d in s.docs) fromDoc(d.id, docFrom(d.data()))],
    );
  }

  @override
  Future<ImageProvider> loadMapImage(String path) => translated(() async {
    final ref = _db.doc(path);
    DocumentSnapshot<Map<String, dynamic>>? cached;
    try {
      cached = await ref.get(const GetOptions(source: Source.cache));
    } on FirebaseException {
      // אין במטמון: בטלפון הזה עוד לא נטענה מפה.
    }
    final fresh = ref.get(const GetOptions(source: Source.server));
    if (cached?.data()?['data'] case final Blob image) {
      // הרענון נשמר במטמון, ויוצג בפתיחה הבאה.
      unawaited(fresh.then<void>((_) {}, onError: (Object _) {}));
      return MemoryImage(image.bytes);
    }
    if ((await fresh).data()?['data'] case final Blob image) {
      return MemoryImage(image.bytes);
    }
    throw const DataFailure('not-found');
  });

  @override
  String newPointId() => _db.collection('points').doc().id;

  @override
  Future<void> setPoint(String id, PointWrite point) => translated(
    () => _db.doc('points/$id').set({
      ...docTo(point.toDoc()),
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  @override
  Future<void> deletePoint(String id) =>
      translated(() => _db.doc('points/$id').delete());
}
