import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/reports/models.dart';

final _photo = DraftPhoto(bytes: Uint8List(4), w: 4, h: 3);

void main() {
  group('ReportPhoto', () {
    test('toDoc and fromDoc round-trip, also with numbers as doubles', () {
      const p = ReportPhoto(path: 'reportPhotos/abc-1', w: 1280, h: 960);
      expect(p.toDoc(), {'path': 'reportPhotos/abc-1', 'w': 1280, 'h': 960});
      expect(ReportPhoto.fromDoc(p.toDoc()), p);
      expect(
        ReportPhoto.fromDoc({
          'path': 'reportPhotos/abc-1',
          'w': 1280.0,
          'h': 960.0,
        }),
        p,
      );
    });

    test('equality and hashCode follow the three fields', () {
      const a = ReportPhoto(path: 'x', w: 1, h: 2);
      expect(a, const ReportPhoto(path: 'x', w: 1, h: 2));
      expect(a.hashCode, const ReportPhoto(path: 'x', w: 1, h: 2).hashCode);
      expect(a, isNot(const ReportPhoto(path: 'y', w: 1, h: 2)));
      expect(a, isNot(const ReportPhoto(path: 'x', w: 9, h: 2)));
      expect(a, isNot(const ReportPhoto(path: 'x', w: 1, h: 9)));
      expect(a == Object(), isFalse);
    });
  });

  test('parse accepts only the stored values', () {
    for (final t in ReportType.values) {
      expect(ReportType.parse(t.value), t);
    }
    for (final m in AlarmMode.values) {
      expect(AlarmMode.parse(m.value), m);
    }
    expect(ReportType.parse('delete'), isNull);
    expect(ReportType.parse(null), isNull);
    expect(AlarmMode.parse('off'), isNull);
    expect(AlarmMode.parse(3), isNull);
  });

  group('validateDraft', () {
    test('close and open need a photo', () {
      for (final t in [ReportType.close, ReportType.open]) {
        final d = const Draft().withType(t);
        expect(validateDraft(d), 'צריך לצרף לפחות תמונה אחת של השערים.');
        expect(validateDraft(d.withPhotos([_photo])), '');
      }
    });

    test('close with alarm needs a mode', () {
      final d = const Draft()
          .withType(ReportType.close)
          .withPhotos([_photo])
          .withAlarm(true);
      expect(validateDraft(d), 'צריך לבחור איך האזעקה נדרכה.');
      expect(validateDraft(d.withAlarmMode(AlarmMode.house2)), '');
    });

    test('open with alarm needs no mode', () {
      final d = const Draft()
          .withType(ReportType.open)
          .withPhotos([_photo])
          .withAlarm(true);
      expect(validateDraft(d), '');
    });

    test('incident and problem need a note, blank does not count', () {
      final i = const Draft().withType(ReportType.incident).withNote('  \n');
      expect(validateDraft(i), 'צריך לכתוב מה קרה.');
      final p = const Draft().withType(ReportType.problem);
      expect(validateDraft(p), 'צריך לכתוב מה הבעיה.');
      expect(validateDraft(p.withNote('שער 2')), '');
    });

    test('patrol is always valid', () {
      expect(validateDraft(const Draft().withType(ReportType.patrol)), '');
    });
  });

  group('withType', () {
    test('switching to patrol drops the photos (bug 1)', () {
      final d = const Draft()
          .withType(ReportType.close)
          .withPhotos([_photo])
          .withNote('הערה');
      final p = d.withType(ReportType.patrol);
      expect(p.photos, isEmpty);
      expect(p.note, 'הערה');
    });

    test('photos stay between photo types', () {
      final d = const Draft().withType(ReportType.close).withPhotos([_photo]);
      expect(d.withType(ReportType.incident).photos, hasLength(1));
    });

    test('the alarm resets between close and open (bug 6)', () {
      final d = const Draft()
          .withType(ReportType.close)
          .withAlarm(true)
          .withAlarmMode(AlarmMode.full);
      final o = d.withType(ReportType.open);
      expect(o.alarm, isFalse);
      expect(o.alarmMode, isNull);
    });

    test('the same type changes nothing', () {
      final d = const Draft()
          .withType(ReportType.close)
          .withAlarm(true)
          .withAlarmMode(AlarmMode.full);
      expect(identical(d.withType(ReportType.close), d), isTrue);
    });

    test('turning the alarm off clears the mode', () {
      final d = const Draft()
          .withType(ReportType.close)
          .withAlarm(true)
          .withAlarmMode(AlarmMode.full)
          .withAlarm(false);
      expect(d.alarmMode, isNull);
    });
  });

  test('photoPath starts at 1', () {
    expect(photoPath('abc', 0), 'reportPhotos/abc-1');
  });

  test('the type table matches the spec', () {
    expect(ReportType.values.map((t) => t.value), [
      'close',
      'open',
      'patrol',
      'incident',
      'problem',
    ]);
    expect(ReportType.close.alarm, 'אזעקה נדרכה');
    expect(ReportType.close.alarmModes, isTrue);
    expect(ReportType.open.alarm, 'אזעקה נוטרלה');
    expect(ReportType.open.alarmModes, isFalse);
    expect(ReportType.patrol.photos, isFalse);
    expect(AlarmMode.values.map((m) => m.label), [
      'דריכה מלאה',
      'דרוכה לבית 2',
      'דרוכה לבית 1',
    ]);
  });

  group('itemForReport', () {
    Check check(String itemId) => Check(
      id: itemId,
      shift: '2026-11-04',
      itemId: itemId,
      title: '',
      guardName: '',
      time: DateTime(2026, 11, 4, 22),
    );

    test('waits for the template and the checks', () {
      expect(itemForReport(null, [], {}, ReportType.close), isNull);
      expect(
        itemForReport(defaultTemplate, null, {}, ReportType.close),
        isNull,
      );
    });

    test('the first item of the type that is not done or pending', () {
      expect(
        itemForReport(defaultTemplate, [], {}, ReportType.patrol)?.id,
        'patrol',
      );
      expect(
        itemForReport(defaultTemplate, [check('close')], {}, ReportType.close),
        isNull,
      );
      expect(
        itemForReport(defaultTemplate, [], {'open'}, ReportType.open),
        isNull,
      );
      expect(
        itemForReport(defaultTemplate, [], {}, ReportType.incident),
        isNull,
      );
    });
  });
}
