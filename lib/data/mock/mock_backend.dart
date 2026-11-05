import 'dart:async';

import '../../core/ids.dart';
import '../../features/map/mock_map_data.dart';
import '../../features/map/models.dart';
import '../profile.dart';
import '../repositories.dart';

// שרת מדומה בזיכרון, במקום Firebase. מתנהג כמו Firestore מבחינת המסכים:
// מאזינים מקבלים מיד את המצב הנוכחי, ואחר כך כל שינוי.
// הנתונים מתאפסים בכל הפעלה של האפליקציה.

/// משתמש מדומה. תעודות הזהות מומצאות, עם ספרת ביקורת תקינה.
typedef MockUser = ({
  String uid,
  String idNumber,
  String name,
  Role role,
  bool active,
});

/// משתמשי הבדיקה. `000000018` הוא הקב"ט, כמו בשלב 2 בחלק 10 במפרט.
const mockUsers = <MockUser>[
  (
    uid: 'u-officer',
    idNumber: '000000018',
    name: 'קב"ט לדוגמה',
    role: Role.officer,
    active: true,
  ),
  (
    uid: 'u-guard',
    idNumber: '000000026',
    name: 'שומר לדוגמה',
    role: Role.guard,
    active: true,
  ),
  (
    uid: 'u-inactive',
    idNumber: '000000034',
    name: 'שומר לא פעיל',
    role: Role.guard,
    active: false,
  ),
];

/// ערך שמאזינים לו: משדר את הערך הנוכחי לכל מאזין חדש, ואחר כך כל שינוי.
class _Live<T> {
  _Live(this._value);

  T _value;
  final _changes = StreamController<T>.broadcast(sync: true);

  T get value => _value;

  set value(T v) {
    _value = v;
    _changes.add(v);
  }

  Stream<T> watch() async* {
    yield _value;
    yield* _changes.stream;
  }
}

class MockBackend implements AuthRepository, UsersRepository, MapRepository {
  MockBackend({
    List<MockUser> users = mockUsers,
    this.latency = const Duration(milliseconds: 400),
  }) {
    for (final u in users) {
      _accounts[idToEmail(u.idNumber)] = (
        password: idToPassword(u.idNumber),
        uid: u.uid,
      );
      _profiles[u.uid] = _Live(
        Profile(uid: u.uid, name: u.name, role: u.role, active: u.active),
      );
    }
  }

  /// השהיה של פעולות "רשת", כדי לראות מצבי טעינה.
  final Duration latency;

  final _uid = _Live<String?>(null);
  final _accounts = <String, ({String password, String uid})>{};
  final _profiles = <String, _Live<Profile?>>{};

  // ---- Auth ----

  @override
  Stream<String?> uidChanges() => _uid.watch();

  @override
  Future<void> signIn(String email, String password) async {
    await Future<void>.delayed(latency);
    final account = _accounts[email];
    if (account == null || account.password != password) {
      throw const AuthFailure('auth/invalid-credential');
    }
    _uid.value = account.uid;
  }

  @override
  Future<void> signOut() async {
    _uid.value = null;
  }

  // ---- users ----

  @override
  Stream<Profile?> watchProfile(String uid) =>
      (_profiles[uid] ??= _Live(null)).watch();

  /// כמו קב"ט שמשבית או מפעיל משתמש. לבדיקות, עד שיהיה מסך השומרים.
  void setActive(String uid, bool active) {
    final live = _profiles[uid];
    final p = live?.value;
    if (live != null && p != null) live.value = p.copyWith(active: active);
  }

  // ---- map ----

  @override
  Stream<MapData> watchMap() => Stream.value(mockMapData);
}
