import 'dart:async';

import '../repositories.dart';

/// רשת שנקבעת ביד: בבדיקות, וכברירת מחדל של השרת המדומה (תמיד יש רשת).
class MockNetwork implements NetworkStatus {
  MockNetwork();

  bool _online = true;
  final _changes = StreamController<bool>.broadcast(sync: true);

  @override
  bool get online => _online;

  set online(bool v) {
    if (v == _online) return;
    _online = v;
    _changes.add(v);
  }

  @override
  Stream<bool> onlineChanges() => Stream.multi((c) {
    c.add(_online);
    final sub = _changes.stream.listen(c.add);
    // בלי להחזיר את ה-Future של cancel: firstWhere מחכה לו, והוא מגיע מה-root zone.
    c.onCancel = () {
      sub.cancel();
    };
  });
}
