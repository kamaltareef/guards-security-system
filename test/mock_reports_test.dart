import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/reports/models.dart';

// השרת המדומה מול הכללים של `firestore.rules` ומול ההתנהגות של Firestore בלי
// קליטה. שומר לדוגמה: `u-guard`.

final _now = DateTime(2026, 11, 4, 22);

Future<(MockBackend, MockNetwork)> _signedIn() async {
  final network = MockNetwork();
  final b = MockBackend(
    latency: Duration.zero,
    network: network,
    clock: () => _now,
  );
  await b.signIn(idToEmail('000000026'), idToPassword('000000026'));
  return (b, network);
}

ReportWrite _report(
  String id, {
  ReportType type = ReportType.problem,
  String guardUid = 'u-guard',
  String guardName = 'שומר לדוגמה',
  String note = 'בעיה',
  bool? alarm,
  AlarmMode? alarmMode,
  List<ReportPhoto> photos = const [],
  DateTime? clientTime,
}) => ReportWrite(
  id: id,
  type: type,
  guardUid: guardUid,
  guardName: guardName,
  note: note,
  alarm: alarm,
  alarmMode: alarmMode,
  photos: photos,
  shift: '2026-11-04',
  clientTime: clientTime ?? _now,
);

Future<void> _rejected(Future<void> f) =>
    expectLater(f, throwsA(isA<DataFailure>()));

void main() {
  test('report ids are 20 letters and digits', () async {
    final (b, _) = await _signedIn();
    expect(b.newReportId(), matches(RegExp(r'^[A-Za-z0-9]{20}$')));
  });

  test('a valid report reaches the server with a check', () async {
    final (b, _) = await _signedIn();
    final id = b.newReportId();
    await b.commitReport(
      _report(id),
      check: CheckWrite(
        shift: '2026-11-04',
        item: defaultTemplate.items[1],
        guardUid: 'u-guard',
        guardName: 'שומר לדוגמה',
        clientTime: _now,
        reportId: id,
      ),
    );
    expect(b.reportsOnServer[id]!['createdAt'], _now);
    expect(b.checksOnServer.values.single['reportId'], id);
  });

  test('the rules reject what validReport rejects', () async {
    final (b, _) = await _signedIn();
    final photo = [const ReportPhoto(path: 'p', w: 1, h: 1)];
    await _rejected(
      b.commitReport(
        _report(
          b.newReportId(),
          type: ReportType.patrol,
          note: '',
          photos: photo,
        ),
      ),
    );
    // סיור בלי patrolId (FR-43.18).
    await _rejected(
      b.commitReport(
        _report(b.newReportId(), type: ReportType.patrol, note: ''),
      ),
    );
    await _rejected(
      b.commitReport(_report(b.newReportId(), type: ReportType.close)),
    );
    await _rejected(
      b.commitReport(
        _report(
          b.newReportId(),
          type: ReportType.close,
          photos: photo,
          alarm: true,
        ),
      ),
    );
    await _rejected(
      b.commitReport(
        _report(b.newReportId(), type: ReportType.incident, note: ''),
      ),
    );
    await _rejected(b.commitReport(_report(b.newReportId(), note: 'x' * 2001)));
    await _rejected(
      b.commitReport(_report(b.newReportId(), guardName: 'שם אחר')),
    );
    await _rejected(
      b.commitReport(
        _report(
          b.newReportId(),
          clientTime: _now.add(const Duration(minutes: 6)),
        ),
      ),
    );
    expect(b.reportsOnServer, isEmpty);
    await b.commitReport(
      _report(
        b.newReportId(),
        type: ReportType.close,
        photos: photo,
        alarm: true,
        alarmMode: AlarmMode.house1,
      ),
    );
    expect(b.reportsOnServer, hasLength(1));
  });

  test('a report cannot be written twice', () async {
    final (b, _) = await _signedIn();
    final id = b.newReportId();
    await b.commitReport(_report(id));
    await _rejected(b.commitReport(_report(id)));
  });

  test('offline: pending at once, sent when reception returns', () async {
    final (b, network) = await _signedIn();
    network.online = false;
    final id = b.newReportId();
    var done = false;
    b.commitReport(_report(id)).then((_) => done = true);
    final first = await b.watchShiftReports('2026-11-04', '2026-11-04').first;
    expect(first.single.pending, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(done, isFalse);
    expect(b.reportsOnServer, isEmpty);

    network.online = true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(done, isTrue);
    final after = await b.watchShiftReports('2026-11-04', '2026-11-04').first;
    expect(after.single.pending, isFalse);
  });

  test('offline: a rejected write disappears when reception returns', () async {
    final (b, network) = await _signedIn();
    network.online = false;
    final write = b.commitReport(
      _report(b.newReportId(), type: ReportType.incident, note: ''),
    );
    expect(
      await b.watchShiftReports('2026-11-04', '2026-11-04').first,
      hasLength(1),
    );
    network.online = true;
    await _rejected(write);
    expect(
      await b.watchShiftReports('2026-11-04', '2026-11-04').first,
      isEmpty,
    );
  });

  test('photos: written before the report, then locked', () async {
    final (b, _) = await _signedIn();
    final id = b.newReportId();
    final data = Uint8List.fromList([1, 2, 3]);
    await b.setPhoto(
      photoPath(id, 0),
      reportId: id,
      guardUid: 'u-guard',
      data: data,
    );
    // ניסיון חוזר מותר כל עוד הדיווח לא קיים.
    await b.setPhoto(
      photoPath(id, 0),
      reportId: id,
      guardUid: 'u-guard',
      data: data,
    );
    expect(await b.loadPhoto(photoPath(id, 0)), data);
    await b.commitReport(
      _report(
        id,
        type: ReportType.incident,
        note: 'x',
        photos: [ReportPhoto(path: photoPath(id, 0), w: 1, h: 1)],
      ),
    );
    await _rejected(
      b.setPhoto(
        photoPath(id, 0),
        reportId: id,
        guardUid: 'u-guard',
        data: data,
      ),
    );
  });

  test('photos: a million bytes or more is rejected', () async {
    final (b, _) = await _signedIn();
    final id = b.newReportId();
    await _rejected(
      b.setPhoto(
        photoPath(id, 0),
        reportId: id,
        guardUid: 'u-guard',
        data: Uint8List(1000000),
      ),
    );
  });

  test('offline: a photo waits, and the server read fails', () async {
    final (b, network) = await _signedIn();
    network.online = false;
    final id = b.newReportId();
    var done = false;
    b
        .setPhoto(
          photoPath(id, 0),
          reportId: id,
          guardUid: 'u-guard',
          data: Uint8List(1),
        )
        .then((_) => done = true);
    await expectLater(b.reportExistsOnServer(id), throwsA(isA<DataFailure>()));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(done, isFalse);
    network.online = true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(done, isTrue);
    expect(await b.reportExistsOnServer(id), isFalse);
  });

  test('watchShiftReports filters the range', () async {
    final (b, _) = await _signedIn();
    await b.commitReport(_report(b.newReportId()));
    expect(
      await b.watchShiftReports('2026-11-05', '2026-11-11').first,
      isEmpty,
    );
    expect(
      await b.watchShiftReports('2026-11-01', '2026-11-07').first,
      hasLength(1),
    );
  });
}
