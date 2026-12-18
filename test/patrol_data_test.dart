import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/patrol/patrol_data.dart';
import 'package:guards_security_system/features/reports/models.dart';

Checkpoint _cp(String id, {bool active = true}) => Checkpoint(
  id: id,
  name: 'נקודה $id',
  codeHash: checkpointCodeHash(_code(id)),
  active: active,
);

// קוד של מדבקה קיימת: בלי פורמט (FR-44.3). הזיהוי הוא לפי hash.
String _code(String id) => 'https://site.test/c/$id';

ChecklistItem _patrol(String id, String time) =>
    ChecklistItem(id: id, title: 'סיור', time: time, link: ReportType.patrol);

final _template = ChecklistTemplate([
  const ChecklistItem(
    id: 'close',
    title: 'סגירה',
    time: '21:30',
    link: ReportType.close,
  ),
  _patrol('p1', '22:00'),
  _patrol('p2', '00:30'),
  _patrol('p3', '03:00'),
]);

Check _done(String itemId) => Check(
  id: 'c-$itemId',
  shift: '2026-12-08',
  itemId: itemId,
  title: 'סיור',
  guardName: 'שומר',
  time: DateTime(2026, 12, 8, 23),
);

void main() {
  group('startProblem (FR-43.2)', () {
    final cps = [_cp('a')];
    test('only in shift hours, 21:00–05:00', () {
      expect(
        startProblem(DateTime(2026, 12, 8, 21), cps, hasActive: false),
        isNull,
      );
      expect(
        startProblem(DateTime(2026, 12, 9, 4, 59), cps, hasActive: false),
        isNull,
      );
      expect(
        startProblem(DateTime(2026, 12, 8, 14), cps, hasActive: false),
        notInShiftHours,
      );
      expect(
        startProblem(DateTime(2026, 12, 9, 5), cps, hasActive: false),
        notInShiftHours,
      );
      expect(
        startProblem(DateTime(2026, 12, 8, 20, 59), cps, hasActive: false),
        notInShiftHours,
      );
    });

    test('needs an active checkpoint, and no active patrol', () {
      final night = DateTime(2026, 12, 8, 23);
      expect(
        startProblem(night, [_cp('a', active: false)], hasActive: false),
        noActiveCheckpoints,
      );
      expect(
        startProblem(night, const [], hasActive: false),
        noActiveCheckpoints,
      );
      expect(startProblem(night, cps, hasActive: true), hasActivePatrol);
    });

    test('expected: the active checkpoints at the start', () {
      final all = [_cp('a'), _cp('b', active: false), _cp('c')];
      expect(expectedAtStart(all).map((c) => c.id), ['a', 'c']);
    });
  });

  group('patrolDeadline (FR-43.10)', () {
    test('three hours after the start', () {
      expect(
        patrolDeadline(DateTime(2026, 12, 8, 22, 10)),
        DateTime(2026, 12, 9, 1, 10),
      );
    });

    test('05:30 at the latest, also after midnight', () {
      expect(
        patrolDeadline(DateTime(2026, 12, 9, 3)),
        DateTime(2026, 12, 9, 5, 30),
      );
      expect(
        patrolDeadline(DateTime(2026, 12, 8, 23)),
        DateTime(2026, 12, 9, 2),
      );
    });
  });

  test('fmtElapsed', () {
    expect(fmtElapsed(const Duration(minutes: 23, seconds: 41)), '00:23:41');
    expect(fmtElapsed(const Duration(hours: 2, seconds: 5)), '02:00:05');
    expect(fmtElapsed(const Duration(seconds: -3)), '00:00:00');
  });

  group('checkScan (FR-44.6, FR-44.7)', () {
    final all = [_cp('a'), _cp('b'), _cp('c', active: false), _cp('d')];
    ScanOutcome scan(String code, {List<String> scanned = const []}) =>
        checkScan(code, all, expected: const ['a', 'b'], scanned: scanned);

    test('a checkpoint of this patrol', () {
      final r = scan(' ${_code('b')}\n');
      expect(r, isA<ScanOk>());
      expect((r as ScanOk).checkpoint.id, 'b');
    });

    test('a code that is not of the site', () {
      expect((scan('hello') as ScanError).message, scanUnknown);
      expect((scan('') as ScanError).message, scanUnknown);
      expect((scan(_code('zz')) as ScanError).message, scanUnknown);
    });

    test('scanned twice', () {
      expect(
        (scan(_code('a'), scanned: ['a']) as ScanError).message,
        scanAgain,
      );
    });

    test('inactive, or added after the start', () {
      expect((scan(_code('c')) as ScanError).message, scanInactive);
      expect((scan(_code('d')) as ScanError).message, scanNotInPatrol);
    });
  });

  group('start and end barcodes (FR-43.19, FR-43.20)', () {
    final markers = [
      PatrolMarker(
        kind: MarkerKind.start,
        codeHash: checkpointCodeHash(_code('start')),
      ),
      PatrolMarker(
        kind: MarkerKind.end,
        codeHash: checkpointCodeHash(_code('end')),
      ),
    ];
    final all = [_cp('a'), _cp('b')];
    ScanOutcome scan(String code) => checkScan(
      code,
      all,
      expected: const ['a', 'b'],
      scanned: const [],
      markers: markers,
    );

    test('before the patrol only the start code starts it', () {
      expect(checkStartScan(_code('start'), markers), isNull);
      expect(checkStartScan(' ${_code('start')} ', markers), isNull);
      expect(checkStartScan(_code('a'), markers), scanStartFirst);
      expect(checkStartScan(_code('end'), markers), scanStartFirst);
      expect(checkStartScan(_code('zz'), markers), scanStartFirst);
      // בלי פורמט: כל קוד שאינו ההתחלה הוא "קודם סורקים"; ריק אינו קוד.
      expect(checkStartScan('hello', markers), scanStartFirst);
      expect(checkStartScan('  ', markers), scanUnknown);
    });

    test('during the patrol, in any order', () {
      expect(scan(_code('b')), isA<ScanOk>());
      expect(scan(_code('end')), isA<ScanEnd>());
      expect((scan(_code('start')) as ScanError).message, scanAlreadyStarted);
      expect(scan(_code('a')), isA<ScanOk>());
    });

    test('markerOf', () {
      expect(markerOf(_code('start'), markers), MarkerKind.start);
      expect(markerOf(_code('end'), markers), MarkerKind.end);
      expect(markerOf(_code('a'), markers), isNull);
    });
  });

  test('missingText', () {
    expect(
      missingText(['גדר מזרחית', 'שער 3']),
      'סיור נרשם רק אחרי שכל נקודות הביקורת נסרקו. חסרות: גדר מזרחית, שער 3.',
    );
  });

  group('patrolItemToMark (FR-43.17)', () {
    test('the task it started from, if still open', () {
      expect(
        patrolItemToMark(_template, [_done('p1')], {}, from: 'p2')?.id,
        'p2',
      );
    });

    test('else the first open patrol task', () {
      expect(patrolItemToMark(_template, [], {}, from: null)?.id, 'p1');
      // US-TRK-6: מישהו סימן אותה בינתיים.
      expect(
        patrolItemToMark(_template, [_done('p2')], {}, from: 'p2')?.id,
        'p1',
      );
      expect(
        patrolItemToMark(
          _template,
          [_done('p1'), _done('p2')],
          {},
          from: 'p2',
        )?.id,
        'p3',
      );
      // ממתינה בתור נחשבת כמו שבוצעה.
      expect(patrolItemToMark(_template, [], {'p1'})?.id, 'p2');
    });

    test('none when all are done, or before loading', () {
      expect(
        patrolItemToMark(_template, [
          _done('p1'),
          _done('p2'),
          _done('p3'),
        ], {}),
        isNull,
      );
      expect(patrolItemToMark(null, [], {}), isNull);
      expect(patrolItemToMark(_template, null, {}), isNull);
    });

    test('the default list has three patrols: 22:00, 00:30, 03:00', () {
      expect(
        [
          for (final i in defaultTemplate.items)
            if (i.link == ReportType.patrol) i.time,
        ],
        ['22:00', '00:30', '03:00'],
      );
    });
  });

  test('count texts', () {
    final p = Patrol(
      id: 'p',
      guardUid: 'u',
      guardName: 'ש',
      shift: '2026-12-08',
      clientStart: DateTime(2026, 12, 8, 22),
      status: PatrolStatus.done,
      route: false,
      expected: const ['a', 'b', 'c'],
      scannedIds: const ['a', 'b'],
      scans: const [],
    );
    expect(patrolCountTag(p), 'סיור מתועד · 2/3');
    expect(patrolCountText(p), '2 מתוך 3 נקודות');
  });
}
