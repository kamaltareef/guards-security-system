import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/features/admin/point_draft.dart';
import 'package:guards_security_system/features/map/map_coords.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/map/models.dart';
import 'package:guards_security_system/features/patrol/models.dart';

import 'app_harness.dart';

const _officerId = '000000018';

Future<MockBackend> _open(WidgetTester tester) async {
  final backend = await pumpApp(tester, idNumber: _officerId);
  await tester.tap(find.text('שכבות'));
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  // אחרי הקלדה השדה גולל את עצמו למקום, ולכן קודם מחכים לו.
  await tester.pumpAndSettle();
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(Key(k));

Finder _inLayer(String id, Finder f) =>
    find.descendant(of: _key('records-$id'), matching: f);

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

MapPoint _demo(String name) =>
    mockMapData.points.firstWhere((p) => p.name == name);

/// "+ הוספה" בשכבה, בחירת מערך ושם, ו"המשך: סימון במפה".
Future<void> _newPoint(
  WidgetTester tester, {
  String layer = 'gate',
  String area = 'b1',
  String name = 'שער בדיקה',
}) async {
  await _tap(tester, _key('add-$layer'));
  await _tap(tester, _key('form-area-$area'));
  await tester.enterText(_key('point-name'), name);
  await _tap(tester, _key('point-place'));
}

/// אצבע אמיתית: צעדים קטנים, כדי לעבור את סף המגע של המפה.
Future<void> _fingerDrag(WidgetTester tester, Finder f, Offset by) async {
  final gesture = await tester.startGesture(tester.getCenter(f));
  await tester.pump();
  for (var i = 0; i < 20; i++) {
    await gesture.moveBy(by / 20);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

/// לחיצה במפה. flutter_map מחכה לזמן של לחיצה כפולה לפני שהוא מדווח.
Future<void> _tapMap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// ליד אמצע המפה, אבל לא על הסימון (שמתחיל באמצע המערך).
Offset _nearCenter(WidgetTester tester) =>
    tester.getCenter(find.byType(FlutterMap)) + const Offset(50, 30);

bool _saveEnabled(WidgetTester tester) =>
    tester
        .widget<Semantics>(
          find
              .ancestor(
                of: find.text('שמירה'),
                matching: find.byType(Semantics),
              )
              .first,
        )
        .properties
        .enabled ??
    true;

void main() {
  testWidgets('the list: title, filters, layers, and demo tags', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('שכבות'), findsWidgets);
    expect(
      find.text('כל מה שיש בכל שכבה. מה שמוסיפים כאן מופיע מיד במפה אצל כולם.'),
      findsOneWidget,
    );
    expect(find.text('מערכים'), findsOneWidget);
    expect(find.text('כל האתר'), findsOneWidget);
    expect(find.text('כל השכבות'), findsOneWidget);
    final gates = mockMapData.points.where((p) => p.layerId == 'gate').length;
    expect(
      _inLayer('gate', find.text('שערים ודלתות ($gates)')),
      findsOneWidget,
    );
    // שערים בלי תתי-שכבה: בלי כותרות, ובסדר מספרי (פער 12).
    final names = tester
        .widgetList<Text>(_inLayer('gate', find.byType(Text)))
        .map((t) => t.data)
        .where((s) => s != null && s.startsWith('שער '))
        .toList();
    expect(names.take(3), ['שער 1', 'שער 2', 'שער 3']);
    expect(_inLayer('gate', find.text('לדוגמה')), findsNWidgets(gates));
    final cabinets = mockMapData.points.where((p) => p.subId == 'cabinet');
    expect(
      _inLayer('equip', find.text('ארון ציוד כיבוי אש (${cabinets.length})')),
      findsOneWidget,
    );
  });

  testWidgets('area filter: counts and the empty message', (tester) async {
    await _open(tester);
    await _tap(tester, _key('area-b1'));
    expect(
      _inLayer('gate', find.text('אין עדיין רשומות במערך הזה.')),
      findsOneWidget,
    );
    expect(_inLayer('equip', find.text('ציוד כיבוי אש (3)')), findsOneWidget);
    expect(
      find.descendant(of: _key('layer-equip'), matching: find.text('3')),
      findsOneWidget,
    );
  });

  testWidgets('layer and sub-layer filters; all hidden gets its own message', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, _key('layer-equip'));
    expect(_key('records-gate'), findsNothing);
    expect(find.text('תתי-שכבה: ציוד כיבוי אש'), findsOneWidget);
    for (final g in ['ארונות אדומים', 'עגלות צהובות', 'תותחים']) {
      await _tap(tester, _key('sub-$g'));
    }
    // תקלה 7: לא "אין עדיין רשומות".
    expect(_text(tester, 'records-empty-equip'), 'כל תתי-השכבה מוסתרים.');
    expect(_inLayer('equip', find.text('ציוד כיבוי אש (0)')), findsOneWidget);
    // בחירת השכבה מחדש מציגה אותה שלמה.
    await _tap(tester, _key('layer-equip'));
    await _tap(tester, _key('layer-equip'));
    expect(_key('records-empty-equip'), findsNothing);
    // "כל השכבות" מחזיר את כולן.
    await _tap(tester, _key('layer-all'));
    expect(_key('records-gate'), findsOneWidget);
  });

  testWidgets('the form checks type, area and name, in that order', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, _key('add-equip'));
    expect(find.text('הוספה'), findsOneWidget);
    await _tap(tester, _key('point-place'));
    expect(_text(tester, 'point-error'), 'צריך לבחור סוג.');
    await _tap(tester, _key('type-hose'));
    expect(find.text('בדיקה אחרונה (רשות)'), findsOneWidget);
    await _tap(tester, _key('point-place'));
    expect(_text(tester, 'point-error'), 'צריך לבחור באיזה מערך זה נמצא.');
    await _tap(tester, _key('form-area-b2'));
    await _tap(tester, _key('point-place'));
    expect(_text(tester, 'point-error'), 'צריך לכתוב שם.');
  });

  testWidgets('a new point opens in the filtered area', (tester) async {
    await _open(tester);
    await _tap(tester, _key('area-b3'));
    await _tap(tester, _key('add-gate'));
    await tester.enterText(_key('point-name'), 'שער');
    await _tap(tester, _key('point-place'));
    expect(find.text('שער · מבנה 3'), findsOneWidget);
  });

  testWidgets('add a point: form, place on the map, save', (tester) async {
    final backend = await _open(tester);
    await _newPoint(tester);
    expect(find.text('שער בדיקה · מבנה 1'), findsOneWidget);
    expect(
      _text(tester, 'place-hint'),
      'לחצו במפה במקום הנכון, או גררו את הסימון.',
    );
    expect(_saveEnabled(tester), isFalse);

    await _tapMap(tester, _nearCenter(tester));
    expect(_text(tester, 'place-hint'), 'אפשר להמשיך לדייק, ואז לשמור.');
    expect(_saveEnabled(tester), isTrue);

    await _tap(tester, _key('place-save'));
    expect(find.text('"שער בדיקה" נשמר'), findsOneWidget);
    expect(_key('records-view'), findsOneWidget);
    final saved = backend.pointsOnServer.values.singleWhere(
      (p) => p.name == 'שער בדיקה',
    );
    expect((saved.areaId, saved.layerId, saved.status), ('b1', 'gate', null));
    expect(backend.pointStamps[saved.id]!.by, 'u-officer');
    expect(_key('record-${saved.id}'), findsOneWidget);
  });

  testWidgets('description and details: fixed, added and removed rows', (
    tester,
  ) async {
    final backend = await _open(tester);
    await _tap(tester, _key('add-gate'));
    await _tap(tester, _key('form-area-b1'));
    await tester.enterText(_key('point-name'), 'שער עם פרטים');
    await tester.enterText(_key('point-desc'), 'ליד הרמפה');
    // פרט קבוע של השכבה.
    await tester.enterText(_key('detail-0'), 'הזזה');
    // שני פרטים חופשיים, והשני מוסר.
    await _tap(tester, _key('add-detail'));
    await _tap(tester, _key('add-detail'));
    await tester.enterText(_key('detail-name-4'), 'רוחב');
    await tester.enterText(_key('detail-value-4'), '6 מטר');
    await tester.enterText(_key('detail-name-5'), 'למחיקה');
    await tester.enterText(_key('detail-value-5'), 'לא נשמר');
    await _tap(tester, _key('detail-remove-5'));
    expect(_key('detail-name-5'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('הסרת הפרט')), findsOneWidget);

    await _tap(tester, _key('point-place'));
    await _tapMap(tester, _nearCenter(tester));
    await _tap(tester, _key('place-save'));
    final saved = backend.pointsOnServer.values.singleWhere(
      (p) => p.name == 'שער עם פרטים',
    );
    expect(saved.desc, 'ליד הרמפה');
    expect(saved.details, contains((k: 'סוג', v: 'הזזה')));
    expect(saved.details, contains((k: 'רוחב', v: '6 מטר')));
    expect(saved.details.where((d) => d.k == 'למחיקה'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging the pin moves the pin, not the map', (tester) async {
    final backend = await _open(tester);
    await _newPoint(tester);
    final start = areaCenter(mockMapData.site, mockMapData.area('b1')!);
    final before = tester.getCenter(_key('place-pin'));
    await _fingerDrag(tester, _key('place-pin'), const Offset(40, 30));
    expect(_text(tester, 'place-hint'), 'אפשר להמשיך לדייק, ואז לשמור.');
    final after = tester.getCenter(_key('place-pin'));
    expect((after - before - const Offset(40, 30)).distance, lessThan(2));
    await _tap(tester, _key('place-save'));
    final saved = backend.pointsOnServer.values.singleWhere(
      (p) => p.name == 'שער בדיקה',
    );
    expect(saved.x, greaterThan(start.x));
    expect(saved.y, greaterThan(start.y));
  });

  testWidgets('a tap on a faint point moves the pin there', (tester) async {
    final backend = await _open(tester);
    await _newPoint(tester);
    final faint = _demo('גלאי עשן 1-ב');
    expect(_key('faint-${faint.id}'), findsOneWidget);
    await _tapMap(tester, tester.getCenter(_key('faint-${faint.id}')));
    await _tap(tester, _key('place-save'));
    final saved = backend.pointsOnServer.values.singleWhere(
      (p) => p.name == 'שער בדיקה',
    );
    expect((saved.x - faint.x).abs(), lessThan(4));
    expect((saved.y - faint.y).abs(), lessThan(4));
  });

  testWidgets('outside the area: a red warning, and saving is allowed', (
    tester,
  ) async {
    await _open(tester);
    await _newPoint(tester);
    final map = tester.getRect(find.byType(FlutterMap));
    await _tapMap(tester, map.topLeft + const Offset(60, 20));
    expect(
      _text(tester, 'place-hint'),
      'הסימון מחוץ למערך. אפשר לשמור, אבל כדאי לבדוק.',
    );
    expect(_saveEnabled(tester), isTrue);
  });

  testWidgets('back to the form keeps the fields and the position (gap 6)', (
    tester,
  ) async {
    await _open(tester);
    await _newPoint(tester);
    await _tapMap(tester, _nearCenter(tester));
    await _tap(tester, _key('place-back'));
    expect(_key('point-form'), findsOneWidget);
    expect(find.text('שער בדיקה'), findsOneWidget);
    await _tap(tester, _key('point-place'));
    expect(_text(tester, 'place-hint'), 'אפשר להמשיך לדייק, ואז לשמור.');
    expect(_saveEnabled(tester), isTrue);

    // מערך אחר: צריך לסמן מחדש.
    await _tap(tester, _key('place-back'));
    await _tap(tester, _key('form-area-b2'));
    await _tap(tester, _key('point-place'));
    expect(_saveEnabled(tester), isFalse);
  });

  testWidgets('edit: save without moving keeps the place and drops "demo"', (
    tester,
  ) async {
    final backend = await _open(tester);
    final p = _demo('שער 2');
    await _tap(tester, _key('record-${p.id}'));
    expect(find.text('שער 2'), findsWidgets);
    expect(find.text('סוג (רשות)'), findsOneWidget);
    await tester.enterText(_key('point-name'), 'שער 2 חדש');
    await tester.enterText(_key('detail-0'), 'חשמלי');
    await _tap(tester, _key('point-save'));
    expect(find.text('"שער 2 חדש" נשמר'), findsOneWidget);
    final saved = backend.pointsOnServer[p.id]!;
    expect(
      (saved.name, saved.x, saved.y, saved.status),
      ('שער 2 חדש', p.x, p.y, null),
    );
    expect(saved.details.first, (k: 'סוג', v: 'חשמלי'));
    // "יעודכן" נשאר בשאר השדות.
    expect(saved.details, hasLength(4));
  });

  testWidgets('edit: changing the area means placing again', (tester) async {
    await _open(tester);
    final p = _demo('שער 2');
    await _tap(tester, _key('record-${p.id}'));
    await _tap(tester, _key('form-area-b1'));
    await _tap(tester, _key('point-save'));
    expect(_key('place-on-map'), findsOneWidget);
    expect(_saveEnabled(tester), isFalse);
  });

  testWidgets('edit: "change place" starts at the point, ready to save', (
    tester,
  ) async {
    await _open(tester);
    final p = _demo('שער 2');
    await _tap(tester, _key('record-${p.id}'));
    await _tap(tester, _key('point-move'));
    expect(_text(tester, 'place-hint'), 'אפשר להמשיך לדייק, ואז לשמור.');
    expect(_saveEnabled(tester), isTrue);
    // הנקודה עצמה לא מצוירת כדהויה.
    expect(_key('faint-${p.id}'), findsNothing);
  });

  testWidgets('delete asks twice, and the confirmation resets on reopen', (
    tester,
  ) async {
    final backend = await _open(tester);
    final p = _demo('שער 3');
    await _tap(tester, _key('record-${p.id}'));
    await _tap(tester, _key('point-delete'));
    expect(find.text('לחצו שוב לאישור המחיקה'), findsOneWidget);
    // סגירה ופתיחה מחדש: שוב "מחיקה" (תקלה 2).
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await _tap(tester, _key('record-${p.id}'));
    expect(find.text('מחיקה'), findsOneWidget);
    await _tap(tester, _key('point-delete'));
    await _tap(tester, _key('point-delete'));
    expect(find.text('"שער 3" נמחק'), findsOneWidget);
    expect(backend.pointsOnServer.containsKey(p.id), isFalse);
    expect(_key('record-${p.id}'), findsNothing);
  });

  testWidgets('without signal: saved locally, sent when it returns', (
    tester,
  ) async {
    final backend = await _open(tester);
    final network = backend.network as MockNetwork;
    network.online = false;
    await _newPoint(tester);
    await _tapMap(tester, _nearCenter(tester));
    await _tap(tester, _key('place-save'));
    expect(find.text('אין קליטה. יישמר כשתחזור'), findsOneWidget);
    expect(find.text('שער בדיקה'), findsOneWidget);
    expect(
      backend.pointsOnServer.values.any((p) => p.name == 'שער בדיקה'),
      isFalse,
    );
    network.online = true;
    await tester.pumpAndSettle();
    expect(
      backend.pointsOnServer.values.any((p) => p.name == 'שער בדיקה'),
      isTrue,
    );
  });

  testWidgets('a saved point shows on the map tab', (tester) async {
    await _open(tester);
    await _newPoint(tester, area: 'b2', name: 'שער חדש במבנה 2');
    await _tapMap(tester, _nearCenter(tester));
    await _tap(tester, _key('place-save'));
    await _tap(tester, find.text('מפה'));
    await _tap(tester, find.text('מבנה 2').first);
    await _tap(tester, find.text('שערים ודלתות').first);
    await _tap(tester, find.textContaining('רשימה'));
    expect(find.text('שער חדש במבנה 2'), findsOneWidget);
  });

  test('pin positions go through map_coords', () {
    final p = _demo('שער 1');
    final back = latLngToXY(
      xyToLatLng(p.xy, mockMapData.site.height),
      mockMapData.site.width,
      mockMapData.site.height,
    );
    expect((back.x, back.y), (p.x, p.y));
  });

  group('"נקודת ביקורת בסיור" in the point form (FR-44.1)', () {
    testWidgets('on for an ordinary point: a checkpoint with a new code', (
      tester,
    ) async {
      final backend = await _open(tester);
      final p = _demo('גלאי עשן 1-ב');
      expect(backend.checkpointsOnServer.containsKey(p.id), isFalse);
      await _tap(tester, _key('record-${p.id}'));
      // עוד לא נקודת ביקורת: אין כניסה לקוד.
      expect(_key('checkpoint-code'), findsNothing);
      await _tap(tester, _key('checkpoint-toggle'));
      await _tap(tester, _key('point-save'));
      final cp = backend.checkpointsOnServer[p.id]!;
      expect((cp['name'], cp['active']), (p.name, true));
      final code = backend.codesOnServer[p.id]!;
      expect(isCheckpointCode(code), isTrue);
      expect(cp['codeHash'], checkpointCodeHash(code));
    });

    testWidgets('off for a checkpoint: inactive, the code stays', (
      tester,
    ) async {
      final backend = await _open(tester);
      final p = _demo('שער 2');
      final hash = backend.checkpointsOnServer[p.id]!['codeHash'];
      await _tap(tester, _key('record-${p.id}'));
      await _tap(tester, _key('checkpoint-toggle'));
      await _tap(tester, _key('point-save'));
      final cp = backend.checkpointsOnServer[p.id]!;
      expect((cp['active'], cp['codeHash']), (false, hash));
    });

    testWidgets('a checkpoint opens its code screen from the form', (
      tester,
    ) async {
      await _open(tester);
      final p = _demo('שער 2');
      await _tap(tester, _key('record-${p.id}'));
      await _tap(tester, _key('checkpoint-code'));
      expect(_key('code-screen'), findsOneWidget);
      expect(_text(tester, 'code-title'), 'שער 2');
      expect(_key('code-qr'), findsOneWidget);
    });

    testWidgets('a point that is not a checkpoint is saved without one', (
      tester,
    ) async {
      final backend = await _open(tester);
      final p = _demo('גלאי עשן 1-ב');
      await _tap(tester, _key('record-${p.id}'));
      await _tap(tester, _key('point-save'));
      expect(backend.checkpointsOnServer.containsKey(p.id), isFalse);
    });
  });
}
