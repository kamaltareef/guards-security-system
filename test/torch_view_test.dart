import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/theme/tokens.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/features/checklist/checklist_data.dart';
import 'package:guards_security_system/features/torch/torch.dart';

import 'app_harness.dart';
import 'real_font.dart';

// הפנס במסכים (FR-53): הכותרת, דף הסיור, מסך הסריקה, רקע ויציאה.

const _guard = '000000026';
const _officer = '000000018';

final _toggle = find.byKey(const Key('torch-toggle'));

DateTime _night() {
  final now = DateTime.now();
  final day = now.hour < 12 ? now.subtract(const Duration(days: 1)) : now;
  return DateTime(day.year, day.month, day.day, 23);
}

Future<MockBackend> _open(
  WidgetTester tester,
  RecordingTorch torch, {
  String id = _guard,
}) async {
  final at = _night();
  final backend = await pumpApp(
    tester,
    idNumber: id,
    torch: torch,
    clock: () => at,
    overrides: [clockProvider.overrideWithValue(() => at)],
  );
  tester.view.physicalSize = const Size(375, 1400);
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _key(WidgetTester tester, String key) =>
    _tap(tester, find.byKey(Key(key)));

/// עד סוף הניסיונות החוזרים.
Future<void> _wait(WidgetTester tester) async {
  await tester.pump(torchRestoreAt.last);
  await tester.pumpAndSettle();
}

Color? _background(WidgetTester tester) {
  final box = tester.widget<Container>(
    find.descendant(of: _toggle, matching: find.byType(Container)).first,
  );
  return (box.decoration! as BoxDecoration).color;
}

void main() {
  useRealFont();

  for (final (id, tabs) in [
    (_guard, ['מפה', 'דיווח', 'יומן משמרת', "צ'ק ליסט"]),
    (_officer, ['מפה', 'דיווח', 'יומן משמרת', "צ'ק ליסט", 'שכבות', 'שומרים']),
  ]) {
    testWidgets('on and off from every tab ($id)', (tester) async {
      final semantics = tester.ensureSemantics();
      final torch = RecordingTorch();
      await _open(tester, torch, id: id);
      for (final tab in tabs) {
        await _tap(tester, find.text(tab).last);
        expect(find.bySemanticsLabel('הדלקת פנס'), findsOneWidget);
        expect(_background(tester), isNull);
        await _tap(tester, _toggle);
        expect(torch.lit, isTrue, reason: tab);
        expect(find.bySemanticsLabel('כיבוי פנס'), findsOneWidget);
        expect(_background(tester), AppTokens.signal);
        await _tap(tester, _toggle);
        expect(torch.lit, isFalse, reason: tab);
      }
      semantics.dispose();
    });
  }

  testWidgets('stays on between tabs', (tester) async {
    final torch = RecordingTorch();
    await _open(tester, torch);
    await _tap(tester, _toggle);
    await _tap(tester, find.text('יומן משמרת'));
    expect(torch.calls, ['on']);
    expect(_background(tester), AppTokens.signal);
  });

  testWidgets('no torch: no button', (tester) async {
    await _open(tester, RecordingTorch(available: false));
    expect(_toggle, findsNothing);
    expect(find.byKey(const Key('theme-toggle')), findsOneWidget);
  });

  testWidgets('a failed press shows a message', (tester) async {
    final torch = RecordingTorch(failOn: 1);
    await _open(tester, torch);
    await tester.tap(_toggle);
    await tester.pump();
    await tester.pump();
    expect(find.text(torchOnFailed), findsOneWidget);
    expect(_background(tester), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('patrol: off in the camera and back on, start and point', (
    tester,
  ) async {
    final torch = RecordingTorch();
    await _open(tester, torch);
    await _tap(tester, _toggle);
    await _tap(tester, find.text("צ'ק ליסט"));
    await _key(tester, 'act-patrol');
    expect(find.byKey(const Key('scanner')), findsOneWidget);
    expect(torch.lit, isFalse);
    await _key(tester, 'fake-scan-start');
    expect(find.byKey(const Key('patrol-page')), findsOneWidget);
    await _wait(tester);
    expect(torch.calls, ['on', 'off', 'on']);

    await _key(tester, 'patrol-scan');
    expect(find.byKey(const Key('scanner')), findsOneWidget);
    expect(torch.lit, isFalse);
    await _key(tester, 'fake-scan-שער ראשי');
    await _wait(tester);
    expect(torch.lit, isTrue);

    // "סגירה" בלי סריקה.
    await _key(tester, 'patrol-scan');
    expect(torch.lit, isFalse);
    await _key(tester, 'scanner-close');
    await _wait(tester);
    expect(torch.lit, isTrue);

    // אותו כפתור בדף הסיור.
    await _key(tester, 'patrol-torch');
    expect(torch.lit, isFalse);
    torch.calls.clear();
    await _key(tester, 'patrol-scan');
    await _key(tester, 'scanner-close');
    await _wait(tester);
    expect(torch.calls, isEmpty);
  });

  testWidgets('the camera never frees the torch: off, without a message', (
    tester,
  ) async {
    final torch = RecordingTorch();
    await _open(tester, torch);
    await _tap(tester, _toggle);
    await _tap(tester, find.text("צ'ק ליסט"));
    await _key(tester, 'act-patrol');
    torch.failOn = 99;
    await _key(tester, 'scanner-close');
    await _wait(tester);
    await _wait(tester);
    expect(
      torch.calls.where((c) => c == 'on failed'),
      hasLength(torchRestoreAt.length),
    );
    expect(find.text(torchOnFailed), findsNothing);
    expect(_background(tester), isNull);
  });

  testWidgets('S-23: off while registering a sticker, and back on', (
    tester,
  ) async {
    final torch = RecordingTorch();
    await _open(tester, torch, id: _officer);
    await _tap(tester, _toggle);
    await _tap(tester, find.text("צ'ק ליסט"));
    await _key(tester, 'barcode-start');
    await _key(tester, 'code-register');
    // כשכבר יש קוד, הלחיצה השנייה מאשרת.
    if (find.byKey(const Key('scanner')).evaluate().isEmpty) {
      await _key(tester, 'code-register');
    }
    expect(find.byKey(const Key('scanner')), findsOneWidget);
    expect(torch.lit, isFalse);
    await _key(tester, 'fake-scan-unknown');
    expect(find.byKey(const Key('scanner')), findsNothing);
    await _wait(tester);
    expect(torch.calls, ['on', 'off', 'on']);
  });

  testWidgets('background turns it off for good; inactive does not', (
    tester,
  ) async {
    final torch = RecordingTorch();
    await _open(tester, torch);
    await _tap(tester, _toggle);
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(torch.lit, isTrue);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(torch.lit, isFalse);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _wait(tester);
    expect(torch.calls, ['on', 'off']);
    expect(_background(tester), isNull);
  });

  testWidgets('signing out turns it off', (tester) async {
    final torch = RecordingTorch();
    await _open(tester, torch);
    await _tap(tester, _toggle);
    await _key(tester, 'sign-out');
    expect(_toggle, findsNothing);
    expect(torch.calls, ['on', 'off']);
  });

  for (final width in [320.0, 360.0, 375.0]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('the header fits: $width x$scale, offline (FR-53.16)', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final backend = await pumpApp(tester, idNumber: _officer);
        (backend.network as MockNetwork).online = false;
        tester.view.physicalSize = Size(width, 812);
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);

        // הכפתורים בגודל מלא, ואין חפיפה ביניהם.
        final torch = tester.getRect(_toggle);
        final theme = tester.getRect(find.byKey(const Key('theme-toggle')));
        final out = tester.getRect(find.byKey(const Key('sign-out')));
        expect(torch.size, theme.size);
        expect(torch.left, greaterThanOrEqualTo(theme.right + 8));
        expect(theme.left, greaterThanOrEqualTo(out.right + 8));
        expect(out.left, greaterThanOrEqualTo(16));

        // שם האתר: שורה אחת, ולא קטן מ-11.
        final title = find.text('בית האריזה');
        final painted = tester.getRect(title);
        expect(painted.left, greaterThanOrEqualTo(torch.right));
        final natural = tester.renderObject<RenderBox>(title).size.height;
        final size = 17 * scale * painted.height / natural;
        expect(size, greaterThanOrEqualTo(10.9));

        // "אין קליטה" כולו בפנים (FR-53.17).
        final offline = tester.getRect(find.byKey(const Key('header-offline')));
        expect(offline.width, greaterThan(0));
        expect(offline.left, greaterThanOrEqualTo(torch.right));
      });
    }
  }
}
