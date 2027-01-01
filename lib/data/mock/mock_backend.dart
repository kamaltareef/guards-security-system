import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../../core/ids.dart';
import '../../features/checklist/models.dart';
import '../../features/map/mock_map_data.dart';
import '../../features/map/models.dart';
import '../../features/patrol/mock_checkpoints.dart';
import '../../features/patrol/models.dart';
import '../../features/reports/correction_data.dart';
import '../../features/reports/models.dart';
import '../profile.dart';
import '../repositories.dart';
import 'mock_network.dart';

// שרת מדומה בזיכרון, במקום Firebase. מתנהג כמו Firestore מבחינת המסכים:
// מאזינים מקבלים מיד את המצב הנוכחי, ואחר כך כל שינוי.
// הנתונים מתאפסים בכל הפעלה של האפליקציה.
//
// הדיווחים מחקים גם את המטמון של Firestore בטלפון: כתיבה נראית מיד כ-pending,
// ומגיעה ל"שרת" רק כשיש רשת ([network]). שם נבדקים הכללים של `firestore.rules`
// (`validReport`, `validCheck`, `validPhoto`), ודחייה מבטלת את הכתיבה המקומית.

/// משתמש מדומה. תעודות הזהות והטלפונים מומצאים (ת.ז עם ספרת ביקורת תקינה).
typedef MockUser = ({
  String uid,
  String idNumber,
  String? phone,
  String name,
  Role role,
  bool active,
});

