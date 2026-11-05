import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/features/log/log_data.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:guards_security_system/features/reports/outbox_store.dart';

const _me = Profile(uid: 'me', name: 'שומר א', role: Role.guard, active: true);

Report _r(
  String id, {
  String shift = '2026-11-04',
  String uid = 'me',
  String name = 'שומר א',
  ReportType type = ReportType.patrol,
  int hour = 22,
}) => Report(
  id: id,
  type: type,
  guardUid: uid,
  guardName: name,
  time: DateTime(2026, 11, 4, hour),
  shift: shift,
  note: '',
  alarm: null,
  alarmMode: null,
  photos: const [],
  pending: false,
);

OutboxEntry _queued(
  String id, {
  String uid = 'me',
  String shift = '2026-11-04',
}) => OutboxEntry(
  id: id,
  guardUid: uid,
  type: ReportType.open,
  note: '',
  alarm: false,
  alarmMode: null,
  photos: [OutboxPhoto(bytes: Uint8List(1), w: 1, h: 1)],
  shift: shift,
  clientTime: DateTime(2026, 11, 4, 23),
);

LogModel _log({
  List<Report>? sent = const [],
  List<OutboxEntry> outbox = const [],
  String night = '2026-11-04',
  String tonight = '2026-11-04',
  ReportType? type,
  String? guard,
}) => buildLog(
  sent: sent,
  outbox: outbox,
  profile: _me,
  night: night,
  tonight: tonight,
  typeFilter: type,
  guardFilter: guard,
);

void main() {
  test('the week runs Sunday to Saturday and counts each night', () {
    final m = _log(
      sent: [
        _r('a'),
        _r('b'),
        _r('c', shift: '2026-11-02'),
      ],
    );
    expect(m.nights.first, '2026-11-01');
    expect(m.nights.last, '2026-11-07');
    expect(m.counts['2026-11-04'], 2);
    expect(m.counts['2026-11-02'], 1);
    expect(m.counts['2026-11-01'], 0);
  });

  test('newest first', () {
    final m = _log(sent: [_r('early', hour: 21), _r('late', hour: 23)]);
    expect(m.list.map((e) => e.report.id), ['late', 'early']);
  });

  test(
    'queued reports: only mine, only this week, until the server has them',
    () {
      final m = _log(
        sent: [_r('sent')],
        outbox: [
          _queued('q'),
          _queued('other', uid: 'someone'),
          _queued('old', shift: '2026-10-20'),
          _queued('sent'),
        ],
      );
      final ids = m.list.map((e) => e.report.id).toList();
      expect(ids, unorderedEquals(['q', 'sent']));
      final q = m.list.firstWhere((e) => e.report.id == 'q');
      expect(q.report.pending, isTrue);
      expect(q.report.guardName, 'שומר א');
      expect(q.local, hasLength(1));
      expect(m.counts['2026-11-04'], 2);
    },
  );

  test('type filter', () {
    final m = _log(
      sent: [
        _r('p'),
        _r('i', type: ReportType.incident),
      ],
      type: ReportType.incident,
    );
    expect(m.list.map((e) => e.report.id), ['i']);
  });

  test('guards are listed by name, before the type filter', () {
    final m = _log(
      sent: [
        _r('1', uid: 'b', name: 'בני'),
        _r('2', uid: 'a', name: 'אבי', type: ReportType.incident),
      ],
      type: ReportType.patrol,
    );
    expect(m.guards.map((g) => g.name), ['אבי', 'בני']);
  });

  test(
    'guard filter, and it falls back to all on a one-guard night (bug 4)',
    () {
      final two = [
        _r('1', uid: 'a', name: 'אבי'),
        _r('2', uid: 'b', name: 'בני'),
      ];
      expect(_log(sent: two, guard: 'b').list.map((e) => e.report.id), ['2']);

      final one = _log(
        sent: [_r('3', uid: 'a', name: 'אבי', shift: '2026-11-03')],
        night: '2026-11-03',
        guard: 'b',
      );
      expect(one.guardFilter, isNull);
      expect(one.list, hasLength(1));
    },
  );

  test('empty messages', () {
    expect(
      _log().empty,
      'עדיין אין דיווחים הלילה. דיווח חדש נשלח מהלשונית "דיווח".',
    );
    expect(_log(night: '2026-11-02').empty, 'אין דיווחים בלילה הזה.');
    expect(
      _log(sent: [_r('p')], type: ReportType.incident).empty,
      'אין דיווחים שמתאימים לסינון.',
    );
    // בטעינה אין הודעה.
    expect(_log(sent: null).empty, '');
  });

  test('week navigation stops at tonight', () {
    expect(goWeek('2026-11-04', -1, '2026-11-04'), '2026-10-28');
    expect(goWeek('2026-10-28', 1, '2026-11-04'), '2026-11-04');
    expect(goWeek('2026-10-30', 1, '2026-11-04'), '2026-11-04');
    expect(goWeek('2026-10-20', 1, '2026-11-04'), '2026-10-27');
  });

  test('labels', () {
    expect(photosLabel(1), 'תמונה אחת');
    expect(photosLabel(3), '3 תמונות');
    expect(countLabel(0), 'אין דיווחים');
    expect(countLabel(1), 'דיווח אחד');
    expect(countLabel(2), '2 דיווחים');
  });
}
