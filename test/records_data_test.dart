import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/features/admin/records_data.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/map/models.dart';

final _data = mockMapData;
final _equip = _data.layer('equip');
final _gate = _data.layer('gate');

void _is(
  RecordsFilter f,
  String? area,
  Set<String> layers,
  Set<String> hidden,
) {
  expect(f.areaId, area);
  expect(f.layers, layers);
  expect(f.hiddenSubs, hidden);
}

void main() {
  group('filter', () {
    test('area: all of the site, or one area', () {
      expect(visiblePoints(_data, const RecordsFilter()), _data.points);
      final b1 = visiblePoints(_data, const RecordsFilter(areaId: 'b1'));
      expect(b1.every((p) => p.areaId == 'b1'), isTrue);
      expect(b1, hasLength(9));
    });

    test('layers: empty means all, otherwise the chosen ones in order', () {
      expect(shownLayers(_data, const RecordsFilter()), _data.layers);
      final f = const RecordsFilter().toggleLayer(_gate).toggleLayer(_equip);
      expect(shownLayers(_data, f).map((l) => l.id), ['equip', 'gate']);
      expect(shownLayers(_data, f.toggleLayer(_gate)).map((l) => l.id), [
        'equip',
      ]);
    });

    test('choosing a layer, either way, shows it whole', () {
      final hidden = const RecordsFilter(
        layers: {'equip'},
        hiddenSubs: {'cabinet', 'magnet'},
      );
      final off = hidden.toggleLayer(_equip);
      _is(off, null, {}, {'magnet'});
      final on = const RecordsFilter(hiddenSubs: {'cart'}).toggleLayer(_equip);
      _is(on, null, {'equip'}, {});
    });

    test('"all layers" clears the choice and every hidden sub-layer', () {
      final f = const RecordsFilter(
        areaId: 'b1',
        layers: {'equip'},
        hiddenSubs: {'cart'},
      ).allLayers();
      _is(f, 'b1', {}, {});
    });

    test('changing the area keeps the layers and hidden sub-layers', () {
      final f = const RecordsFilter(
        layers: {'equip'},
        hiddenSubs: {'cart'},
      ).withArea('b2');
      _is(f, 'b2', {'equip'}, {'cart'});
    });

    test('the chip count follows the area, not hidden sub-layers (gap 34)', () {
      final f = const RecordsFilter(areaId: 'b1', hiddenSubs: {'cabinet'});
      expect(layerCount(visiblePoints(_data, f), _equip), 3);
    });
  });

  group('layerRecords', () {
    test('grouped by sub-layer in the layer order, then sorted by name', () {
      final f = const RecordsFilter(areaId: 'b4');
      final r = layerRecords(_equip, visiblePoints(_data, f), f);
      expect(r.count, 3);
      expect(r.empty, isNull);
      expect(r.groups.map((g) => g.sub?.id), ['cabinet', 'hose', 'cart']);
    });

    test('points without a known sub-layer go last', () {
      final points = [
        ..._data.points,
        const MapPoint(
          id: 'x',
          areaId: 'b1',
          layerId: 'equip',
          x: 0,
          y: 0,
          name: 'בלי סוג',
        ),
      ];
      final r = layerRecords(_equip, points, const RecordsFilter());
      expect(r.groups.last.sub, isNull);
      expect(r.groups.last.points.single.name, 'בלי סוג');
    });

    test('names in natural order', () {
      final r = layerRecords(_gate, _data.points, const RecordsFilter());
      expect(r.groups.single.sub, isNull);
      expect(r.groups.single.points.map((p) => p.name), [
        'שער 1',
        'שער 2',
        'שער 3',
        'שער אושרה',
        'שער ראשי',
      ]);
    });

    test('hidden sub-layers leave the list and the count', () {
      final f = const RecordsFilter(hiddenSubs: {'cabinet', 'hose'});
      final r = layerRecords(_equip, _data.points, f);
      expect(r.groups.map((g) => g.sub?.id), ['cart', 'cannon']);
      // שלוש עגלות ותותח אחד.
      expect(r.count, 4);
    });

    test('empty: none at all, none in the area, or all hidden (bug 7)', () {
      const none = RecordsFilter();
      expect(layerRecords(_gate, const [], none).empty, 'אין עדיין רשומות.');
      final inB1 = const RecordsFilter(areaId: 'b1');
      expect(
        layerRecords(_gate, visiblePoints(_data, inB1), inB1).empty,
        'אין עדיין רשומות במערך הזה.',
      );
      final hidden = const RecordsFilter(
        areaId: 'b1',
        hiddenSubs: {'cabinet', 'hose', 'cart'},
      );
      expect(
        layerRecords(_equip, visiblePoints(_data, hidden), hidden).empty,
        'כל תתי-השכבה מוסתרים.',
      );
    });
  });

  test('subtitle: area, and the description if there is one', () {
    final p = _data.points.first;
    expect(recordSubtitle(_data, p), 'מבנה 1 · ${p.desc}');
    final bare = MapPoint(
      id: 'x',
      areaId: 'out',
      layerId: 'gate',
      x: 0,
      y: 0,
      name: 'שער',
    );
    expect(recordSubtitle(_data, bare), 'שטח חיצוני');
  });

  group('commitWrite', () {
    test('without signal: queued at once', () async {
      final network = MockNetwork()..online = false;
      final never = Completer<void>();
      expect(await commitWrite(never.future, network), WriteResult.queued);
    });

    test('with signal: waits for the server', () async {
      final network = MockNetwork();
      expect(await commitWrite(Future.value(), network), WriteResult.sent);
      await expectLater(
        commitWrite(Future.error(StateError('no')), network),
        throwsStateError,
      );
    });

    test('gives up after the timeout', () async {
      final network = MockNetwork();
      await expectLater(
        commitWrite(
          Completer<void>().future,
          network,
          timeout: const Duration(milliseconds: 10),
        ),
        throwsA(isA<TimeoutException>()),
      );
    });
  });

  test('messages', () {
    expect(saveMessage(WriteResult.queued, 'x'), 'אין קליטה. יישמר כשתחזור');
    expect(saveMessage(WriteResult.sent, ' שער '), '"שער" נשמר');
    expect(deleteMessage(WriteResult.queued, 'x'), 'אין קליטה. יימחק כשתחזור');
    expect(deleteMessage(WriteResult.sent, 'שער'), '"שער" נמחק');
  });
}
