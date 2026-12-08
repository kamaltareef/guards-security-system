import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/reports/correction_data.dart';
import 'package:guards_security_system/features/reports/models.dart';

// תיקון דיווח (FR-48) בשרת המדומה, מול הכללים המורחבים של `firestore.rules`:
// עדכון מבוקר של `reports`, `versions` שנכתב פעם אחת, ותמונות לדיווח קיים.

const _guard = '000000026';
const _guard2 = '000000067';
const _officer = '000000018';

const _guardProfile = Profile(
  uid: 'u-guard',
  name: 'שומר לדוגמה',
  role: Role.guard,
  active: true,
);

class _World {
  _World() {
    backend = MockBackend(
      latency: Duration.zero,
      network: network,
      clock: () => now,
    );
  }

  final network = MockNetwork();
  late final MockBackend backend;
  DateTime now = DateTime(2026, 11, 4, 22);

  String? uid;

  Future<void> as(String id) async {
    await backend.signOut();
    await backend.signIn(idToEmail(id), idToPassword(id));
    uid = await backend.uidChanges().first;
  }

  Future<Profile> me() async =>
      (await backend.watchProfile(uid!).firstWhere((p) => p != null))!;
}

const _p1 = ReportPhoto(path: '', w: 4, h: 3);

/// סגירה של השומר, עם תמונה אחת, בשרת.
Future<Report> _close(_World w) async {
  final b = w.backend;
  await w.as(_guard);
  final id = b.newReportId();
  final photo = ReportPhoto(path: photoPath(id, 0), w: 4, h: 3);
  await b.setPhoto(
    photo.path,
    reportId: id,
    guardUid: 'u-guard',
    data: Uint8List(3),
  );
  await b.commitReport(
    ReportWrite(
      id: id,
      type: ReportType.close,
      guardUid: 'u-guard',
      guardName: 'שומר לדוגמה',
      note: 'שער 3 נסגר.',
      alarm: true,
      alarmMode: AlarmMode.house2,
      photos: [photo],
      shift: '2026-11-04',
      clientTime: w.now,
    ),
  );
  return (await b.fetchReport(id))!;
}

CorrectionWrite _fix(
  Report r,
  Profile by, {
  AlarmMode mode = AlarmMode.full,
  String reason = 'סימנתי לא נכון',
  List<ReportPhoto> added = const [],
}) => CorrectionWrite.of(
  r,
  correctedContent(r, CorrectionDraft.of(r).withAlarmMode(mode), added),
  by: by,
  reason: reason,
);

Future<void> _rejected(Future<void> f) =>
    expectLater(f, throwsA(isA<DataFailure>()));

/// כתיבה מזויפת: כמו תיקון, עם שדות שמשתנים בנוסף.
class _Forged extends CorrectionWrite {
  _Forged(CorrectionWrite c, this.extra)
    : super(
        reportId: c.reportId,
        previous: c.previous,
        next: c.next,
        editedBy: c.editedBy,
        editedByName: c.editedByName,
        editReason: c.editReason,
      );

  final Map<String, Object?> extra;

  @override
  Map<String, Object?> toUpdate() => {...super.toUpdate(), ...extra};
}

