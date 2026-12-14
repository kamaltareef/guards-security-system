import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/checklist/checklist_data.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:guards_security_system/features/reports/report_data.dart';

const _guard = Profile(
  uid: 'u-guard',
  name: 'שומר לדוגמה',
  role: Role.guard,
  active: true,
);
const _officer = Profile(
  uid: 'u-officer',
  name: 'קב"ט לדוגמה',
  role: Role.officer,
  active: true,
);

Check _check(String itemId, {String? reportId, String title = ''}) => Check(
  id: 'c-$itemId',
  shift: '2026-11-04',
  itemId: itemId,
  title: title,
  guardName: 'שומר',
  time: DateTime(2026, 11, 4, 22),
  reportId: reportId,
);

const _plain = ChecklistItem(id: 'p', title: 'בדיקת גדר', time: '', link: null);
final _template = ChecklistTemplate([...defaultTemplate.items, _plain]);

Future<(MockBackend, MockNetwork)> _server(String id) async {
  final network = MockNetwork();
  final b = MockBackend(latency: Duration.zero, network: network);
  await b.signIn(idToEmail(id), idToPassword(id));
  return (b, network);
}

void main() {
  group('buildChecklist', () {
    test('tonight: buttons, the auto hint, and what is done', () {
      final m = buildChecklist(
        template: _template,
        checks: [_check('patrol', reportId: 'r1')],
        pending: const {},
        isCurrent: true,
      );
      expect(m.doneCount, 1);
      final byId = {for (final r in m.rows) r.item.id: r};
      expect(byId['patrol']!.done?.reportId, 'r1');
      expect(byId['patrol']!.canAct, isFalse);
      expect(byId['close']!.autoHint, isTrue);
      expect(byId['close']!.canAct, isTrue);
      expect(byId['p']!.autoHint, isFalse);
      expect(byId['p']!.canAct, isTrue);
      expect(m.rows.any((r) => r.missed), isFalse);
    });

    test('a past night: not done, no buttons', () {
      final m = buildChecklist(
        template: _template,
        checks: const [],
        pending: const {},
        isCurrent: false,
      );
      expect(m.rows.every((r) => r.missed && !r.canAct && !r.autoHint), isTrue);
    });

    test('a task waiting in the queue', () {
      final m = buildChecklist(
        template: _template,
        checks: const [],
        pending: const {'open'},
        isCurrent: true,
      );
      final open = m.rows.firstWhere((r) => r.item.id == 'open');
      expect(open.waiting, isTrue);
      expect(open.canAct, isFalse);
      expect(open.autoHint, isFalse);
    });

    test('checks of removed tasks are listed (gap 32)', () {
      final m = buildChecklist(
        template: _template,
        checks: [_check('gone', title: 'משימה ישנה')],
        pending: const {},
        isCurrent: true,
      );
      expect(m.orphans.single.title, 'משימה ישנה');
      expect(m.doneCount, 0);
    });
  });

  test('action labels', () {
    expect(actionLabel(defaultTemplate.items[0]), 'לדיווח עם תמונות');
    expect(actionLabel(defaultTemplate.items[1]), 'התחלת סיור');
    expect(actionLabel(_plain), 'סימון בוצע');
  });

  group('validateTemplate', () {
    ChecklistItem item(String title, String time) =>
        ChecklistItem(id: 'x', title: title, time: time, link: null);

    test('a name is required', () {
      expect(validateTemplate([item('  ', '')]).error, 'לכל משימה צריך שם.');
    });

    test('time is H:MM or HH:MM, or empty', () {
      for (final ok in ['', '9:30', '21:30', '05:00', '23:59']) {
        expect(validateTemplate([item('a', ok)]).error, '', reason: ok);
      }
      for (final bad in ['24:00', '21:3', '2130', '21:60', 'ab']) {
        expect(
          validateTemplate([item('a', bad)]).error,
          'שעה בפורמט 21:30, או ריק.',
          reason: bad,
        );
      }
    });

    test('names and times are trimmed', () {
      final r = validateTemplate([item(' סיור ', ' 22:00 ')]);
      expect(r.items!.single.title, 'סיור');
      expect(r.items!.single.time, '22:00');
    });
  });

  test('the time field adds the colon while typing', () {
    final steps = {
      '2': '2',
      '22': '22',
      '223': '22:3',
      '2230': '22:30',
      '93': '93',
      '930': '9:30',
      '0930': '09:30',
      '21:30': '21:30',
      '22:': '22',
      '223012': '22:30',
      '': '',
    };
    steps.forEach((typed, shown) {
      expect(formatTimeInput(typed), shown, reason: typed);
      // מה שמוצג עובר את הבדיקה של השמירה כשהוא שלם.
      if (shown.contains(':') && shown.split(':')[1].length == 2) {
        expect(
          validateTemplate([
            ChecklistItem(id: 'x', title: 'a', time: shown, link: null),
          ]).error,
          '',
          reason: shown,
        );
      }
    });
  });

  test('new item ids look like the original', () {
    expect(newItemId(), matches(RegExp(r'^item-[0-9a-z]+$')));
    expect(newItemId(), isNot(newItemId()));
  });

  group('markDone', () {
    test('online: on the server, with the check fields', () async {
      final (b, network) = await _server('000000026');
      final r = await markDone(
        checklist: b,
        network: network,
        profile: _guard,
        shift: '2026-11-04',
        item: _plain,
        now: DateTime.now(),
      );
      expect(r, SendResult.sent);
      final doc = b.checksOnServer.values.single;
      expect(doc['itemId'], 'p');
      expect(doc['title'], 'בדיקת גדר');
      expect(doc.containsKey('reportId'), isFalse);
    });

    test('offline: queued, pending in the list, sent later (gap 28)', () async {
      final (b, network) = await _server('000000026');
      network.online = false;
      final r = await markDone(
        checklist: b,
        network: network,
        profile: _guard,
        shift: '2026-11-04',
        item: _plain,
      );
      expect(r, SendResult.queued);
      expect((await b.watchChecks('2026-11-04').first).single.pending, isTrue);
      network.online = true;
      // מחכים שהסימון יגיע לשרת, ולא זמן קבוע (בהרצה עמוסה זה לוקח יותר).
      final sent = await b
          .watchChecks('2026-11-04')
          .firstWhere((l) => !l.single.pending)
          .timeout(const Duration(seconds: 2));
      expect(sent.single.pending, isFalse);
    });
  });

  group('saveTemplate', () {
    test('an officer saves, and the list updates', () async {
      final (b, _) = await _server('000000018');
      await saveTemplate(checklist: b, profile: _officer, items: [_plain]);
      expect((await b.watchTemplate().first).items.single.id, 'p');
      expect(b.templateOnServer!['updatedBy'], 'u-officer');
    });

    test('a guard is rejected', () async {
      final (b, _) = await _server('000000026');
      await expectLater(
        saveTemplate(checklist: b, profile: _guard, items: [_plain]),
        throwsA(isA<DataFailure>()),
      );
    });

    test('offline it gives up instead of waiting forever (bug 5)', () async {
      final (b, network) = await _server('000000018');
      network.online = false;
      await expectLater(
        saveTemplate(
          checklist: b,
          profile: _officer,
          items: [_plain],
          timeout: const Duration(milliseconds: 20),
        ),
        throwsA(anything),
      );
    });
  });

  test('a report preset changes on every request', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final n = container.read(reportPresetProvider.notifier);
    n.request(ReportType.close);
    final first = container.read(reportPresetProvider);
    n.request(ReportType.close);
    expect(container.read(reportPresetProvider), isNot(first));
    expect(container.read(reportPresetProvider)!.type, ReportType.close);
  });
}
