import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/format.dart';
import 'package:guards_security_system/features/checklist/shift.dart';

// הטבלאות של סעיף 10 בהשלמות, שהורצו על הקוד המקורי.

void main() {
  test('fmtDate, fmtTime, shiftKey', () {
    final rows = [
      (DateTime(2026, 11, 4, 21, 30), '4.11.2026', '21:30', '2026-11-04'),
      (DateTime(2026, 11, 5, 2, 5), '5.11.2026', '02:05', '2026-11-04'),
      (DateTime(2026, 12, 31, 23, 59), '31.12.2026', '23:59', '2026-12-31'),
      (DateTime(2027, 1, 1, 11, 59), '1.1.2027', '11:59', '2026-12-31'),
      (DateTime(2027, 1, 1, 12, 0), '1.1.2027', '12:00', '2027-01-01'),
    ];
    for (final (at, date, time, shift) in rows) {
      expect(fmtDate(at), date);
      expect(fmtTime(at), time);
      expect(shiftKey(at), shift);
    }
  });

  test('shiftDates, nightLabel, weekStart, addNights', () {
    final rows = [
      (
        '2026-11-04',
        '4.11–5.11',
        'ד׳',
        '4.11',
        '2026-11-01',
        '2026-11-05',
        '2026-10-28',
      ),
      (
        '2026-12-31',
        '31.12–1.1',
        'ה׳',
        '31.12',
        '2026-12-27',
        '2027-01-01',
        '2026-12-24',
      ),
      (
        '2026-02-28',
        '28.2–1.3',
        'ש׳',
        '28.2',
        '2026-02-22',
        '2026-03-01',
        '2026-02-21',
      ),
      (
        '2028-02-28',
        '28.2–29.2',
        'ב׳',
        '28.2',
        '2028-02-27',
        '2028-02-29',
        '2028-02-21',
      ),
    ];
    for (final (key, dates, day, date, week, next, back7) in rows) {
      expect(shiftDates(key), dates);
      expect(nightLabel(key), (day: day, date: date));
      expect(weekStart(key), week);
      expect(addNights(key, 1), next);
      expect(addNights(key, -7), back7);
    }
  });

  test('weekNights', () {
    expect(weekNights('2026-11-01'), [
      '2026-11-01',
      '2026-11-02',
      '2026-11-03',
      '2026-11-04',
      '2026-11-05',
      '2026-11-06',
      '2026-11-07',
    ]);
  });

  test('the dash and the geresh are the Hebrew/typographic ones', () {
    expect(shiftDates('2026-11-04').contains('–'), isTrue);
    expect(nightLabel('2026-11-04').day.contains('׳'), isTrue);
    expect(shiftHours.contains('–'), isTrue);
  });

  test('initials', () {
    expect(initials('ישראל ישראלי'), 'יי');
    expect(initials('משה'), 'מ');
    expect(initials('  א  ב  ג '), 'אב');
  });
}