/// משתמשי הבדיקה. `000000018` הוא הקב"ט, כמו בשלב 2 בחלק 10 במפרט.
const mockUsers = <MockUser>[
  (
    uid: 'u-officer',
    idNumber: '000000018',
    phone: '0500000001',
    name: 'קב"ט לדוגמה',
    role: Role.officer,
    active: true,
  ),
  (
    uid: 'u-guard',
    idNumber: '000000026',
    phone: '0500000002',
    name: 'שומר לדוגמה',
    role: Role.guard,
    active: true,
  ),
  (
    uid: 'u-guard2',
    idNumber: '000000067',
    phone: '0500000003',
    name: 'שומר שני',
    role: Role.guard,
    active: true,
  ),
  (
    uid: 'u-inactive',
    idNumber: '000000034',
    phone: null,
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

  /// נרשם לשינויים מיד ב-listen, כדי ששינוי בין הערך הנוכחי להרשמה לא יאבד.
  Stream<T> watch() => Stream.multi((c) {
    c.add(_value);
    final sub = _changes.stream.listen(c.add);
    // בלי להחזיר את ה-Future של cancel: firstWhere מחכה לו, והוא מגיע מה-root zone.
    c.onCancel = () {
      sub.cancel();
    };
  });
}

/// קוד ההקמה של השרת המדומה ושל האמולטור המקומי (`seed.mjs`). בפרויקט האמיתי
/// הקוד אקראי, ולא נשמר במאגר.
const mockSetupCode = 'TEST-TEST-TEST-TEST';

class MockBackend
    implements
        AuthRepository,
        SetupRepository,
        UsersRepository,
        MapRepository,
        ReportsRepository,
        ChecklistRepository,
        CheckpointRepository,
        PatrolRepository,
        LocalCache {
  MockBackend({
    List<MockUser> users = mockUsers,
    this.latency = const Duration(milliseconds: 400),
    NetworkStatus? network,
    DateTime Function()? clock,
    this.registeredMarkers = const {MarkerKind.start, MarkerKind.end},
  }) : network = network ?? MockNetwork(),
       _now = clock ?? DateTime.now {
    for (final u in users) {
      _accounts[idToEmail(u.idNumber)] = (
        password: idToPassword(u.idNumber),
        uid: u.uid,
      );
      _profiles[u.uid] = _Live(
        Profile(uid: u.uid, name: u.name, role: u.role, active: u.active),
      );
      _private[u.uid] = {'idNumber': u.idNumber, 'phone': ?u.phone};
    }
  }

  /// השהיה של פעולות "רשת", כדי לראות מצבי טעינה.
  final Duration latency;

  /// אילו ברקודים (התחלה, סיום) רשומים בהפעלה. בלי אחד מהם הקב"ט צריך
  /// לרשום אותו (FR-44.15).
  final Set<MarkerKind> registeredMarkers;

  /// בלי רשת השרת לא זמין: כתיבות ממתינות, וקריאה מהשרת נכשלת.
  final NetworkStatus network;

  /// שעת השרת, לכלל של `clientTime` (עד 5 דקות קדימה).
  final DateTime Function() _now;

  final _reachable = _Live<bool>(true);

  /// כמו Wi-Fi בלי אינטרנט: לטלפון יש רשת, אבל השרת לא עונה, והכתיבות ממתינות
  /// בלי סוף. לבדיקות של המגבלה של דקה ושל הניסיון החוזר.
  bool get serverReachable => _reachable.value;
  set serverReachable(bool v) {
    if (v != _reachable.value) _reachable.value = v;
  }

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

  var _nextUid = 0;

  @override
  Future<String> createAccount(String email, String password) async {
    await _authNetwork();
    if (_accounts.containsKey(email)) {
      throw const AuthFailure('auth/email-already-in-use');
    }
    final uid = 'u-new-${_nextUid++}';
    _accounts[email] = (password: password, uid: uid);
    return uid;
  }

  @override
  Future<String> accountUid(String email, String password) async {
    await _authNetwork();
    final account = _accounts[email];
    if (account == null || account.password != password) {
      throw const AuthFailure('auth/invalid-credential');
    }
    return account.uid;
  }

  /// חשבון כניסה שכבר קיים, בלי `users` (למשל רישום שנקטע). לבדיקות.
  void seedAccount(String idNumber, {String? password}) =>
      _accounts[idToEmail(idNumber)] = (
        password: password ?? idToPassword(idNumber),
        uid: 'u-new-${_nextUid++}',
      );

  /// `setup/officer`: הקוד שעוד לא נוצל, או `null`.
  String? setupCode = mockSetupCode;

  @override
  Future<void> setUpOfficer({
    required String email,
    required String password,
    required String name,
    required String idNumber,
    required String phone,
    required String code,
  }) async {
    await _authNetwork();
    final account = _accounts[email] ??= (
      password: password,
      uid: 'u-new-${_nextUid++}',
    );
    if (account.password != password) {
      throw const AuthFailure('auth/invalid-credential');
    }
    final uid = account.uid;
    await _readServer();
    final live = _profiles[uid] ??= _Live(null);
    final before = live.value;
    if (before != null && before.active && before.role == Role.officer) {
      throw const DataFailure('already-exists');
    }
    final now = _now();
    final user = {
      'name': before?.name ?? name,
      'role': Role.officer.value,
      'active': true,
      'createdAt': now,
      'createdBy': uid,
    };
    final private = {'idNumber': idNumber, 'phone': phone};
    final ok =
        setupCode != null &&
        code == setupCode &&
        _validProfile(user) &&
        RegExp(r'^[0-9]{9}$').hasMatch(idNumber) &&
        _validPhone(private);
    if (!ok) throw const DataFailure('permission-denied');
    setupCode = null;
    live.value = Profile.fromDoc(uid, user);
    if (before == null) {
      _private[uid] = private;
      createdStamps[uid] = (by: uid, at: now);
    }
    final actor = live.value!.name;
    _addAudit(
      AuditWrite(
        action: before == null ? AuditAction.create : AuditAction.update,
        actorUid: uid,
        actorName: actor,
        targetUid: uid,
        targetName: actor,
      ),
      now,
    );
  }

  Future<void> _authNetwork() async {
    if (!_up) throw const AuthFailure('auth/network-request-failed');
    await Future<void>.delayed(latency);
    if (!_up) throw const AuthFailure('auth/network-request-failed');
  }

  // ---- users ----

  @override
  Stream<Profile?> watchProfile(String uid) =>
      (_profiles[uid] ??= _Live(null)).watch();

  /// כמו קב"ט אחר שמשבית או מפעיל משתמש, בלי הכללים. לבדיקות.
  void setActive(String uid, bool active) {
    final live = _profiles[uid];
    final p = live?.value;
    if (live != null && p != null) live.value = p.copyWith(active: active);
    _usersRev.value++;
  }

  // `userPrivate`, `audit`, ומונה שמתקדם בכל שינוי ב-`users` או ב-`audit`.
  final _private = <String, Map<String, Object?>>{};
  final _audit = <({String id, Map<String, Object?> doc})>[];
  final _usersRev = _Live<int>(0);

  /// `userPrivate` שבשרת, לבדיקות.
  Map<String, Map<String, Object?>> get privateOnServer =>
      Map.unmodifiable(_private);

  /// `audit` שבשרת, מהישן לחדש. לבדיקות.
  List<Map<String, Object?>> get auditOnServer => [
    for (final a in _audit) a.doc,
  ];

  /// `createdAt` ו-`createdBy` של משתמשים שנרשמו, לבדיקות.
  final createdStamps = <String, ({String by, DateTime at})>{};

  @override
  Stream<List<Profile>> watchUsers() => _usersRev.watch().map((_) {
    if (!_isOfficer) throw const DataFailure('permission-denied');
    final list = [for (final live in _profiles.values) ?live.value];
    // `orderBy('name')`: לפי קוד התווים, כמו Firestore.
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  });

  @override
  Future<bool> userExists(String uid) async {
    await _readServer();
    if (uid != _uid.value && !_isOfficer) {
      throw const DataFailure('permission-denied');
    }
    return _profiles[uid]?.value != null;
  }

  @override
  Future<UserPrivate?> loadPrivate(String uid) async {
    await _readServer();
    if (!_isOfficer) throw const DataFailure('permission-denied');
    final d = _private[uid];
    if (d == null) return null;
    return UserPrivate(
      idNumber: d['idNumber']! as String,
      phone: d['phone'] as String?,
    );
  }

  @override
  Stream<List<AuditEntry>> watchAudit({int max = 20}) =>
      _usersRev.watch().map((_) {
        if (!_isOfficer) throw const DataFailure('permission-denied');
        return [
          for (final a in _audit.reversed.take(max))
            AuditEntry(
              id: a.id,
              action: a.doc['action']! as String,
              actorName: a.doc['actorName']! as String,
              targetName: a.doc['targetName']! as String,
              at: a.doc['at'] as DateTime?,
            ),
        ];
      });

  /// רשומה ב-`audit` שכבר בשרת, בלי הכללים (למשל פעולה לא מוכרת). לבדיקות.
  void seedAudit(Map<String, Object?> doc) {
    _audit.add((id: _autoId(), doc: doc));
    _usersRev.value++;
  }

  /// `getDoc` מהשרת: בלי קליטה נכשל (`unavailable`).
  Future<void> _readServer() async {
    if (!_up) throw const DataFailure('unavailable');
    await Future<void>.delayed(latency);
    if (!_up) throw const DataFailure('unavailable');
  }

  @override
  Future<void> createUser({
    required String uid,
    required String name,
    required Role role,
    required String createdBy,
    required String idNumber,
    required String phone,
    required AuditWrite audit,
  }) => _enqueue((now) {
    final user = {
      'name': name,
      'role': role.value,
      'active': true,
      'createdAt': now,
      'createdBy': createdBy,
    };
    final private = {'idNumber': idNumber, 'phone': phone};
    // `allow create` בלבד: משתמש שכבר קיים הוא עדכון, והוא נדחה.
    final ok =
        _isOfficer &&
        _profiles[uid]?.value == null &&
        !_private.containsKey(uid) &&
        _validProfile(user) &&
        createdBy == _uid.value &&
        RegExp(r'^[0-9]{9}$').hasMatch(idNumber) &&
        _validPhone(private) &&
        _validAudit(audit);
    if (!ok) return false;
    (_profiles[uid] ??= _Live(null)).value = Profile.fromDoc(uid, user);
    _private[uid] = private;
    createdStamps[uid] = (by: createdBy, at: now);
    _addAudit(audit, now);
    return true;
  });

  @override
  Future<void> updateUser({
    required String uid,
    required String name,
    required Role role,
    String? phone,
    required AuditWrite audit,
  }) => _enqueue((now) {
    final live = _profiles[uid];
    final before = live?.value;
    if (before == null || !_isOfficer) return false;
    final after = before.copyWith(name: name, role: role);
    final private = {...?_private[uid]};
    if (phone != null) {
      if (phone.isEmpty) {
        private.remove('phone');
      } else {
        private['phone'] = phone;
      }
    }
    final ok =
        _validUserUpdate(before, after) &&
        (phone == null ||
            (_private.containsKey(uid) && _validPhone(private))) &&
        _validAudit(audit);
    if (!ok) return false;
    live!.value = after;
    if (phone != null) _private[uid] = private;
    _addAudit(audit, now);
    return true;
  });

  @override
  Future<void> setUserActive({
    required String uid,
    required bool active,
    required AuditWrite audit,
  }) => _enqueue((now) {
    final live = _profiles[uid];
    final before = live?.value;
    if (before == null || !_isOfficer) return false;
    final after = before.copyWith(active: active);
    if (!_validUserUpdate(before, after) || !_validAudit(audit)) return false;
    live!.value = after;
    _addAudit(audit, now);
    return true;
  });

  void _addAudit(AuditWrite a, DateTime now) {
    _audit.add((id: _autoId(), doc: {...a.toDoc(), 'at': now}));
    _usersRev.value++;
  }

  /// `validProfile`.
  static bool _validProfile(Map<String, Object?> u) {
    final name = u['name'];
    return name is String &&
        name.length >= 2 &&
        name.length <= 60 &&
        (u['role'] == 'guard' || u['role'] == 'officer');
  }

  /// `allow update` של `users`: את התפקיד וההשבתה של עצמו הקב"ט לא משנה.
  bool _validUserUpdate(Profile before, Profile after) =>
      _validProfile({'name': after.name, 'role': after.role.value}) &&
      (before.uid != _uid.value ||
          (after.role == before.role && after.active == before.active));

  /// `validPhone`.
  static bool _validPhone(Map<String, Object?> p) {
    if (!p.containsKey('phone')) return true;
    final phone = p['phone'];
    return phone is String && RegExp(r'^05[0-9]{8}$').hasMatch(phone);
  }

  /// `allow create` של `audit`.
  bool _validAudit(AuditWrite a) =>
      a.actorUid == _uid.value && a.actorName == _me?.name;

  // ---- map ----

  // הנקודות שבשרת, ומה שנכתב בטלפון ועוד לא הגיע (`null` = מחיקה).
  late final _points = {for (final p in mockMapData.points) p.id: p};
  final _pendingPoints = <String, MapPoint?>{};
  // הכתיבה האחרונה לכל נקודה. רק היא מורידה את העותק המקומי כשהיא מגיעה.
  final _pointWrites = <String, int>{};
  var _writeSeq = 0;
  final _mapRev = _Live<int>(0);

  /// שומר את הכתיבה המקומית, ומחזיר פונקציה שמורידה אותה כשהכתיבה מגיעה לשרת.
  void Function() _localPoint(String id, MapPoint? p) {
    final seq = ++_writeSeq;
    _pointWrites[id] = seq;
    _pendingPoints[id] = p;
    _mapRev.value++;
    return () {
      if (_pointWrites[id] != seq) return;
      _pointWrites.remove(id);
      _pendingPoints.remove(id);
    };
  }

  /// הנקודות שבשרת, לבדיקות.
  Map<String, MapPoint> get pointsOnServer => Map.unmodifiable(_points);

  /// `updatedBy` ו-`updatedAt` של מה שקב"ט שמר, לבדיקות.
  final pointStamps = <String, ({String by, DateTime at})>{};

  @override
  Stream<MapData> watchMap() => _mapRev.watch().map((_) {
    final merged = {..._points};
    _pendingPoints.forEach((id, p) {
      if (p == null) {
        merged.remove(id);
      } else {
        merged[id] = p;
      }
    });
    return MapData(
      site: mockMapData.site,
      areas: mockMapData.areas,
      layers: mockMapData.layers,
      points: List.unmodifiable(merged.values),
    );
  });

  @override
  String newPointId() => _autoId();

  /// התמונה המדומה היא קובץ בתוך האפליקציה.
  @override
  Future<ImageProvider> loadMapImage(String path) async => AssetImage(path);

  @override
  Future<void> setPoint(String id, PointWrite point) {
    final doc = point.toDoc();
    // כמו Firestore: הכתיבה המקומית נראית מיד, גם לפני הבדיקה של השרת.
    final arrived = _localPoint(id, MapPoint.fromDoc(id, doc));
    return _enqueue((now) {
      arrived();
      final ok =
          _isOfficer && _validPoint({...doc, 'updatedAt': now}, now: now);
      if (ok) {
        _points[id] = MapPoint.fromDoc(id, doc);
        pointStamps[id] = (by: point.updatedBy, at: now);
      }
      _mapRev.value++;
      return ok;
    });
  }

  @override
  Future<void> deletePoint(String id) {
    final arrived = _localPoint(id, null);
    return _enqueue((now) {
      arrived();
      final ok = _isOfficer;
      if (ok) _points.remove(id);
      _mapRev.value++;
      return ok;
    });
  }

  bool get _isOfficer => _canUseApp && _me?.role == Role.officer;

  /// `validPoint` ב-`firestore.rules`. כמו שם, `subId` לא נבדק מול השכבה
  /// (תקלה 8; האפליקציה מציעה רק את תתי-השכבה של השכבה).
  bool _validPoint(Map<String, Object?> p, {required DateTime now}) {
    bool coord(Object? v) => v is num && v >= 0 && v <= 10000;
    final name = p['name'];
    final desc = p['desc'];
    final details = p['details'];
    return _hasOnly(p, const {
          'areaId',
          'layerId',
          'subId',
          'x',
          'y',
          'name',
          'desc',
          'details',
          'updatedBy',
          'updatedAt',
        }) &&
        mockMapData.area(p['areaId'] as String?) != null &&
        mockMapData.layers.any((l) => l.id == p['layerId']) &&
        (!p.containsKey('subId') || p['subId'] is String) &&
        coord(p['x']) &&
        coord(p['y']) &&
        name is String &&
        RegExp(r'\S').hasMatch(name) &&
        name.length <= 100 &&
        desc is String &&
        desc.length <= 1000 &&
        details is List &&
        details.length <= 30 &&
        p['updatedBy'] == _uid.value &&
        p['updatedAt'] == now;
  }

  // ---- reports, reportPhotos, checks ----

  // מה שבשרת, ומה שנכתב בטלפון ועוד לא הגיע (המטמון של Firestore).
  final _reports = <String, Map<String, Object?>>{};
  final _pendingReports = <String, Map<String, Object?>>{};
  final _checks = <String, Map<String, Object?>>{};
  final _pendingChecks = <String, Map<String, Object?>>{};
  final _photos = <String, ({String guardUid, Uint8List data})>{};

  /// `reports/{id}/versions/{n}`, בשרת ובמטמון.
  final _versions = <String, Map<int, Map<String, Object?>>>{};
  final _pendingVersions = <String, Map<int, Map<String, Object?>>>{};
  final _template = _Live<ChecklistTemplate>(defaultTemplate);

  /// כל שינוי בדיווחים או בסימונים מקדם את המונה, והמאזינים מחשבים מחדש.
  final _rev = _Live<int>(0);
  final _queue = <_Write>[];
  bool _draining = false;
  final _random = Random.secure();

  static const _idChars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

  String _autoId() => String.fromCharCodes(
    List.generate(20, (_) => _idChars.codeUnitAt(_random.nextInt(62))),
  );

  /// הדיווחים שבשרת, לבדיקות.
  Map<String, Map<String, Object?>> get reportsOnServer =>
      Map.unmodifiable(_reports);

  /// הסימונים שבשרת, לבדיקות.
  Map<String, Map<String, Object?>> get checksOnServer =>
      Map.unmodifiable(_checks);

  /// מזהי המסמכים ב-`reportPhotos` שבשרת, לבדיקות.
  Set<String> get photosOnServer => Set.unmodifiable(_photos.keys);

  /// דיווח שכבר בשרת, בלי הכללים (למשל של שומר אחר). לבדיקות.
  void seedReport(ReportWrite r) {
    _reports[r.id] = {...r.toDoc(), 'createdAt': r.clientTime};
    _rev.value++;
  }

  /// תמונה שכבר בשרת. לבדיקות.
  void seedPhoto(String path, String guardUid, Uint8List data) =>
      _photos[path.substring('reportPhotos/'.length)] = (
        guardUid: guardUid,
        data: data,
      );

  /// כמו קב"ט ששומר רשימה. לבדיקות, עד שיהיה העורך.
  void setTemplate(ChecklistTemplate t) => _template.value = t;

  @override
  String newReportId() => _autoId();

  @override
  Stream<List<Report>> watchShiftReports(String from, String to) =>
      _rev.watch().map((_) {
        bool inRange(Map<String, Object?> d) {
          final s = d['shift'] as String;
          return s.compareTo(from) >= 0 && s.compareTo(to) <= 0;
        }

        final list = [
          for (final e in _reports.entries)
            if (!_pendingReports.containsKey(e.key) && inRange(e.value))
              Report.fromDoc(e.key, e.value, pending: false),
          for (final e in _pendingReports.entries)
            if (inRange(e.value)) Report.fromDoc(e.key, e.value, pending: true),
        ];
        // `orderBy('shift')`, ובתוך משמרת לפי מזהה כמו Firestore.
        list.sort((a, b) {
          final s = a.shift.compareTo(b.shift);
          return s != 0 ? s : a.id.compareTo(b.id);
        });
        return list;
      });

  @override
  Future<void> setPhoto(
    String path, {
    required String reportId,
    required String guardUid,
    required Uint8List data,
  }) async {
    await _reachServer();
    final id = path.substring('reportPhotos/'.length);
    final existing = _photos[id];
    final report = _reports[reportId];
    final ok =
        path.startsWith('reportPhotos/') &&
        _canUseApp &&
        guardUid == _uid.value &&
        RegExp(r'^[A-Za-z0-9]{20}$').hasMatch(reportId) &&
        RegExp('^$reportId-[0-9]{1,2}\$').hasMatch(id) &&
        data.length < 1000000 &&
        // תיקון (FR-48): לדיווח קיים רק תמונה חדשה, אחרי התמונות שלו, ורק
        // למי שמותר לתקן אותו.
        (report == null ||
            (int.parse(id.substring(reportId.length + 1)) >
                    (report['photos'] as List).length &&
                _canCorrect(report, _now()))) &&
        (existing == null || existing.guardUid == _uid.value);
    if (!ok) throw const DataFailure('permission-denied');
    _photos[id] = (guardUid: guardUid, data: data);
  }

  @override
  Future<bool> reportExistsOnServer(String id) async {
    if (!_up) throw const DataFailure('unavailable');
    await Future<void>.delayed(latency);
    if (!_up) throw const DataFailure('unavailable');
    if (!_canUseApp) throw const DataFailure('permission-denied');
    return _reports.containsKey(id);
  }

  @override
  Future<Report?> fetchReport(String id) async {
    if (!_up) throw const DataFailure('unavailable');
    await Future<void>.delayed(latency);
    if (!_up) throw const DataFailure('unavailable');
    if (!_canUseApp) throw const DataFailure('permission-denied');
    final d = _reports[id];
    return d == null ? null : Report.fromDoc(id, d, pending: false);
  }

  /// הגרסאות שבשרת, לבדיקות.
  Map<int, Map<String, Object?>> versionsOnServer(String reportId) =>
      Map.unmodifiable(_versions[reportId] ?? const {});

  @override
  Stream<List<ReportVersion>> watchVersions(String reportId) =>
      _rev.watch().map((_) {
        final all = {...?_versions[reportId], ...?_pendingVersions[reportId]};
        return [
          for (final e in all.entries) ReportVersion.fromDoc(e.key, e.value),
        ];
      });

  @override
  Future<void> correctReport(CorrectionWrite c) {
    final id = c.reportId;
    final base = _pendingReports[id] ?? _reports[id];
    // במטמון: הדיווח מתעדכן מיד, עם שעת הטלפון במקום שעת השרת.
    if (base != null) {
      _pendingReports[id] = {...base, ...c.toUpdate(), 'editedAt': _now()};
    }
    (_pendingVersions[id] ??= {})[c.previous.n] = c.previous.toDoc();
    _rev.value++;
    return _enqueue((now) => _applyCorrection(c, now));
  }

  bool _applyCorrection(CorrectionWrite c, DateTime now) {
    final id = c.reportId;
    _pendingReports.remove(id);
    _pendingVersions[id]?.remove(c.previous.n);
    final ok = _validCorrection(id, c.toUpdate(), c.previous.toDoc(), now);
    if (ok) {
      final server = _reports[id]!;
      (_versions[id] ??= {})[c.previous.n] = c.previous.toDoc();
      _reports[id] = {...server, ...c.toUpdate(), 'editedAt': now};
    }
    _rev.value++;
    return ok;
  }

  /// `canCorrect` ב-`firestore.rules`: קב"ט, או השומר עד 16 שעות מהדיווח.
  /// הגבול המדויק (סוף הלילה) הוא באפליקציה.
  bool _canCorrect(Map<String, Object?> r, DateTime now) {
    if (_me?.role == Role.officer) return true;
    final created = r['createdAt'];
    return r['guardUid'] == _uid.value &&
        created is DateTime &&
        now.isBefore(created.add(const Duration(hours: 16)));
  }

  /// `allow update` של `reports` ו-`allow create` של `versions` באותו batch.
  /// [update]: השדות שמשתנים, [version]: המסמך של `versions/{n}`.
  bool _validCorrection(
    String id,
    Map<String, Object?> update,
    Map<String, Object?> version,
    DateTime now,
  ) {
    final server = _reports[id];
    if (server == null || !_canUseApp || !_canCorrect(server, now)) {
      return false;
    }
    final after = {...server, ...update, 'editedAt': now};
    const allowed = {
      'note',
      'alarm',
      'alarmMode',
      'photos',
      'version',
      'editedBy',
      'editedByName',
      'editedAt',
      'editReason',
    };
    final changed = {
      for (final k in {...server.keys, ...after.keys})
        if (!_deepEq(server[k], after[k])) k,
    };
    final n = (server['version'] as int?) ?? 1;
    final before = server['photos'] as List;
    final photos = after['photos'];
    final reason = after['editReason'];
    if (!allowed.containsAll(changed) ||
        !_validContent(after) ||
        after['version'] != n + 1 ||
        n + 1 > maxVersion ||
        photos is! List ||
        photos.length < before.length ||
        !_deepEq(photos.sublist(0, before.length), before) ||
        after['editedBy'] != _uid.value ||
        after['editedByName'] != _me?.name ||
        reason is! String ||
        reason.isEmpty ||
        reason.length > maxReasonLength) {
      return false;
    }
    return _validVersion(id, n, server, version);
  }

  /// `validVersion`: הגרסה הקודמת כמו שהייתה בשרת, ומי יצר אותה. נכתבת פעם
  /// אחת (אין `update` ו-`delete` על `versions`).
  bool _validVersion(
    String id,
    int n,
    Map<String, Object?> server,
    Map<String, Object?> v,
  ) {
    final edited = n > 1;
    final expected = <String, Object?>{
      'note': server['note'],
      'alarm': server['alarm'],
      'alarmMode': server['alarmMode'],
      'photos': server['photos'],
      'by': edited ? server['editedBy'] : server['guardUid'],
      'byName': edited ? server['editedByName'] : server['guardName'],
      'at': edited ? server['editedAt'] : server['createdAt'],
      if (edited) 'reason': server['editReason'],
    };
    return !(_versions[id]?.containsKey(n) ?? false) &&
        v.length == expected.length &&
        expected.entries.every((e) => _deepEq(v[e.key], e.value));
  }

  static bool _deepEq(Object? a, Object? b) {
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEq(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      return a.keys.every((k) => b.containsKey(k) && _deepEq(a[k], b[k]));
    }
    return a == b;
  }

  @override
  Future<Uint8List> loadPhoto(String path) async {
    await Future<void>.delayed(latency);
    final photo = _photos[path.substring('reportPhotos/'.length)];
    if (photo == null) throw const DataFailure('not-found');
    return photo.data;
  }

  @override
  Future<void> commitReport(ReportWrite report, {CheckWrite? check}) {
    final batch = _Batch(
      reportId: report.id,
      report: report.toDoc(),
      checkId: check == null ? null : _autoId(),
      check: check?.toDoc(),
    );
    _pendingReports[batch.reportId!] = batch.report!;
    if (batch.checkId != null) _pendingChecks[batch.checkId!] = batch.check!;
    _rev.value++;
    return _enqueue((now) => _apply(batch, now));
  }

  /// כתיבה שממתינה לשרת. [commit] מחיל אותה בשעת השרת, ומחזיר אם הכללים
  /// אישרו.
  Future<void> _enqueue(bool Function(DateTime now) commit) {
    final write = _Write(commit);
    _queue.add(write);
    _drain();
    return write.done.future;
  }

  @override
  Future<bool> settle(Duration wait) async {
    if (_queue.isEmpty) return true;
    try {
      await _queue.last.done.future.timeout(wait);
      return true;
    } on TimeoutException {
      return false;
    } on DataFailure {
      return true; // נדחתה, אבל כבר לא ממתינה.
    }
  }

  /// כתיבות שלא נשלחו נמחקות, ומי שחיכה להן לא מקבל תשובה, כמו ב-Firestore.
  @override
  Future<void> clear() async {
    _queue.clear();
    _pendingPoints.clear();
    _pendingReports.clear();
    _pendingChecks.clear();
    _pendingVersions.clear();
    _pendingCheckpoints.clear();
    _pendingMarkers.clear();
    _pendingPatrols.clear();
  }

  /// השרת זמין: יש רשת, ו-[serverReachable].
  bool get _up => network.online && _reachable.value;

  /// מחכה שהשרת יהיה זמין, ואז עוד [latency]. אם נפל בינתיים, מחכה שוב.
  Future<void> _reachServer() async {
    while (true) {
      if (!_up) {
        await Future.any([
          network.onlineChanges().firstWhere((_) => _up),
          _reachable.watch().firstWhere((_) => _up),
        ]);
      }
      await Future<void>.delayed(latency);
      if (_up) return;
    }
  }

  /// שולח את הכתיבות שממתינות, לפי הסדר.
  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    try {
      while (_queue.isNotEmpty) {
        await _reachServer();
        if (_queue.isEmpty) break; // המטמון נמחק בזמן ההמתנה.
        final write = _queue.removeAt(0);
        if (write.commit(_now())) {
          write.done.complete();
        } else {
          write.done.completeError(const DataFailure('permission-denied'));
        }
      }
    } finally {
      _draining = false;
    }
  }

  bool _apply(_Batch b, DateTime now) {
    final report = b.report == null ? null : {...b.report!, 'createdAt': now};
    final check = b.check == null ? null : {...b.check!, 'at': now};
    if (b.reportId != null) _pendingReports.remove(b.reportId);
    if (b.checkId != null) _pendingChecks.remove(b.checkId);
    // `allow create` בלבד: דיווח שכבר קיים הוא עדכון, והוא נדחה.
    final ok =
        _canUseApp &&
        (report == null ||
            (!_reports.containsKey(b.reportId) &&
                _validReport(report, now) &&
                _validReportPatrol(b.reportId!, report, _patrols))) &&
        (check == null || _validCheck(check, now, reportAfter: report));
    if (ok) {
      if (report != null) _reports[b.reportId!] = report;
      if (check != null) _checks[b.checkId!] = check;
    }
    _rev.value++;
    return ok;
  }

  Profile? get _me {
    final uid = _uid.value;
    return uid == null ? null : _profiles[uid]?.value;
  }

  bool get _canUseApp => _me?.active == true;

  static bool _hasOnly(Map<String, Object?> d, Set<String> keys) =>
      keys.containsAll(d.keys);

  static bool _validShift(Object? s) =>
      s is String && RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(s);

  static bool _fresh(Object? t, DateTime now) =>
      t is DateTime && t.isBefore(now.add(const Duration(minutes: 5)));

  /// `validReport` ב-`firestore.rules`.
  /// מי ומתי, ואז התוכן (`validContent`, משותף ליצירה ולתיקון).
  bool _validReport(Map<String, Object?> r, DateTime now) =>
      _hasOnly(r, const {
        'type',
        'guardUid',
        'guardName',
        'note',
        'alarm',
        'alarmMode',
        'photos',
        'shift',
        'clientTime',
        'createdAt',
        'patrolId',
      }) &&
      _validShift(r['shift']) &&
      r['guardUid'] == _uid.value &&
      r['guardName'] == _me?.name &&
      _fresh(r['clientTime'], now) &&
      _validContent(r);

  /// `validContent` ב-`firestore.rules`: הכללים של הטופס (כמו `validateDraft`).
  static bool _validContent(Map<String, Object?> r) {
    final note = r['note'];
    final photos = r['photos'];
    final alarm = r['alarm'];
    final mode = r['alarmMode'];
    if (note is! String ||
        note.length > 2000 ||
        photos is! List ||
        photos.length > 20) {
      return false;
    }
    return switch (r['type']) {
      'close' =>
        photos.isNotEmpty &&
            alarm is bool &&
            (alarm
                ? const ['full', 'house2', 'house1'].contains(mode)
                : mode == null),
      'open' => photos.isNotEmpty && alarm is bool && mode == null,
      'patrol' => photos.isEmpty && alarm == null && mode == null,
      'incident' || 'problem' =>
        RegExp(r'\S').hasMatch(note) && alarm == null && mode == null,
      _ => false,
    };
  }

  /// `validCheck` ב-`firestore.rules`. [reportAfter] הוא הדיווח מאותו batch.
  bool _validCheck(
    Map<String, Object?> c,
    DateTime now, {
    Map<String, Object?>? reportAfter,
  }) {
    final itemId = c['itemId'];
    final title = c['title'];
    final reportId = c['reportId'];
    return _hasOnly(c, const {
          'shift',
          'itemId',
          'title',
          'guardUid',
          'guardName',
          'clientTime',
          'at',
          'reportId',
        }) &&
        _validShift(c['shift']) &&
        itemId is String &&
        itemId.length <= 60 &&
        title is String &&
        title.length <= 200 &&
        c['guardUid'] == _uid.value &&
        c['guardName'] == _me?.name &&
        _fresh(c['clientTime'], now) &&
        (reportId == null ||
            (reportAfter ?? _reports[reportId])?['guardUid'] == _uid.value);
  }

  @override
  Stream<ChecklistTemplate> watchTemplate() => _template.watch();

  /// הרשימה שבשרת, לבדיקות (`null` עד שקב"ט שומר).
  Map<String, Object?>? templateOnServer;

  @override
  Future<void> saveTemplate(
    List<ChecklistItem> items, {
    required String by,
  }) async {
    await _reachServer();
    // הכלל של `checklist/{id}` ב-`firestore.rules`.
    final ok =
        _canUseApp &&
        _me?.role == Role.officer &&
        by == _uid.value &&
        items.length <= 50;
    if (!ok) throw const DataFailure('permission-denied');
    templateOnServer = {
      'items': [for (final i in items) i.toDoc()],
      'updatedBy': by,
      'updatedAt': _now(),
    };
    _template.value = ChecklistTemplate(List.unmodifiable(items));
  }

  @override
  Stream<List<Check>> watchChecks(String shift) => _rev.watch().map((_) {
    final list = [
      for (final e in _checks.entries)
        if (!_pendingChecks.containsKey(e.key) && e.value['shift'] == shift)
          Check.fromDoc(e.key, e.value),
      for (final e in _pendingChecks.entries)
        if (e.value['shift'] == shift)
          Check.fromDoc(e.key, e.value, pending: true),
    ];
    list.sort((a, b) => a.time.compareTo(b.time));
    return list;
  });

  @override
  Future<void> commitCheck(CheckWrite check) {
    final batch = _Batch(
      reportId: null,
      report: null,
      checkId: _autoId(),
      check: check.toDoc(),
    );
    _pendingChecks[batch.checkId!] = batch.check!;
    _rev.value++;
    return _enqueue((now) => _apply(batch, now));
  }

  // ---- checkpoints, checkpointCodes (FR-44) ----

  // מה שבשרת, ומה שנכתב בטלפון ועוד לא הגיע.
  late final _checkpoints = <String, Map<String, Object?>>{
    for (final c in mockCheckpoints)
      c.id: {
        'pointId': c.id,
        'name': c.name,
        'codeHash': checkpointCodeHash(c.code),
        'active': true,
        'updatedBy': 'u-officer',
        'updatedAt': DateTime(2026, 12),
      },
  };
  late final _codes = <String, String>{
    for (final c in mockCheckpoints) c.id: c.code,
  };
  final _pendingCheckpoints = <String, Map<String, Object?>>{};
  final _cpRev = _Live<int>(0);

  // הכתיבה האחרונה לכל מסמך (`patrols/{id}`, `checkpoints/{id}`). רק היא
  // מורידה את העותק המקומי כשהיא מגיעה.
  final _lastWrite = <String, int>{};

  /// מחזיר פונקציה שאומרת, כשהכתיבה מגיעה, אם היא האחרונה למסמך [key].
  bool Function() _track(String key) {
    final seq = ++_writeSeq;
    _lastWrite[key] = seq;
    return () {
      if (_lastWrite[key] != seq) return false;
      _lastWrite.remove(key);
      return true;
    };
  }

  /// `checkpoints` שבשרת, לבדיקות.
  Map<String, Map<String, Object?>> get checkpointsOnServer =>
      Map.unmodifiable(_checkpoints);

  /// `checkpointCodes` שבשרת, לבדיקות.
  Map<String, String> get codesOnServer => Map.unmodifiable(_codes);

  @override
  Stream<List<Checkpoint>> watchCheckpoints() => _cpRev.watch().map((_) {
    if (!_canUseApp) throw const DataFailure('permission-denied');
    return [
      for (final e in _checkpoints.entries)
        if (!_pendingCheckpoints.containsKey(e.key))
          Checkpoint.fromDoc(e.key, e.value),
      for (final e in _pendingCheckpoints.entries)
        Checkpoint.fromDoc(e.key, e.value, pending: true),
    ];
  });

  @override
  Future<void> setCheckpoint(CheckpointWrite w) {
    final id = w.pointId;
    final doc = w.toDoc();
    final last = _track('checkpoints/$id');
    _pendingCheckpoints[id] = doc;
    _cpRev.value++;
    return _enqueue((now) {
      if (last()) _pendingCheckpoints.remove(id);
      final after = {...doc, 'updatedAt': now};
      final ok = _validCheckpoint(id, after, w.code, now);
      if (ok) {
        _checkpoints[id] = after;
        if (w.code != null) _codes[id] = w.code!;
      }
      _cpRev.value++;
      return ok;
    });
  }

  /// `allow write` של `checkpoints` ושל `checkpointCodes` באותו batch: קב"ט,
  /// נקודה קיימת במפה, וה-hash הוא של הקוד שיהיה בשרת אחרי ה-batch.
  bool _validCheckpoint(
    String id,
    Map<String, Object?> c,
    String? newCode,
    DateTime now,
  ) {
    final name = c['name'];
    final hash = c['codeHash'];
    final code = newCode ?? _codes[id];
    return _isOfficer &&
        _hasOnly(c, const {
          'pointId',
          'name',
          'codeHash',
          'active',
          'updatedBy',
          'updatedAt',
        }) &&
        c['pointId'] == id &&
        _points.containsKey(id) &&
        name is String &&
        RegExp(r'\S').hasMatch(name) &&
        name.length <= 100 &&
        hash is String &&
        RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) &&
        c['active'] is bool &&
        c['updatedBy'] == _uid.value &&
        c['updatedAt'] == now &&
        (newCode == null || isStoredCode(newCode)) &&
        code != null &&
        checkpointCodeHash(code) == hash;
  }

  @override
  Future<String?> loadCode(String id) async {
    await _readServer();
    if (!_isOfficer) throw const DataFailure('permission-denied');
    return _codes[id];
  }

  // ---- patrolMarkers, patrolMarkerCodes (FR-43.19, FR-43.20, FR-44.13) ----

  late final _markers = <MarkerKind, Map<String, Object?>>{
    for (final e in mockMarkerCodes.entries)
      if (registeredMarkers.contains(e.key))
        e.key: {
          'kind': e.key.value,
          'codeHash': checkpointCodeHash(e.value),
          'updatedBy': 'u-officer',
          'updatedAt': DateTime(2026, 12),
        },
  };
  late final _markerCodes = <MarkerKind, String>{
    for (final e in mockMarkerCodes.entries)
      if (registeredMarkers.contains(e.key)) e.key: e.value,
  };
  final _pendingMarkers = <MarkerKind, Map<String, Object?>>{};

  /// `patrolMarkers` שבשרת, לבדיקות.
  Map<MarkerKind, Map<String, Object?>> get markersOnServer =>
      Map.unmodifiable(_markers);

  /// `patrolMarkerCodes` שבשרת, לבדיקות.
  Map<MarkerKind, String> get markerCodesOnServer =>
      Map.unmodifiable(_markerCodes);

  @override
  Stream<List<PatrolMarker>> watchMarkers() => _cpRev.watch().map((_) {
    if (!_canUseApp) throw const DataFailure('permission-denied');
    return [
      for (final k in MarkerKind.values)
        if (_pendingMarkers[k] case final d?)
          PatrolMarker.fromDoc(k, d, pending: true)
        else if (_markers[k] case final d?)
          PatrolMarker.fromDoc(k, d),
    ];
  });

  @override
  Future<void> setMarker(MarkerWrite w) {
    final doc = w.toDoc();
    final last = _track('patrolMarkers/${w.kind.value}');
    _pendingMarkers[w.kind] = doc;
    _cpRev.value++;
    return _enqueue((now) {
      if (last()) _pendingMarkers.remove(w.kind);
      final after = {...doc, 'updatedAt': now};
      final ok = _validMarker(w.kind, after, w.code, now);
      if (ok) {
        _markers[w.kind] = after;
        _markerCodes[w.kind] = w.code;
      }
      _cpRev.value++;
      return ok;
    });
  }

  /// `allow write` של `patrolMarkers` ושל `patrolMarkerCodes` באותו batch.
  bool _validMarker(
    MarkerKind kind,
    Map<String, Object?> m,
    String code,
    DateTime now,
  ) =>
      _isOfficer &&
      _hasOnly(m, const {'kind', 'codeHash', 'updatedBy', 'updatedAt'}) &&
      m['kind'] == kind.value &&
      isStoredCode(code) &&
      m['codeHash'] == checkpointCodeHash(code) &&
      m['updatedBy'] == _uid.value &&
      m['updatedAt'] == now;

  @override
  Future<String?> loadMarkerCode(MarkerKind kind) async {
    await _readServer();
    if (!_isOfficer) throw const DataFailure('permission-denied');
    return _markerCodes[kind];
  }

  // ---- patrols (FR-43) ----

  final _patrols = <String, Map<String, Object?>>{};
  final _pendingPatrols = <String, Map<String, Object?>>{};

  /// `patrols` שבשרת, לבדיקות.
  Map<String, Map<String, Object?>> get patrolsOnServer =>
      Map.unmodifiable(_patrols);

  /// סיור שכבר בשרת, בלי הכללים (למשל של שומר אחר). לבדיקות.
  void seedPatrol(String id, Map<String, Object?> doc) {
    _patrols[id] = doc;
    _rev.value++;
  }

  @override
  String newPatrolId() => _autoId();

  @override
  Stream<Patrol?> watchPatrol(String id) => _rev.watch().map((_) {
    if (!_canUseApp) throw const DataFailure('permission-denied');
    final local = _pendingPatrols[id];
    final d = local ?? _patrols[id];
    if (d == null) return null;
    if (!_isOfficer && d['guardUid'] != _uid.value) {
      throw const DataFailure('permission-denied');
    }
    return Patrol.fromDoc(id, d, pending: local != null);
  });

  /// כותב את [update] על העותק המקומי של הסיור, ומחזיר את הפונקציה של
  /// [_track].
  bool Function() _localPatrol(String id, Map<String, Object?> update) {
    final last = _track('patrols/$id');
    final base = _pendingPatrols[id] ?? _patrols[id];
    _pendingPatrols[id] = {...?base, ...update};
    _rev.value++;
    return last;
  }

  @override
  Future<void> startPatrol(PatrolStart p) {
    final doc = p.toDoc();
    final last = _localPatrol(p.id, doc);
    return _enqueue((now) {
      if (last()) _pendingPatrols.remove(p.id);
      final created = {...doc, 'startedAt': now};
      // `allow create` בלבד: סיור שכבר קיים הוא עדכון, והוא נדחה.
      final ok =
          _canUseApp &&
          !_patrols.containsKey(p.id) &&
          _validPatrolStart(created, now);
      if (ok) _patrols[p.id] = created;
      _rev.value++;
      return ok;
    });
  }

  @override
  Future<void> recordScans(String patrolId, List<PatrolScan> scans) {
    final update = {
      'scans': [for (final s in scans) s.toDoc()],
      'scannedIds': scannedIdsOf(scans),
    };
    final last = _localPatrol(patrolId, update);
    return _enqueue((now) {
      if (last()) _pendingPatrols.remove(patrolId);
      final before = _patrols[patrolId];
      final after = before == null ? null : {...before, ...update};
      final ok =
          after != null &&
          _validPatrolUpdate(before!, after, const {'scans', 'scannedIds'}) &&
          after['status'] == PatrolStatus.active.value &&
          _validScans(before, after);
      if (ok) _patrols[patrolId] = after;
      _rev.value++;
      return ok;
    });
  }

  @override
  Future<void> finishPatrol(
    PatrolFinish f, {
    required ReportWrite report,
    CheckWrite? check,
  }) {
    final id = f.patrolId;
    final update = f.toUpdate();
    final last = _localPatrol(id, update);
    final reportDoc = report.toDoc();
    final checkId = check == null ? null : _autoId();
    final checkDoc = check?.toDoc();
    _pendingReports[report.id] = reportDoc;
    if (checkId != null) _pendingChecks[checkId] = checkDoc!;
    _rev.value++;
    return _enqueue((now) {
      if (last()) _pendingPatrols.remove(id);
      _pendingReports.remove(report.id);
      if (checkId != null) _pendingChecks.remove(checkId);
      final before = _patrols[id];
      final after = before == null
          ? null
          : {...before, ...update, 'endedAt': now};
      final reportAfter = {...reportDoc, 'createdAt': now};
      final checkAfter = checkDoc == null ? null : {...checkDoc, 'at': now};
      final ok =
          after != null &&
          _validPatrolDone(id, before!, after, now, reportAfter: reportAfter) &&
          !_reports.containsKey(report.id) &&
          _validReport(reportAfter, now) &&
          _validReportPatrol(report.id, reportAfter, {
            ..._patrols,
            id: after,
          }) &&
          (checkAfter == null ||
              _validCheck(checkAfter, now, reportAfter: reportAfter));
      if (ok) {
        _patrols[id] = after;
        _reports[report.id] = reportAfter;
        if (checkId != null) _checks[checkId] = checkAfter!;
      }
      _rev.value++;
      return ok;
    });
  }

  @override
  Future<void> cancelPatrol(String patrolId, {required DateTime clientEnd}) {
    final update = {
      'status': PatrolStatus.cancelled.value,
      'clientEnd': clientEnd,
    };
    final last = _localPatrol(patrolId, update);
    return _enqueue((now) {
      if (last()) _pendingPatrols.remove(patrolId);
      final before = _patrols[patrolId];
      final after = before == null
          ? null
          : {...before, ...update, 'endedAt': now};
      final ok =
          after != null &&
          _validPatrolUpdate(before!, after, const {
            'status',
            'clientEnd',
            'endedAt',
          }) &&
          _fresh(after['clientEnd'], now) &&
          after['endedAt'] == now;
      if (ok) _patrols[patrolId] = after;
      _rev.value++;
      return ok;
    });
  }

  /// `allow create` של `patrols`: השומר בשמו, `active`, בלי סריקות.
  bool _validPatrolStart(Map<String, Object?> p, DateTime now) {
    final expected = p['expected'];
    final scanned = p['scannedIds'];
    final scans = p['scans'];
    final itemId = p['itemId'];
    return _hasOnly(p, const {
          'guardUid',
          'guardName',
          'shift',
          'clientStart',
          'startedAt',
          'status',
          'route',
          'expected',
          'scannedIds',
          'scans',
          'itemId',
        }) &&
        p['guardUid'] == _uid.value &&
        p['guardName'] == _me?.name &&
        _validShift(p['shift']) &&
        _fresh(p['clientStart'], now) &&
        p['startedAt'] == now &&
        p['status'] == PatrolStatus.active.value &&
        p['route'] is bool &&
        expected is List &&
        expected.isNotEmpty &&
        expected.length <= maxScans &&
        expected.every((e) => e is String) &&
        scanned is List &&
        scanned.isEmpty &&
        scans is List &&
        scans.isEmpty &&
        (itemId == null || (itemId is String && itemId.length <= 60));
  }

  /// `allow update` של `patrols`: רק השומר, רק סיור `active`, רק [allowed]
  /// משתנים (השדות הקבועים לא).
  bool _validPatrolUpdate(
    Map<String, Object?> before,
    Map<String, Object?> after,
    Set<String> allowed,
  ) {
    final changed = {
      for (final k in {...before.keys, ...after.keys})
        if (!_deepEq(before[k], after[k])) k,
    };
    return _canUseApp &&
        before['guardUid'] == _uid.value &&
        before['status'] == PatrolStatus.active.value &&
        allowed.containsAll(changed);
  }

  /// `validScans`: רק נקודות מ-`expected`, כל אחת פעם אחת, וסריקה שנרשמה לא
  /// נמחקת ולא משתנה.
  static bool _validScans(
    Map<String, Object?> before,
    Map<String, Object?> after,
  ) {
    final scans = after['scans'];
    final ids = after['scannedIds'];
    final expected = after['expected']! as List;
    final oldScans = before['scans']! as List;
    final oldIds = before['scannedIds']! as List;
    return scans is List &&
        ids is List &&
        scans.length <= maxScans &&
        scans.length == ids.length &&
        ids.toSet().length == ids.length &&
        ids.every(expected.contains) &&
        oldIds.every(ids.contains) &&
        scans.length >= oldScans.length &&
        _deepEq(scans.sublist(0, oldScans.length), oldScans);
  }

  /// `allow update` ל-`done`: כל הנקודות נסרקו, ודיווח הסיור באותו batch
  /// מצביע על הסיור.
  bool _validPatrolDone(
    String id,
    Map<String, Object?> before,
    Map<String, Object?> after,
    DateTime now, {
    required Map<String, Object?> reportAfter,
  }) {
    final expected = after['expected']! as List;
    final ids = after['scannedIds'];
    final points = after['points'];
    final dist = after['distanceM'];
    return _validPatrolUpdate(before, after, const {
          'status',
          'scans',
          'scannedIds',
          'points',
          'distanceM',
          'clientEnd',
          'endedAt',
          'reportId',
        }) &&
        after['status'] == PatrolStatus.done.value &&
        _validScans(before, after) &&
        ids is List &&
        expected.isNotEmpty &&
        expected.every(ids.contains) &&
        points is List &&
        points.length <= maxRoutePoints &&
        (after['route'] == true || points.isEmpty) &&
        dist is num &&
        dist >= 0 &&
        _fresh(after['clientEnd'], now) &&
        after['endedAt'] == now &&
        after['reportId'] is String &&
        reportAfter['patrolId'] == id;
  }

  /// `validReport` עם `patrolId`: דיווח סיור חייב סיור, ואחר אסור לו. הסיור,
  /// אחרי ה-batch, הוא של אותו שומר, `done`, ומצביע על הדיווח הזה.
  /// [patrolsAfter]: `getAfter`.
  bool _validReportPatrol(
    String reportId,
    Map<String, Object?> r,
    Map<String, Map<String, Object?>> patrolsAfter,
  ) {
    final pid = r['patrolId'];
    // אין סיור בלי תיעוד (FR-43.18): דיווח סיור חייב סיור.
    if (pid == null) return r['type'] != 'patrol';
    final p = pid is String ? patrolsAfter[pid] : null;
    return r['type'] == 'patrol' &&
        p != null &&
        p['guardUid'] == _uid.value &&
        p['status'] == PatrolStatus.done.value &&
        p['reportId'] == reportId;
  }
}

/// דיווח וסימון שנכתבים יחד (batch).
class _Batch {
  _Batch({
    required this.reportId,
    required this.report,
    required this.checkId,
    required this.check,
  });

  final String? reportId;
  final Map<String, Object?>? report;
  final String? checkId;
  final Map<String, Object?>? check;
}

/// כתיבה בתור לשרת.
class _Write {
  _Write(this.commit);

  final bool Function(DateTime now) commit;
  final done = Completer<void>();
}
