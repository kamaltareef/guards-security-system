import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/theme/app_theme.dart';
import 'package:guards_security_system/core/theme/tokens.dart';
import 'package:guards_security_system/main.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => themeMode.value = ThemeMode.system);
    await tester.pumpWidget(const GuardsApp());
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('שש לשוניות, בלי גלישה ברוחב טלפון', (tester) async {
    await pumpApp(tester);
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
    await pumpApp(tester);
    final pin = find.byKey(const Key('trial-pin'));
    await tester.tapAt(tester.getCenter(pin) + const Offset(60, -80));
    await tester.pump(const Duration(milliseconds: 400));
    final position = find.byKey(const Key('pin-position'));
    final moved = tester.widget<Text>(position).data;

    await tester.tap(find.text('דיווח'));
    await tester.pump();
    expect(find.text('דיווח חדש'), findsOneWidget);

    await tester.tap(find.text('מפה'));
    await tester.pump();
    expect(tester.widget<Text>(position).data, moved);
  });

  testWidgets('כפתור המצב מחליף בין בהיר לכהה', (tester) async {
    await pumpApp(tester);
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
