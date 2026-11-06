import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/admin/point_draft.dart';
import 'package:guards_security_system/features/map/map_coords.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/map/models.dart';

final _equip = mockMapData.layer('equip');
final _gate = mockMapData.layer('gate');
final _cam = mockMapData.layer('cam');

List<String> _keys(List<Detail> d) => [for (final e in d) e.k];

void main() {
  group('fields', () {
    test('by sub-layer, then by layer', () {
      expect(fieldsOf(_equip, 'hose'), ['בדיקה אחרונה', 'בדיקה הבאה']);
      expect(fieldsOf(_equip, null), isEmpty);
      expect(fieldsOf(_cam, null), ['סוג (מצלמה / שופר)', 'כיסוי', 'מקליט ב']);
      expect(fieldsOf(mockMapData.layer('alarm'), 'laser'), [
        'אזור כיסוי',
        'שיוך ללוח אזעקה',
      ]);
    });

    test('emptyDraft: the area of the filter, and the layer fields', () {
      final d = emptyDraft(_gate, 'b2');
      expect((d.areaId, d.subId, d.name, d.desc), ('b2', null, '', ''));
      expect(_keys(d.details), fieldsOf(_gate, null));
      expect(d.details.every((e) => e.v.isEmpty), isTrue);
      expect(emptyDraft(_equip, null).details, isEmpty);
    });

    test('draftFromPoint keeps values and adds missing fields', () {
      const p = MapPoint(
        id: 'p',
        areaId: 'b1',
        layerId: 'equip',
        subId: 'hose',
        x: 1,
        y: 2,
        name: 'גלגלון',
        desc: 'תיאור',
        details: [(k: 'בדיקה הבאה', v: '1.12'), (k: 'צבע', v: 'אדום')],
      );
      final d = draftFromPoint(p, _equip);
      expect(
        (d.subId, d.areaId, d.name, d.desc),
        ('hose', 'b1', 'גלגלון', 'תיאור'),
      );
      expect(d.details, [
        (k: 'בדיקה אחרונה', v: ''),
        (k: 'בדיקה הבאה', v: '1.12'),
        (k: 'צבע', v: 'אדום'),
      ]);
    });

    test('withFields keeps filled values between types, and drops empty extras', () {
      final details = [
        (k: 'בדיקה אחרונה', v: '1.11'),
        (k: 'בדיקה הבאה', v: ''),
        (k: '', v: ''),
        (k: 'הערה', v: ''),
        (k: '', v: 'תוכן'),
      ];
      // לסוג בלי שדות: כל פרט עם שם או תוכן נשאר כפרט חופשי, והריק לגמרי יורד.
      expect(withFields(_equip, null, details), [
        (k: 'בדיקה אחרונה', v: '1.11'),
        (k: 'בדיקה הבאה', v: ''),
        (k: 'הערה', v: ''),
        (k: '', v: 'תוכן'),
      ]);
      // וחזרה לסוג עם השדות: הערך חוזר למקום שלו.
      final back = withFields(
        _equip,
        'cart',
        withFields(_equip, null, details),
      );
      expect(back.take(2), [
        (k: 'בדיקה אחרונה', v: '1.11'),
        (k: 'בדיקה הבאה', v: ''),
      ]);
    });

    test('withSub changes the type and the fields', () {
      final d = withSub(emptyDraft(_equip, null), _equip, 'cabinet');
      expect(d.subId, 'cabinet');
      expect(_keys(d.details), ['בדיקה אחרונה', 'בדיקה הבאה']);
    });
  });

  group('validateDraft', () {
    test('type, then area, then name', () {
      expect(
        validateDraft(emptyDraft(_equip, null), _equip),
        'צריך לבחור סוג.',
      );
      final typed = withSub(emptyDraft(_equip, null), _equip, 'cart');
      expect(validateDraft(typed, _equip), 'צריך לבחור באיזה מערך זה נמצא.');
      final placed = typed.copyWith(areaId: 'b1', name: '  ');
      expect(validateDraft(placed, _equip), 'צריך לכתוב שם.');
      expect(validateDraft(placed.copyWith(name: 'עגלה'), _equip), '');
    });

    test('a layer without sub-layers needs no type', () {
      expect(
        validateDraft(emptyDraft(_gate, 'out').copyWith(name: 'שער'), _gate),
        '',
      );
    });

    test('a sub-layer of another layer is not a type (bug 8)', () {
      final d = emptyDraft(_equip, 'b1').copyWith(name: 'x', subId: 'laser');
      expect(validateDraft(d, _equip), 'צריך לבחור סוג.');
    });
  });

  test('pointWrite trims, and keeps only details with a name and a value', () {
    final d = PointDraft(
      subId: 'hose',
      areaId: 'b1',
      name: '  גלגלון  ',
      desc: ' ליד הדלת ',
      details: const [
        (k: 'בדיקה אחרונה', v: ' 1.11 '),
        (k: 'בדיקה הבאה', v: ''),
        (k: ' צבע ', v: 'אדום'),
        (k: '', v: 'בלי שם'),
      ],
    );
    final w = pointWrite(d, layer: _equip, at: const XY(10.4, 20.6), by: 'u');
    expect(w.toDoc(), {
      'areaId': 'b1',
      'layerId': 'equip',
      'subId': 'hose',
      'x': 10,
      'y': 21,
      'name': 'גלגלון',
      'desc': 'ליד הדלת',
      'details': [
        {'k': 'בדיקה אחרונה', 'v': '1.11'},
        {'k': 'צבע', 'v': 'אדום'},
      ],
      'updatedBy': 'u',
    });
    final noSub = pointWrite(
      emptyDraft(_gate, 'out').copyWith(name: 'שער'),
      layer: _gate,
      at: const XY(1, 1),
      by: 'u',
    );
    expect(noSub.toDoc().containsKey('subId'), isFalse);
  });

  group('place on map', () {
    final site = mockMapData.site;
    final b1 = mockMapData.area('b1')!;
    final out = mockMapData.area('out')!;
    const point = MapPoint(
      id: 'p',
      areaId: 'b1',
      layerId: 'gate',
      x: 1300,
      y: 1500,
      name: 'שער',
    );

    test('the middle of the bounding box, or of focus outside', () {
      final c = areaCenter(site, b1);
      // מבנה 1: x 835–1474, y 744–1068, ועוד השוליים (400, 600).
      expect((c.x, c.y), (((835 + 1474) / 2 + 400).round(), 906 + 600));
      final f = site.focus;
      final o = areaCenter(site, out);
      expect(
        (o.x, o.y),
        (((f.x1 + f.x2) / 2).round(), ((f.y1 + f.y2) / 2).round()),
      );
    });

    test('an existing point in its area stays, and needs no move', () {
      final s = startPosition(site, b1, draftFromPoint(point, _gate), point);
      expect((s.pos.x, s.pos.y, s.moved), (1300, 1500, false));
      expect(needsMove(moved: false, point: point, areaId: 'b1'), isFalse);
    });

    test(
      'a new point, or a new area, starts in the middle and needs a move',
      () {
        final d = emptyDraft(_gate, 'b1');
        final s = startPosition(site, b1, d, null);
        expect(
          (s.pos.x, s.pos.y),
          (areaCenter(site, b1).x, areaCenter(site, b1).y),
        );
        expect(needsMove(moved: false, point: null, areaId: 'b1'), isTrue);
        expect(needsMove(moved: true, point: null, areaId: 'b1'), isFalse);
        final moved = draftFromPoint(point, _gate).copyWith(areaId: 'out');
        expect(startPosition(site, out, moved, point).moved, isFalse);
        expect(needsMove(moved: false, point: point, areaId: 'out'), isTrue);
      },
    );

    test(
      'a position kept in the draft comes back in the same area (gap 6)',
      () {
        final d = emptyDraft(
          _gate,
          'b1',
        ).copyWith(placed: (x: 1200, y: 1400, areaId: 'b1'));
        final s = startPosition(site, b1, d, null);
        expect((s.pos.x, s.pos.y, s.moved), (1200, 1400, true));
        // במערך אחר הוא לא תקף.
        final other = d.copyWith(areaId: 'out');
        expect(other.placedHere, isNull);
        expect(startPosition(site, out, other, null).moved, isFalse);
      },
    );

    test('hints', () {
      expect(
        placeHint(needsMove: true, outside: false).text,
        'לחצו במפה במקום הנכון, או גררו את הסימון.',
      );
      expect(
        placeHint(needsMove: false, outside: false).text,
        'אפשר להמשיך לדייק, ואז לשמור.',
      );
      final outside = placeHint(needsMove: false, outside: true);
      expect(outside.text, 'הסימון מחוץ למערך. אפשר לשמור, אבל כדאי לבדוק.');
      expect(outside.danger, isTrue);
      expect(
        placeHint(needsMove: true, outside: true, imageError: true).text,
        'לא הצלחנו לטעון את המפה.',
      );
    });
  });

  test('natural name order (gap 12)', () {
    final names = ['שער 10', 'שער 2', 'שער', 'ארון 1-ב', 'ארון 1-א', 'שער 1'];
    expect(names..sort(compareNames), [
      'ארון 1-א',
      'ארון 1-ב',
      'שער',
      'שער 1',
      'שער 2',
      'שער 10',
    ]);
  });
}