void main() {
  test('a guard corrects own report: new version, the original kept', () async {
    final w = _World();
    final r = await _close(w);
    w.now = w.now.add(const Duration(hours: 2));
    await w.backend.correctReport(_fix(r, await w.me()));

    final after = (await w.backend.fetchReport(r.id))!;
    expect(after.version, 2);
    expect(after.alarmMode, AlarmMode.full);
    expect(after.editedBy, 'u-guard');
    expect(after.editedByName, 'שומר לדוגמה');
    expect(after.editedAt, w.now);
    expect(after.editReason, 'סימנתי לא נכון');
    // מה שלא משתנה נשאר.
    expect(after.time, r.time);
    expect(after.createdAt, r.createdAt);

    final v1 = w.backend.versionsOnServer(r.id)[1]!;
    expect(v1['alarmMode'], 'house2');
    expect(v1['by'], 'u-guard');
    expect(v1['at'], r.createdAt);
    expect(v1.containsKey('reason'), isFalse);

    final versions = await w.backend.watchVersions(r.id).first;
    expect(versions.single.n, 1);
    expect(versions.single.content, r.content);
  });

  test('the second correction saves the first one as version 2', () async {
    final w = _World();
    final r = await _close(w);
    await w.backend.correctReport(_fix(r, await w.me()));
    final r2 = (await w.backend.fetchReport(r.id))!;
    await w.as(_officer);
    await w.backend.correctReport(
      _fix(r2, await w.me(), mode: AlarmMode.house1, reason: 'בדקתי'),
    );
    final v2 = w.backend.versionsOnServer(r.id)[2]!;
    expect(v2['alarmMode'], 'full');
    expect(v2['by'], 'u-guard');
    expect(v2['reason'], 'סימנתי לא נכון');
    expect((await w.backend.fetchReport(r.id))!.version, 3);
  });

  test('two corrections of the same version: the second is rejected', () async {
    final w = _World();
    final r = await _close(w);
    final guard = await w.me();
    await w.backend.correctReport(_fix(r, guard));
    await _rejected(
      w.backend.correctReport(_fix(r, guard, mode: AlarmMode.house1)),
    );
    final after = (await w.backend.fetchReport(r.id))!;
    expect(after.alarmMode, AlarmMode.full);
    expect(w.backend.versionsOnServer(r.id).keys, [1]);
  });

  test('who: own report within 16 hours, or an officer', () async {
    final w = _World();
    final r = await _close(w);

    await w.as(_guard2);
    await _rejected(w.backend.correctReport(_fix(r, await w.me())));

    await w.as(_guard);
    w.now = r.createdAt!.add(const Duration(hours: 16));
    await _rejected(w.backend.correctReport(_fix(r, _guardProfile)));

    await w.as(_officer);
    w.now = r.createdAt!.add(const Duration(days: 30));
    await w.backend.correctReport(_fix(r, await w.me()));
    expect((await w.backend.fetchReport(r.id))!.editedByName, 'קב"ט לדוגמה');
  });

  test('the rules reject a correction that breaks them', () async {
    final w = _World();
    final r = await _close(w);
    final me = await w.me();
    final good = _fix(r, me);

    Future<void> bad(CorrectionWrite c) async {
      await _rejected(w.backend.correctReport(c));
      expect((await w.backend.fetchReport(r.id))!.version, 1);
      expect(w.backend.versionsOnServer(r.id), isEmpty);
    }

    // מי ומתי לא משתנים.
    await bad(_Forged(good, {'guardName': 'אחר'}));
    await bad(_Forged(good, {'type': 'open'}));
    await bad(
      _Forged(good, {'clientTime': w.now.add(const Duration(minutes: 1))}),
    );
    await bad(_Forged(good, {'shift': '2026-11-05'}));
    // התוכן לפי הכללים של הטופס.
    await bad(_Forged(good, {'alarmMode': null}));
    // תמונות לא נמחקות ולא מוחלפות.
    await bad(_Forged(good, {'photos': <Object?>[]}));
    await bad(
      _Forged(good, {
        'photos': [_p1.toDoc()],
      }),
    );
    // הגרסה, השם והסיבה.
    await bad(_Forged(good, {'version': 3}));
    await bad(_Forged(good, {'editedByName': 'מישהו'}));
    await bad(_Forged(good, {'editedBy': 'u-officer'}));
    await bad(_Forged(good, {'editReason': ''}));
    await bad(_Forged(good, {'editReason': 'א' * 201}));
    // הגרסה הקודמת חייבת להיות כמו שהייתה.
    await bad(
      CorrectionWrite(
        reportId: r.id,
        previous: ReportVersion(
          n: 1,
          content: r.content,
          by: 'u-guard',
          byName: 'שומר לדוגמה',
          at: r.createdAt!,
          reason: 'סיבה',
        ),
        next: good.next,
        editedBy: me.uid,
        editedByName: me.name,
        editReason: 'ס',
      ),
    );
    await bad(
      CorrectionWrite(
        reportId: r.id,
        previous: ReportVersion(
          n: 1,
          content: good.next,
          by: 'u-guard',
          byName: 'שומר לדוגמה',
          at: r.createdAt!,
        ),
        next: good.next,
        editedBy: me.uid,
        editedByName: me.name,
        editReason: 'ס',
      ),
    );

    await w.backend.correctReport(good);
  });

  test('at most 20 corrections', () async {
    final w = _World();
    var r = await _close(w);
    final me = await w.me();
    for (var i = 0; i < 20; i++) {
      await w.backend.correctReport(
        _fix(
          r,
          me,
          mode: i.isEven ? AlarmMode.full : AlarmMode.house1,
          reason: 'תיקון ${i + 1}',
        ),
      );
      r = (await w.backend.fetchReport(r.id))!;
    }
    expect(r.version, maxVersion);
    await _rejected(
      w.backend.correctReport(_fix(r, me, mode: AlarmMode.house2)),
    );
  });

  test('offline: pending at once, versions too, sent on reconnect', () async {
    final w = _World();
    final r = await _close(w);
    w.network.online = false;
    var done = false;
    w.backend.correctReport(_fix(r, await w.me())).then((_) => done = true);

    final now = await w.backend
        .watchShiftReports('2026-11-04', '2026-11-04')
        .first;
    expect(now.single.pending, isTrue);
    expect(now.single.alarmMode, AlarmMode.full);
    expect(now.single.version, 2);
    expect(await w.backend.watchVersions(r.id).first, hasLength(1));
    expect(w.backend.versionsOnServer(r.id), isEmpty);

    w.network.online = true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(done, isTrue);
    final after = await w.backend
        .watchShiftReports('2026-11-04', '2026-11-04')
        .first;
    expect(after.single.pending, isFalse);
    expect(after.single.version, 2);
  });

  test('offline: a rejected correction is rolled back', () async {
    final w = _World();
    final r = await _close(w);
    final me = await w.me();
    await w.backend.correctReport(_fix(r, me));
    w.network.online = false;
    // נכתב על גרסה 1, אבל בשרת כבר 2.
    final stale = w.backend.correctReport(_fix(r, me, mode: AlarmMode.house1));
    w.network.online = true;
    await _rejected(stale);
    final after =
        (await w.backend.watchShiftReports('2026-11-04', '2026-11-04').first)
            .single;
    expect(after.alarmMode, AlarmMode.full);
    expect(after.pending, isFalse);
    expect(await w.backend.watchVersions(r.id).first, hasLength(1));
  });

  test(
    'photos for an existing report: new numbers, by who may correct',
    () async {
      final w = _World();
      final r = await _close(w);
      Future<void> put(int n) => w.backend.setPhoto(
        'reportPhotos/${r.id}-$n',
        reportId: r.id,
        guardUid: w.uid!,
        data: Uint8List(2),
      );

      // תמונה 1 כבר בדיווח: נעולה.
      await _rejected(put(1));
      await put(2);

      await w.as(_guard2);
      await _rejected(put(3));
      await w.as(_officer);
      await put(3);

      await w.as(_guard);
      w.now = r.createdAt!.add(const Duration(hours: 17));
      await _rejected(put(4));
    },
  );
}
