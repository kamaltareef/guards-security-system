import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/format.dart';
import 'package:guards_security_system/core/theme/app_theme.dart';
import 'package:guards_security_system/core/theme/tokens.dart';
import 'package:guards_security_system/core/widgets/app_input.dart';
import 'package:guards_security_system/core/widgets/app_logo.dart';
import 'package:guards_security_system/core/widgets/app_sheet.dart';
import 'package:guards_security_system/core/widgets/brand_mark.dart';
import 'package:guards_security_system/core/widgets/confirm_dialog.dart';
import 'package:guards_security_system/core/widgets/controls.dart';
import 'package:guards_security_system/core/widgets/icons.dart';
import 'package:guards_security_system/core/widgets/photo_viewer.dart';
import 'package:guards_security_system/core/widgets/pin.dart';
import 'package:guards_security_system/core/widgets/toast.dart';
import 'package:image/image.dart' as img;

// בדיקות יחידה לקומפוננטות הבסיס (`lib/core`), כל אחת לבדה.

/// הקומפוננטה בתוך ה-Theme של האפליקציה, RTL, עם ה-Toaster.
Future<void> _pump(WidgetTester tester, Widget child, {bool dark = false}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: dark ? darkTheme : lightTheme,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: Toaster(child: child!),
        ),
        home: Scaffold(body: Center(child: child)),
      ),
    );

BoxDecoration _decoration(WidgetTester tester, Finder inside) =>
    tester
            .widget<Container>(
              find.ancestor(of: inside, matching: find.byType(Container)).first,
            )
            .decoration!
        as BoxDecoration;

double _opacity(WidgetTester tester, Finder inside) => tester
    .widget<Opacity>(
      find.ancestor(of: inside, matching: find.byType(Opacity)).first,
    )
    .opacity;

/// הכפתור שהטקסט בתוכו: ה-`InkWell` של `Tappable` מכסה את הטקסט.
Finder _button(String text) =>
    find.ancestor(of: find.text(text), matching: find.byType(Tappable)).first;

final Uint8List _png = img.encodePng(img.Image(width: 4, height: 4));

