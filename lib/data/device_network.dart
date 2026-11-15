import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'repositories.dart';

/// הרשת של הטלפון, כמו `navigator.onLine`: יש רשת אם יש חיבור כלשהו (Wi-Fi,
/// סלולרי וכו'). זה לא מבטיח שהשרת זמין, בדיוק כמו בדפדפן.
class DeviceNetwork implements NetworkStatus {
  /// [changes] ו-[check] הם של `connectivity_plus`; בבדיקות מחליפים אותם.
  DeviceNetwork({
    Stream<List<ConnectivityResult>>? changes,
    Future<List<ConnectivityResult>> Function()? check,
  }) {
    // שגיאה של התוסף לא מפילה את האפליקציה: נשארים עם המצב האחרון.
    _sub = (changes ?? Connectivity().onConnectivityChanged).listen(
      _set,
      onError: (Object _) {},
    );
    (check ?? Connectivity().checkConnectivity)().then(
      _set,
      onError: (Object _) {},
    );
  }

  late final StreamSubscription<List<ConnectivityResult>> _sub;
  final _changes = StreamController<bool>.broadcast();

  // עד שהבדיקה הראשונה חוזרת מניחים שיש רשת, כמו הדפדפן.
  bool _online = true;

  void _set(List<ConnectivityResult> results) {
    // הבדיקה הראשונה יכולה לחזור אחרי dispose.
    if (_changes.isClosed) return;
    final next = results.any((r) => r != ConnectivityResult.none);
    if (next == _online) return;
    _online = next;
    _changes.add(next);
  }

  @override
  bool get online => _online;

  @override
  /// נרשם לשינויים מיד ב-listen, כדי ששינוי בין הערך הנוכחי להרשמה לא יאבד.
  Stream<bool> onlineChanges() => Stream.multi((c) {
    c.add(_online);
    final sub = _changes.stream.listen(c.add);
    // בלי להחזיר את ה-Future של cancel: firstWhere מחכה לו, והוא מגיע מה-root zone.
    c.onCancel = () {
      sub.cancel();
    };
  });

  void dispose() {
    _sub.cancel();
    _changes.close();
  }
}
