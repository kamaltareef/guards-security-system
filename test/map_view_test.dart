import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/theme/app_theme.dart';
import 'package:guards_security_system/core/theme/tokens.dart';
import 'package:guards_security_system/core/widgets/controls.dart';
import 'package:guards_security_system/features/map/map_camera.dart';
import 'package:guards_security_system/features/map/map_view.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/map/models.dart';
import 'package:guards_security_system/features/map/sub_chips.dart';

import 'real_font.dart';

void main() {
  useRealFont();

  Future<void> pumpMap(
    WidgetTester tester, {
    Size size = const Size(375, 812),
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? darkTheme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: MapView(
              data: mockMapData,
              image: AssetImage(mockMapData.site.image),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  int pinCount() => find
      .byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('pin-'),
      )
      .evaluate()
      .length;

  // הצ'יפים בשורה שגוללת לרוחב, ולכן קודם מביאים אותם למסך.
  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  bool chipSelected(WidgetTester tester, String key) =>
      tester.widget<AppChip>(find.byKey(Key(key))).selected;

  Future<void> openArea(WidgetTester tester, String id) async {
    await tester.ensureVisible(find.byKey(Key('area-chip-$id')));
    await tapKey(tester, 'area-chip-$id');
  }

  testWidgets('כל האתר: צ\'יפים של מערכים עם מספר נקודות, בלי סיכות', (
    tester,
  ) async {
    await pumpMap(tester);
    expect(find.text('כל האתר'), findsOneWidget);
    expect(find.text('לחצו על מבנה במפה או בחרו מערך'), findsOneWidget);
    expect(find.text('מבנה 1'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(pinCount(), 0);
  });

  for (final light in [true, false]) {
    testWidgets(
      'המפה בכרטיס עם פינות מעוגלות ושוליים (${light ? 'בהיר' : 'כהה'})',
      (tester) async {
        await pumpMap(tester, theme: light ? lightTheme : darkTheme);
        final card = find.byKey(const Key('map-card'));
        final clip = tester.widget<ClipRRect>(
          find.descendant(of: card, matching: find.byType(ClipRRect)).first,
        );
        expect(clip.borderRadius, BorderRadius.circular(16));
        // המפה עצמה בתוך הכרטיס, 12 מהצדדים ומלמטה.
        final map = tester.getRect(find.byType(FlutterMap));
        expect(map.left, 12);
        expect(map.right, 375 - 12);
        expect(map.bottom, 812 - 12);
        // מסביב לכרטיס אותו רקע כמו הסרגל, כך שאין מלבן נוסף סביבו.
        final theme = light ? lightTheme : darkTheme;
        final bg = tester.widget<ColoredBox>(
          find.byKey(const Key('map-card-bg')),
        );
        expect(bg.color, theme.extension<AppTokens>()!.surface);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('לחיצה על מבנה במפה פותחת את המערך', (tester) async {
    await pumpMap(tester);
    // מרכז ה-focus נמצא בתוך מבנה 1.
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    // flutter_map מחכה ללחיצה כפולה לפני שהוא מדווח על לחיצה.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    // בכניסה אף שכבה לא נבחרת: רק הפוליגון.
    expect(find.text('בחרו שכבה כדי להציג אותה על המפה'), findsOneWidget);
    expect(pinCount(), 0);
    await tapKey(tester, 'all-chip');
    expect(find.text('רשימה · 9'), findsOneWidget);
    expect(pinCount(), 9);
  });

  testWidgets('שכבות: הסתרה, בחירה מחדש, ו"הכול"', (tester) async {
    await pumpMap(tester);
    await openArea(tester, 'b1');
    await tapKey(tester, 'all-chip');
    expect(pinCount(), 9);

    await tapKey(tester, 'layer-chip-equip');
    expect(pinCount(), 6);
    expect(find.text('רשימה · 6'), findsOneWidget);

    // תת-שכבה מוסתרת, ואז בחירה מחדש של השכבה מציגה אותה שלמה.
    await tapKey(tester, 'layer-chip-equip');
    await tester.tap(find.text('ארונות אדומים'));
    await tester.pumpAndSettle();
    expect(pinCount(), 7);
    await tapKey(tester, 'layer-chip-equip');
    await tapKey(tester, 'layer-chip-equip');
    expect(pinCount(), 9);

    // "הכול" כשהכול בחור: מבטל את כל השכבות ומאפס הסתרות.
    await tester.tap(find.text('ארונות אדומים'));
    await tester.pumpAndSettle();
    expect(pinCount(), 7);
    expect(chipSelected(tester, 'all-chip'), isTrue);
    await tapKey(tester, 'all-chip');
    expect(pinCount(), 0);
    await tapKey(tester, 'all-chip');
    expect(pinCount(), 9);
  });

  testWidgets('"הכול" משפיע רק על השכבות שבמערך', (tester) async {
    await pumpMap(tester);
    await openArea(tester, 'b1');
    await tapKey(tester, 'layer-chip-smoke');
    await tapKey(tester, 'back-to-site');
    await openArea(tester, 'chill');
    // השכבה שנבחרה במבנה 1 נשמרת, גם כש"הכול" מבטל את שכבות המערך.
    await tapKey(tester, 'all-chip');
    await tapKey(tester, 'all-chip');
    await tapKey(tester, 'back-to-site');
    await openArea(tester, 'b1');
    expect(chipSelected(tester, 'layer-chip-smoke'), isTrue);
    expect(chipSelected(tester, 'all-chip'), isFalse);
  });

  testWidgets('בלי שכבות נבחרות מוצגת הודעה', (tester) async {
    await pumpMap(tester);
    await openArea(tester, 'chill');
    await tapKey(tester, 'all-chip');
    await tapKey(tester, 'layer-chip-alarm');
    expect(find.text('בחרו שכבה כדי להציג אותה על המפה'), findsOneWidget);
    expect(find.byKey(const Key('list-button')), findsNothing);
  });

  testWidgets('רשימה ← כרטיס נקודה', (tester) async {
    await pumpMap(tester);
    await openArea(tester, 'b1');
    await tapKey(tester, 'all-chip');
    await tapKey(tester, 'list-button');
    expect(
      find.text('9 נקודות בשכבות שנבחרו. לחיצה מראה את הנקודה במפה.'),
      findsOneWidget,
    );
    await tester.tap(find.text('גלגלון 1-א'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('point-card')), findsOneWidget);
    expect(find.text('גלגלון כיבוי אש, מבנה 1'), findsOneWidget);
    expect(find.textContaining('נקודה לדוגמה.'), findsOneWidget);
    expect(find.text('בדיקה אחרונה'), findsOneWidget);
  });

  testWidgets('לחיצה על סיכה פותחת את הכרטיס שלה', (tester) async {
    await pumpMap(tester);
    await openArea(tester, 'b2');
    await tapKey(tester, 'all-chip');
    final pin = find.byKey(Key('pin-${_pointNamed('מצלמה 2-א').id}'));
    await tester.tap(pin);
    await tester.pumpAndSettle();
    expect(find.text('מצלמה 2-א'), findsWidgets);
    expect(find.text('מצלמות ושופרים, מבנה 2'), findsOneWidget);
  });

  testWidgets('מעבר למערך, שטח חיצוני, וחזרה לכל האתר', (tester) async {
    await pumpMap(tester);
    await openArea(tester, 'b1');
    await tapKey(tester, 'all-chip');
    await tapKey(tester, 'area-switch');
    expect(find.text('מעבר למערך'), findsOneWidget);
    expect(find.text('12 נקודות'), findsOneWidget);
    await tester.tap(find.text('שטח חיצוני').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'all-chip');
    expect(find.text('רשימה · 12'), findsOneWidget);
    expect(pinCount(), 12);

    await tapKey(tester, 'back-to-site');
    expect(find.text('כל האתר'), findsOneWidget);
    expect(pinCount(), 0);
  });

  testWidgets('השכבות שנבחרו נשמרות במעבר בין מערכים', (tester) async {
    await pumpMap(tester);
    await openArea(tester, 'b1');
    await tapKey(tester, 'layer-chip-smoke');
    await tapKey(tester, 'back-to-site');
    await openArea(tester, 'b2');
    expect(find.text('רשימה · 1'), findsOneWidget);
  });

  testWidgets('פריים ראשון בלי גודל לא מפיל את המפה', (tester) async {
    await pumpMap(tester, size: Size.zero);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(375, 812);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    await openArea(tester, 'b1');
    await tapKey(tester, 'all-chip');
    expect(tester.takeException(), isNull);
    expect(pinCount(), 9);
  });

  // בקשת המשתמש: לא רואים את רקע המפה מסביב לתמונה, בשום מצב. נמדד בפיקסלי
  // מסך מ-`pixelOrigin`, כמו הציור עצמו. `visibleBounds` מעגל את המרכז כלפי
  // מטה (`floor` ב-`pixelBoundsAtZoom`), וכשגובה המפה אי-זוגי הוא זז בחצי פיקסל.
  void expectInsideImage(MapCamera camera) {
    final site = mockMapData.site;
    final image = imageBounds(site.width, site.height);
    final nw = camera.projectAtZoom(image.northWest) - camera.pixelOrigin;
    final se = camera.projectAtZoom(image.southEast) - camera.pixelOrigin;
    const eps = 0.01;
    expect(nw.dx, lessThanOrEqualTo(eps));
    expect(nw.dy, lessThanOrEqualTo(eps));
    expect(se.dx, greaterThanOrEqualTo(camera.size.width - eps));
    expect(se.dy, greaterThanOrEqualTo(camera.size.height - eps));
  }

  MapCamera cameraOf(WidgetTester tester) =>
      MapCamera.of(tester.element(find.byType(PolygonLayer)));

  testWidgets('גרירה מעבר לקצה: לא רואים מה שמחוץ לתמונה, והמפה חוזרת', (
    tester,
  ) async {
    await pumpMap(tester);
    final map = find.byType(FlutterMap);
    final gesture = await tester.startGesture(tester.getCenter(map));
    for (var i = 0; i < 40; i++) {
      await gesture.moveBy(const Offset(-60, 40));
      await tester.pump(const Duration(milliseconds: 16));
      expectInsideImage(cameraOf(tester));
    }
    final stretched = cameraOf(tester).center;
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expectInsideImage(cameraOf(tester));
    expect(cameraOf(tester).center, isNot(stretched)); // חזרה מההתנגדות
    expect(cameraOf(tester).zoom % 0.25, 0);
  });

  testWidgets('הקטנה עד הסוף: התמונה עדיין מכסה את כל המפה', (tester) async {
    await pumpMap(tester);
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.bySemanticsLabel('הקטנה'));
      await tester.pumpAndSettle();
    }
    expectInsideImage(cameraOf(tester));
    // בגבול הכפתור כבוי: לחיצה נוספת לא משנה כלום.
    final zoom = cameraOf(tester).zoom;
    await tester.tap(find.bySemanticsLabel('הקטנה'));
    await tester.pumpAndSettle();
    expect(cameraOf(tester).zoom, zoom);
  });

  /// כפתור זום ([glyph] הוא `+` או `−`): `null` = כבוי.
  InkWell zoomButton(WidgetTester tester, String glyph) => tester.widget(
    find.ancestor(of: find.text(glyph), matching: find.byType(InkWell)).first,
  );

  /// מערך, "הכול", רשימה, וכרטיס של נקודה: כל החלקים של המסך.
  Future<void> walkThrough(WidgetTester tester) async {
    await openArea(tester, 'b1');
    await tapKey(tester, 'all-chip');
    await tapKey(tester, 'list-button');
    await tester.ensureVisible(find.text('גלגלון 1-א'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('גלגלון 1-א'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('point-card')), findsOneWidget);
  }

  testWidgets('מצב בהיר: כל המסך עולה, וכפתורי הזום נשארים לבנים', (
    tester,
  ) async {
    await pumpMap(tester, theme: lightTheme);
    await walkThrough(tester);
    expect(tester.takeException(), isNull);
    // הכפתורים של Leaflet בלי מצב כהה, באותו צבע בשני המצבים.
    final button = tester.widget<Material>(
      find.ancestor(of: find.text('+'), matching: find.byType(Material)).first,
    );
    expect(button.color, Colors.white);
  });

  testWidgets('מסך צר וגופן כפול: בלי חריגה מהמסך', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpMap(tester, size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await walkThrough(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('סיבוב המסך אחרי זום: עדיין לא רואים מחוץ לתמונה', (
    tester,
  ) async {
    await pumpMap(tester);
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.bySemanticsLabel('הגדלה'));
      await tester.pumpAndSettle();
    }
    tester.view.physicalSize = const Size(812, 375);
    await tester.pump();
    await tester.pumpAndSettle();
    expectInsideImage(cameraOf(tester));

    // הזום הכי רחוק מחושב מחדש לגודל החדש.
    for (var i = 0; i < 8; i++) {
      await tester.tap(find.bySemanticsLabel('הקטנה'));
      await tester.pumpAndSettle();
    }
    expectInsideImage(cameraOf(tester));
    expect(zoomButton(tester, '−').onTap, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('הגדלה עד maxZoom 3: הכפתור כבוי', (tester) async {
    await pumpMap(tester);
    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.bySemanticsLabel('הגדלה'));
      await tester.pumpAndSettle();
    }
    expect(cameraOf(tester).zoom, 3);
    expect(zoomButton(tester, '+').onTap, isNull);
    expect(zoomButton(tester, '−').onTap, isNotNull);
    expectInsideImage(cameraOf(tester));
  });

  test('ארון וגלגלון הם קבוצה אחת עם שני סימונים', () {
    final equip = mockMapData.layer('equip');
    final groups = subGroups(
      equip,
      mockMapData.points.where((p) => p.areaId == 'b1'),
    );
    expect(groups.map((g) => g.name), ['ארונות אדומים', 'עגלות צהובות']);
    expect(groups.first.count, 2);
    final hose = markerOf(equip, 'hose');
    expect(hose.fill, const Color(0xFF111111));
    expect(markerOf(equip, 'cart').icon, 'cart');
  });

  test('toggleHidden מסתיר קבוצה שלמה, ואז מציג אותה', () {
    final subs = mockMapData.layer('equip').subs.take(2).toList();
    final hidden = toggleHidden({}, subs);
    expect(hidden, {'cabinet', 'hose'});
    expect(toggleHidden({'hose'}, subs), isEmpty);
  });
}

MapPoint _pointNamed(String name) =>
    mockMapData.points.firstWhere((p) => p.name == name);