void main() {
  group('Tappable', () {
    testWidgets('a tap calls onTap through an InkWell', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        Tappable(
          onTap: () => taps++,
          radius: 8,
          child: const SizedBox(width: 80, height: 40),
        ),
      );
      await tester.tap(find.byType(Tappable));
      expect(taps, 1);
      final ink = tester.widget<InkWell>(find.byType(InkWell));
      expect(
        ink.customBorder,
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      );
      // ה-InkWell מכסה בדיוק את הילד.
      expect(
        tester.getSize(find.byType(InkWell)),
        tester.getSize(find.byType(Tappable)),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('circle uses a round ink, and null onTap is inert', (
      tester,
    ) async {
      await _pump(
        tester,
        const Tappable.circle(
          onTap: null,
          child: SizedBox(width: 44, height: 44),
        ),
      );
      final ink = tester.widget<InkWell>(find.byType(InkWell));
      expect(ink.customBorder, const CircleBorder());
      expect(ink.onTap, isNull);
      await tester.tap(find.byType(Tappable));
      expect(tester.takeException(), isNull);
    });
  });

  group('buttons', () {
    testWidgets('PrimaryButton: signal colour, full width, tap', (
      tester,
    ) async {
      var taps = 0;
      await _pump(
        tester,
        PrimaryButton(text: 'שליחה', onPressed: () => taps++),
      );
      await tester.tap(_button('שליחה'));
      expect(taps, 1);
      expect(_decoration(tester, find.text('שליחה')).color, AppTokens.signal);
      expect(_opacity(tester, find.text('שליחה')), 1);
      expect(tester.getSize(find.byType(PrimaryButton)).width, 800);
      expect(
        tester.getSemantics(find.byType(PrimaryButton)),
        isSemantics(isButton: true, isEnabled: true, hasEnabledState: true),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('a disabled button is faded and does nothing', (tester) async {
      await _pump(tester, const PrimaryButton(text: 'שליחה'));
      expect(_opacity(tester, find.text('שליחה')), 0.45);
      await tester.tap(_button('שליחה'));
      expect(tester.takeException(), isNull);
      expect(
        tester.getSemantics(find.byType(PrimaryButton)),
        isSemantics(isButton: true, isEnabled: false, hasEnabledState: true),
      );
    });

    testWidgets('SecondaryButton: ink colour, or danger', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SecondaryButton(text: 'ביטול', onPressed: () => taps++),
            SecondaryButton(text: 'מחיקה', danger: true, onPressed: () {}),
          ],
        ),
      );
      expect(
        tester.widget<Text>(find.text('ביטול')).style!.color,
        AppTokens.light.ink,
      );
      expect(
        tester.widget<Text>(find.text('מחיקה')).style!.color,
        AppTokens.danger,
      );
      expect(
        _decoration(tester, find.text('ביטול')).color,
        AppTokens.light.surface,
      );
      await tester.tap(_button('ביטול'));
      expect(taps, 1);
      await tester.pumpAndSettle();
    });

    testWidgets('GhostButton, and the icon form with its label', (
      tester,
    ) async {
      var taps = 0;
      await _pump(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GhostButton(onPressed: () => taps++, child: const Text('יציאה')),
            const GhostButton.icon(
              onPressed: null,
              label: 'מצב כהה',
              child: SizedBox(width: 18, height: 18),
            ),
          ],
        ),
      );
      await tester.tap(_button('יציאה'));
      expect(taps, 1);
      expect(find.bySemanticsLabel('מצב כהה'), findsOneWidget);
      // מושבת: 0.4.
      expect(
        tester.widgetList<Opacity>(find.byType(Opacity)).map((o) => o.opacity),
        [1, 0.4],
      );
      await tester.pumpAndSettle();
    });
  });

  group('AppChip', () {
    testWidgets('selected swaps the colours', (tester) async {
      await _pump(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppChip(text: 'נבחר', selected: true),
            AppChip(text: 'רגיל', selected: false),
          ],
        ),
      );
      const t = AppTokens.light;
      expect(_decoration(tester, find.text('נבחר')).color, t.ink);
      expect(tester.widget<Text>(find.text('נבחר')).style!.color, t.surface);
      expect(_decoration(tester, find.text('רגיל')).color, t.surface);
      expect(tester.widget<Text>(find.text('רגיל')).style!.color, t.ink);
    });

    testWidgets('dots, count, small size and tap', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        AppChip(
          text: 'מצלמות',
          selected: false,
          small: true,
          count: 7,
          dotColor: Colors.red,
          dots: const [(color: Colors.blue, fill: Colors.white)],
          onPressed: () => taps++,
        ),
      );
      expect(find.text('7'), findsOneWidget);
      expect(tester.widget<Text>(find.text('מצלמות')).style!.fontSize, 13);
      final dots = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(AppChip),
              matching: find.byType(Container),
            ),
          )
          .where((c) => c.constraints?.maxWidth == 10)
          .map((c) => c.decoration! as BoxDecoration)
          .toList();
      expect(dots.map((d) => d.color), [Colors.red, Colors.white]);
      // נקודה עם מילוי מקבלת טבעת בצבע השכבה.
      expect(dots[0].border, isNull);
      expect((dots[1].border! as Border).top.color, Colors.blue);
      await tester.tap(find.byType(AppChip));
      expect(taps, 1);
      await tester.pumpAndSettle();
    });
  });

  testWidgets('AppTag: the three kinds', (tester) async {
    await _pump(
      tester,
      const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTag('רגיל'),
          AppTag('פעיל', kind: TagKind.ok),
          AppTag('מושבת', kind: TagKind.off),
        ],
      ),
    );
    const t = AppTokens.light;
    Color? fg(String s) => tester.widget<Text>(find.text(s)).style!.color;
    expect(
      (_decoration(tester, find.text('רגיל')).color, fg('רגיל')),
      (t.surface2, t.muted),
    );
    expect(
      (_decoration(tester, find.text('פעיל')).color, fg('פעיל')),
      (t.tagOkBg, AppTokens.ok),
    );
    expect(
      (_decoration(tester, find.text('מושבת')).color, fg('מושבת')),
      (t.tagOffBg, AppTokens.danger),
    );
  });

  group('toast', () {
    testWidgets('shows, and hides after 2.2 seconds', (tester) async {
      await _pump(tester, const SizedBox());
      expect(find.byKey(const Key('toast')), findsNothing);
      toast('נשמר');
      await tester.pump();
      expect(find.text('נשמר'), findsOneWidget);
      await tester.pump(toastDuration - const Duration(milliseconds: 1));
      expect(find.text('נשמר'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(const Key('toast')), findsNothing);
    });

    testWidgets('a new toast replaces the old one and restarts the clock', (
      tester,
    ) async {
      await _pump(tester, const SizedBox());
      toast('ראשון');
      await tester.pump(const Duration(seconds: 2));
      toast('שני');
      await tester.pump();
      expect(find.text('ראשון'), findsNothing);
      expect(find.text('שני'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('שני'), findsOneWidget);
      // אותו טקסט פעמיים מוצג שוב.
      toast('שני');
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('שני'), findsOneWidget);
      await tester.pump(toastDuration);
      expect(find.text('שני'), findsNothing);
    });

    testWidgets('does not block taps, and a pending timer is cancelled', (
      tester,
    ) async {
      var taps = 0;
      await _pump(
        tester,
        PrimaryButton(text: 'כפתור', onPressed: () => taps++),
      );
      toast('הודעה');
      await tester.pump();
      expect(
        find.ancestor(
          of: find.byKey(const Key('toast')),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
      await tester.tap(_button('כפתור'));
      expect(taps, 1);
      // סגירת המסך באמצע: בלי טיימר תלוי ובלי setState אחרי dispose.
      await tester.pumpWidget(const SizedBox());
      toast('אחרי הסגירה');
      await tester.pump(toastDuration);
      expect(tester.takeException(), isNull);
    });
  });

  group('AppInput', () {
    testWidgets('typing reports the text, and the length is enforced', (
      tester,
    ) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      final seen = <String>[];
      await _pump(
        tester,
        AppInput(controller: c, maxLength: 5, onChanged: seen.add, hint: 'שם'),
      );
      expect(find.text('שם'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'abcdefgh');
      expect(c.text, 'abcde');
      expect(seen.last, 'abcde');
      final field = tester.widget<TextField>(find.byType(TextField));
      expect((field.minLines, field.maxLines), (1, 1));
      expect(field.autocorrect, isFalse);
    });

    testWidgets('digits are left to right, multiline grows, label', (
      tester,
    ) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await _pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppInput(
              controller: c,
              maxLength: 10,
              onChanged: (_) {},
              digits: true,
              label: 'טלפון',
              keyboardType: TextInputType.phone,
            ),
            AppInput(
              controller: c,
              maxLength: 100,
              onChanged: (_) {},
              multiline: true,
              enabled: false,
            ),
          ],
        ),
      );
      final fields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      expect(
        Directionality.of(tester.element(find.byType(TextField).first)),
        TextDirection.ltr,
      );
      expect(
        Directionality.of(tester.element(find.byType(TextField).last)),
        TextDirection.rtl,
      );
      expect(fields[0].textAlign, TextAlign.right);
      expect(fields[0].keyboardType, TextInputType.phone);
      expect((fields[1].minLines, fields[1].maxLines), (3, 6));
      expect(fields[1].enabled, isFalse);
      expect(find.bySemanticsLabel('טלפון'), findsOneWidget);
    });
  });

  group('AppPin', () {
    testWidgets('sizes of the four forms', (tester) async {
      await _pump(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppPin(key: Key('map'), color: Colors.red, icon: 'gate'),
            AppPin.plain(key: Key('plain'), color: Colors.red),
            AppPin.entry(key: Key('entry'), color: Colors.red),
            AppPin.card(key: Key('card'), color: Colors.red, icon: 'cam'),
          ],
        ),
      );
      Size size(String k) => tester.getSize(find.byKey(Key(k)));
      expect(size('map'), const Size.square(30));
      expect(size('plain'), const Size.square(30));
      expect(size('entry'), const Size.square(34));
      expect(size('card'), const Size.square(40));
      // אייקון רק איפה שביקשו, בגודל של הצורה.
      final icons = tester
          .widgetList<SvgPicture>(find.byType(SvgPicture))
          .map((s) => s.width);
      expect(icons, [16, 20]);
    });

    testWidgets('an unknown icon and a filled pin have no icon', (
      tester,
    ) async {
      await _pump(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppPin(color: Colors.red, icon: 'no-such-icon'),
            AppPin(color: Colors.red, icon: 'gate', fill: Colors.white),
          ],
        ),
      );
      expect(find.byType(SvgPicture), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('selected adds the ring, faint halves the opacity', (
      tester,
    ) async {
      await _pump(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppPin(key: Key('sel'), color: Colors.red, selected: true),
            AppPin(key: Key('faint'), color: Colors.red, faint: true),
          ],
        ),
      );
      // 30 + 2 × (ריווח 5 + מסגרת 3).
      expect(
        tester.getSize(find.byKey(const Key('sel'))),
        const Size.square(46),
      );
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byKey(const Key('faint')),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        0.5,
      );
    });
  });

  group('icons', () {
    testWidgets('every pin icon is a valid SVG', (tester) async {
      await _pump(
        tester,
        Wrap(
          children: [
            for (final name in pinIcons.keys)
              AppPin(color: Colors.blue, icon: name),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SvgPicture), findsNWidgets(pinIcons.length));
      for (final svg in pinIcons.values) {
        expect(svg, startsWith('<svg viewBox="0 0 16 16"'));
        expect(svg, endsWith('</svg>'));
      }
    });

    testWidgets('every shell icon draws at the requested size', (tester) async {
      const all = [
        ShellIcons.map,
        ShellIcons.report,
        ShellIcons.log,
        ShellIcons.checklist,
        ShellIcons.records,
        ShellIcons.users,
        ShellIcons.sun,
        ShellIcons.moon,
        ShellIcons.camera,
        ShellIcons.gallery,
      ];
      await _pump(
        tester,
        Wrap(
          children: [
            for (final paths in all)
              LineIcon(paths, size: 22, color: Colors.black),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(LineIcon).first),
        const Size.square(22),
      );
      expect(find.byType(LineIcon), findsNWidgets(all.length));
    });
  });

  group('showAppSheet', () {
    testWidgets('opens with the content and returns the result', (
      tester,
    ) async {
      String? result;
      await _pump(
        tester,
        Builder(
          builder: (context) => PrimaryButton(
            text: 'פתיחה',
            onPressed: () async {
              result = await showAppSheet<String>(
                context,
                (context) => SecondaryButton(
                  text: 'בחירה',
                  onPressed: () => Navigator.of(context).pop('נבחר'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(_button('פתיחה'));
      await tester.pumpAndSettle();
      expect(find.text('בחירה'), findsOneWidget);
      // הגיליון RTL ולא גבוה מ-82% מהמסך.
      expect(
        Directionality.of(tester.element(find.text('בחירה'))),
        TextDirection.rtl,
      );
      expect(
        tester.getSize(find.byType(BottomSheet)).height,
        lessThanOrEqualTo(600 * 0.82),
      );
      await tester.tap(_button('בחירה'));
      await tester.pumpAndSettle();
      expect(result, 'נבחר');
      expect(find.text('בחירה'), findsNothing);
    });

    testWidgets('a tap outside closes it with null', (tester) async {
      Object? result = 'unset';
      await _pump(
        tester,
        Builder(
          builder: (context) => PrimaryButton(
            text: 'פתיחה',
            onPressed: () async {
              result = await showAppSheet<String>(
                context,
                (_) => const Text('תוכן'),
              );
            },
          ),
        ),
      );
      await tester.tap(_button('פתיחה'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(400, 20));
      await tester.pumpAndSettle();
      expect(find.text('תוכן'), findsNothing);
      expect(result, isNull);
    });
  });

  group('showConfirmDialog', () {
    Future<List<bool>> open(WidgetTester tester, {bool danger = false}) async {
      final results = <bool>[];
      await _pump(
        tester,
        Builder(
          builder: (context) => PrimaryButton(
            text: 'פתיחה',
            onPressed: () async {
              results.add(
                await showConfirmDialog(
                  context,
                  text: 'למחוק את הנקודה?',
                  confirm: 'מחיקה',
                  danger: danger,
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(_button('פתיחה'));
      await tester.pumpAndSettle();
      return results;
    }

    testWidgets('confirm returns true', (tester) async {
      final results = await open(tester, danger: true);
      expect(find.text('למחוק את הנקודה?'), findsOneWidget);
      expect(find.text('ביטול'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('מחיקה')).style!.color,
        AppTokens.danger,
      );
      await tester.tap(find.byKey(const Key('confirm-ok')));
      await tester.pumpAndSettle();
      expect(results, [true]);
      expect(find.byKey(const Key('confirm-text')), findsNothing);
    });

    testWidgets('cancel returns false', (tester) async {
      final results = await open(tester);
      expect(
        tester.widget<Text>(find.text('מחיקה')).style!.color,
        AppTokens.light.ink,
      );
      await tester.tap(find.byKey(const Key('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(results, [false]);
    });

    testWidgets('a tap outside counts as cancel', (tester) async {
      final results = await open(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(results, [false]);
    });
  });

  group('PhotoViewer', () {
    testWidgets('opens over the screen, and any tap closes only it', (
      tester,
    ) async {
      await _pump(
        tester,
        Builder(
          builder: (context) => PrimaryButton(
            text: 'הגדלה',
            onPressed: () => showPhotoViewer(context, _png),
          ),
        ),
      );
      await tester.tap(_button('הגדלה'));
      await tester.pump();
      expect(find.byKey(const Key('photo-viewer')), findsOneWidget);
      expect(find.bySemanticsLabel('תמונה מוגדלת'), findsOneWidget);
      // המסך שמתחת נשאר.
      expect(find.text('הגדלה', skipOffstage: false), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(find.byKey(const Key('photo-viewer')), findsNothing);
      expect(find.text('הגדלה'), findsOneWidget);
    });

    testWidgets('bytes that are not an image do not crash the app', (
      tester,
    ) async {
      await _pump(
        tester,
        Builder(
          builder: (context) => PrimaryButton(
            text: 'הגדלה',
            onPressed: () =>
                showPhotoViewer(context, Uint8List.fromList([1, 2, 3])),
          ),
        ),
      );
      await tester.tap(_button('הגדלה'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // שגיאת הפענוח מדווחת, והמסך עדיין נסגר בלחיצה.
      tester.takeException();
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(find.byKey(const Key('photo-viewer')), findsNothing);
    });
  });

  testWidgets('BrandMark: two sizes with rounded corners', (tester) async {
    await _pump(
      tester,
      const Row(
        mainAxisSize: MainAxisSize.min,
        children: [BrandMark(), BrandMark.large()],
      ),
    );
    expect(tester.getSize(find.byType(BrandMark).first), const Size.square(34));
    expect(tester.getSize(find.byType(BrandMark).last), const Size.square(56));
    final clips = tester
        .widgetList<ClipRRect>(
          find.descendant(
            of: find.byType(BrandMark),
            matching: find.byType(ClipRRect),
          ),
        )
        .map((c) => c.borderRadius);
    expect(clips, [BorderRadius.circular(8), BorderRadius.circular(12)]);
    expect(tester.takeException(), isNull);
  });

  group('AppLogoPainter', () {
    Future<Color Function(int x, int y)> render(
      WidgetTester tester,
      AppLogoPainter painter,
    ) async {
      final pixels = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), const Size.square(100));
        final image = await recorder.endRecording().toImage(100, 100);
        final data = await image.toByteData();
        image.dispose();
        return data!;
      });
      return (x, y) {
        final i = (y * 100 + x) * 4;
        return Color.fromARGB(
          pixels!.getUint8(i + 3),
          pixels.getUint8(i),
          pixels.getUint8(i + 1),
          pixels.getUint8(i + 2),
        );
      };
    }

    testWidgets('background, rounded corners and the keyhole', (tester) async {
      final at = await render(tester, const AppLogoPainter());
      expect(at(50, 5), AppLogoPainter.logoBackground);
      expect(at(1, 1).a, 0); // פינה מעוגלת
      expect(at(50, 42), AppTokens.signal); // חור המנעול
      expect(at(50, 55), AppTokens.signal);
      expect(at(50, 70), AppLogoPainter.logoBackground); // בתוך המגן
    });

    testWidgets('without a background only the shapes are drawn', (
      tester,
    ) async {
      final at = await render(tester, const AppLogoPainter(background: null));
      expect(at(50, 5).a, 0);
      expect(at(50, 70).a, 0);
      expect(at(50, 42), AppTokens.signal);
    });

    test('repaints only when something changed', () {
      const a = AppLogoPainter();
      expect(a.shouldRepaint(const AppLogoPainter()), isFalse);
      expect(a.shouldRepaint(const AppLogoPainter(radius: 0)), isTrue);
      expect(a.shouldRepaint(const AppLogoPainter(background: null)), isTrue);
      // המגן סגור וסימטרי סביב x = 50.
      final bounds = AppLogoPainter.shield().getBounds();
      expect(bounds.center.dx, 50);
      expect((bounds.left, bounds.right), (22, 78));
    });
  });

  group('theme', () {
    testWidgets('context.tokens follows the theme', (tester) async {
      late AppTokens tokens;
      final probe = Builder(
        builder: (context) {
          tokens = context.tokens;
          return const SizedBox();
        },
      );
      await _pump(tester, probe);
      expect(tokens, same(AppTokens.light));
      await _pump(tester, probe, dark: true);
      await tester.pumpAndSettle();
      expect(tokens, same(AppTokens.dark));
    });

    test('the two themes carry their tokens', () {
      expect(lightTheme.extension<AppTokens>(), same(AppTokens.light));
      expect(darkTheme.extension<AppTokens>(), same(AppTokens.dark));
      expect(lightTheme.brightness, Brightness.light);
      expect(darkTheme.brightness, Brightness.dark);
      expect(lightTheme.scaffoldBackgroundColor, AppTokens.light.bg);
      expect(lightTheme.colorScheme.error, AppTokens.danger);
      // הדיו כבוי ב-Theme; `Tappable` קובע אותו בעצמו.
      expect(lightTheme.splashFactory, NoSplash.splashFactory);
    });

    test('tokens switch at the middle of a theme change', () {
      const a = AppTokens.light;
      const b = AppTokens.dark;
      expect(a.lerp(b, 0.2), same(a));
      expect(a.lerp(b, 0.5), same(b));
      expect(a.lerp(null, 0.9), same(a));
      expect(a.copyWith(), same(a));
    });
  });

  group('format', () {
    test('initials: up to two words, by whole characters', () {
      expect(initials('דנה כהן'), 'דכ');
      expect(initials('  דנה   כהן  לוי '), 'דכ');
      expect(initials('דנה'), 'ד');
      expect(initials(''), '');
      expect(initials('   '), '');
      // תו מחוץ ל-BMP לא נחתך באמצע.
      expect(initials('😀x y'), '😀y');
    });

    test('ltr wraps with isolates', () {
      expect(ltr('050-1234567'), '\u2066050-1234567\u2069');
    });
  });
}
