import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/theme/tokens.dart';

import 'app_harness.dart';

const officer = '000000018';

void main() {
  testWidgets('שש לשוניות, בלי גלישה ברוחב טלפון', (tester) async {
    await pumpApp(tester, idNumber: officer);
    for (final label in const [
      'מפה',
      'דיווח',
      'יומן משמרת',
      "צ'ק ליסט",
      'שכבות',
      'שומרים',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    // RTL: הלשונית הראשונה מימין, ממורכזת בתא שלה.
    expect(tester.getCenter(find.text('מפה')).dx, closeTo(375 - 375 / 12, 1));
    expect(tester.getCenter(find.text('דיווח')).dx, closeTo(375 - 375 / 4, 1));
  });

  testWidgets('מעבר לשונית שומר את מצב המפה', (tester) async {
    await pumpApp(tester, idNumber: officer);
    await tester.tap(find.byKey(const Key('area-chip-b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('all-chip')));
    await tester.pumpAndSettle();
    expect(find.text('רשימה · 9'), findsOneWidget);

    await tester.tap(find.text('דיווח'));
    await tester.pump();
    expect(find.text('דיווח חדש'), findsOneWidget);

    await tester.tap(find.text('מפה'));
    await tester.pump();
    expect(find.text('רשימה · 9'), findsOneWidget);
  });

  testWidgets('כפתור המצב מחליף בין בהיר לכהה', (tester) async {
    await pumpApp(tester, idNumber: officer);
    final toggle = find.byKey(const Key('theme-toggle'));
    Color background() =>
        Theme.of(tester.element(toggle)).extension<AppTokens>()!.bg;

    final first = background();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(background(), isNot(first));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(background(), first);
  });

  test('צבעי הטוקנים זהים למפרט', () {
    expect(AppTokens.light.bg, const Color(0xFFE9EDF0));
    expect(AppTokens.dark.bg, const Color(0xFF0E171F));
    expect(AppTokens.signal, const Color(0xFFF2B705));
  });
}
