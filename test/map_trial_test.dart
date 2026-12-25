import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/theme/app_theme.dart';
import 'package:guards_security_system/features/map/map_coords.dart';
import 'package:guards_security_system/features/map/map_trial_screen.dart';

void main() {
  group('המרת קואורדינטות', () {
    test('הלוך ושוב מחזיר את אותו פיקסל, גם בקצה של ה-Rules', () {
      for (final p in const [XY(0, 0), XY(733, 410), XY(10000, 10000)]) {
        final back = latLngToXY(xyToLatLng(p, 10000), 10000, 10000);
        expect(back.x, p.x);
        expect(back.y, p.y);
      }
    });

    test('כל פיקסל מותר נשאר בטווח של LatLng', () {
      final corner = xyToLatLng(const XY(10000, 0), 10000);
      expect(corner.latitude, lessThanOrEqualTo(90));
      expect(corner.longitude, lessThanOrEqualTo(180));
    });

    test('יציאה מהתמונה נחתכת לגבולות', () {
      final clipped = latLngToXY(
        xyToLatLng(const XY(-50, 1300), 1200),
        1600,
        1200,
      );
      expect(clipped.x, 0);
      expect(clipped.y, 1200);
    });
  });

  test('insidePolygon', () {
    const poly = [XY(0, 0), XY(10, 0), XY(10, 10), XY(0, 10)];
    expect(insidePolygon(const XY(5, 5), poly), isTrue);
    expect(insidePolygon(const XY(15, 5), poly), isFalse);
  });

  test('snapZoom מעגל למטה לכפולות של 0.25', () {
    expect(snapZoom(6.6), 6.5);
    expect(snapZoom(6.25), 6.25);
  });

  group('מסך הניסיון', () {
    Future<void> pumpScreen(WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: darkTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: MapTrialScreen()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    String position(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('pin-position'))).data!;

    // צעדים קטנים, כמו אצבע אמיתית. עם drag ו-touchSlop 0 הבדיקה עברה בזמן
    // שבטלפון המפה זזה במקום הסיכה: ה-recognizers של המפה ניצחו על המגע.
    Future<void> fingerDrag(WidgetTester tester, Offset by) async {
      final pin = find.byKey(const Key('trial-pin'));
      final gesture = await tester.startGesture(tester.getCenter(pin));
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(by / 20);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('גרירת הסיכה מזיזה את הסיכה ולא את המפה', (tester) async {
      await pumpScreen(tester);
      final pin = find.byKey(const Key('trial-pin'));
      final before = position(tester);
      final start = tester.getCenter(pin);

      await fingerDrag(tester, const Offset(40, 30));

      final moved = tester.getCenter(pin) - start;
      expect(moved.dx, closeTo(40, 1));
      expect(moved.dy, closeTo(30, 1));
      expect(before, 'x 1554, y 1506');
      // הפוליגון ברוחב 639 נכנס ב-327 פיקסלים, כלומר זום -1 אחרי ה-snap.
      // פיקסל מסך הוא 2 פיקסלי תמונה. אם גם המפה הייתה זזה, המספרים היו אחרים.
      expect(position(tester), 'x 1634, y 1566');
    });

    testWidgets('גרירה מחוץ לפוליגון מציגה אזהרה', (tester) async {
      await pumpScreen(tester);
      expect(find.textContaining('מחוץ למערך'), findsNothing);

      await fingerDrag(tester, const Offset(170, 0));

      expect(find.textContaining('מחוץ למערך'), findsOneWidget);
    });

    // נמצא בטלפון: הפריים הראשון שם בלי גודל ("Width is zero"), ראו את המלכודת
    // בסעיף 5.5 במפרט.
    testWidgets('פריים ראשון בלי גודל: המפה עולה, והסיכה נגררת', (
      tester,
    ) async {
      tester.view.physicalSize = Size.zero;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: darkTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: MapTrialScreen()),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(375, 812);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      await fingerDrag(tester, const Offset(40, 30));
      await tester.pump(const Duration(seconds: 1));
      expect(position(tester), 'x 1634, y 1566');
    });

    // נמצא בטלפון: שינוי גודל ואז בנייה מחדש הפילו את ה-assert של flutter_map.
    testWidgets('שינוי גודל המסך ואז לחיצה לא מפילים את המפה', (tester) async {
      await pumpScreen(tester);
      tester.view.physicalSize = const Size(1400, 3000);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(const Offset(300, 900));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('הגעה לקצה הגבולות ואז לחיצה לא מפילות את המפה', (
      tester,
    ) async {
      await pumpScreen(tester);
      for (var i = 0; i < 6; i++) {
        await tester.dragFrom(const Offset(40, 400), const Offset(320, 260));
        await tester.pump(const Duration(seconds: 2));
      }
      await tester.tapAt(const Offset(200, 500));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tapAt(const Offset(220, 520));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('לחיצה במפה מזיזה את הסיכה', (tester) async {
      await pumpScreen(tester);
      final before = position(tester);
      final pinAt = tester.getCenter(find.byKey(const Key('trial-pin')));

      await tester.tapAt(pinAt + const Offset(60, -80));
      await tester.pump(const Duration(milliseconds: 400));

      expect(position(tester), isNot(before));
      final movedTo = tester.getCenter(find.byKey(const Key('trial-pin')));
      expect((movedTo - (pinAt + const Offset(60, -80))).distance, lessThan(2));
    });
  });
}
