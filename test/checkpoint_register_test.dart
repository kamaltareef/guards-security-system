import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/admin/point_draft.dart';
import 'package:guards_security_system/features/patrol/checkpoint_register.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/patrol/patrol_data.dart';

// רישום מדבקה קיימת (FR-44.14), ברקודי הסיור (FR-44.15) והסימון בטופס
// הנקודה (FR-44.1): הלוגיקה הטהורה.

Checkpoint _cp(String id, String name, String code, {bool active = true}) =>
    Checkpoint(
      id: id,
      name: name,
      codeHash: checkpointCodeHash(code),
      active: active,
    );

PatrolMarker _marker(MarkerKind k, String code) =>
    PatrolMarker(kind: k, codeHash: checkpointCodeHash(code));

void main() {
  final points = [
    _cp('p1', 'שער 2', 'SITE-GATE-2'),
    _cp('p2', 'ארון כיבוי 3', 'NG1:abcdefghij0123456789'),
  ];
  final markers = [
    _marker(MarkerKind.start, 'START-1'),
    _marker(MarkerKind.end, 'END-1'),
  ];

  group('what a scanned sticker is checked against', () {
    test('any content is registrable: no NG1 prefix is assumed (FR-44.3)', () {
      for (final raw in ['12345', 'https://example.test/c/7', 'ארון 3', 'a']) {
        final r = checkRegistration(raw, checkpoints: points, markers: markers);
        expect(r, isA<RegisterOk>(), reason: raw);
        expect((r as RegisterOk).code, raw);
      }
    });

    test('whitespace around it is dropped, as the patrol scan does', () {
      final r = checkRegistration(
        '  SITE-NEW-9 \n',
        checkpoints: points,
        markers: markers,
      );
      expect((r as RegisterOk).code, 'SITE-NEW-9');
    });

    test('empty, blank or absurdly long: "not recognized"', () {
      for (final raw in ['', '   \n', 'x' * (maxScannedCodeLength + 1)]) {
        final r = checkRegistration(raw, checkpoints: points, markers: markers);
        expect((r as RegisterError).message, registerUnknown);
      }
      expect(registerUnknown, 'לא זוהה קוד. נסו שוב.');
    });

    test('a code already on a point names that point', () {
      final r = checkRegistration(
        'SITE-GATE-2',
        checkpoints: points,
        markers: markers,
      );
      expect((r as RegisterError).message, 'הקוד הזה כבר רשום לשער 2.');
    });

    test('a code already on the start or end barcode names it', () {
      final s = checkRegistration(
        'START-1',
        checkpoints: points,
        markers: markers,
      );
      expect(
        (s as RegisterError).message,
        'הקוד הזה כבר רשום לברקוד התחלה.',
      );
      final e = checkRegistration('END-1', checkpoints: points, markers: markers);
      expect((e as RegisterError).message, 'הקוד הזה כבר רשום לברקוד סיום.');
    });

    test('the match is on the whole content: a prefix or a case change is new', () {
      for (final raw in ['SITE-GATE-2X', 'site-gate-2', 'SITE-GATE']) {
        expect(
          checkRegistration(raw, checkpoints: points, markers: markers),
          isA<RegisterOk>(),
          reason: raw,
        );
      }
    });

    test('an inactive point still owns its code', () {
      final inactive = [_cp('p3', 'שער 3', 'OLD-3', active: false)];
      final r = checkRegistration(
        'OLD-3',
        checkpoints: inactive,
        markers: const [],
      );
      expect((r as RegisterError).message, 'הקוד הזה כבר רשום לשער 3.');
    });
  });

  group('has a code already (two taps to replace)', () {
    test('a point with a checkpoint has one; a marker needs its document', () {
      expect(
        hasCode(
          const PointTarget(pointId: 'p1', name: 'שער 2'),
          points,
          markers,
        ),
        isTrue,
      );
      expect(
        hasCode(
          const PointTarget(pointId: 'p9', name: 'חדש'),
          points,
          markers,
        ),
        isFalse,
      );
      expect(hasCode(const MarkerTarget(MarkerKind.start), points, markers), isTrue);
      expect(
        hasCode(const MarkerTarget(MarkerKind.start), points, const []),
        isFalse,
      );
    });
  });

  group('the barcodes card status', () {
    test('"registered" or "missing" per barcode (FR-44.15)', () {
      expect(markerStatus(MarkerKind.start, markers), 'רשום');
      expect(markerStatus(MarkerKind.end, [markers.first]), 'חסר');
      expect(markerStatus(MarkerKind.start, const []), 'חסר');
    });
  });

  group('no patrol without a registered start barcode (FR-44.15)', () {
    final noon = DateTime(2026, 12, 18, 23);
    test('without it: the message, and nothing else is checked after', () {
      expect(
        startProblem(noon, points, hasActive: false, markers: [markers.last]),
        'ברקוד ההתחלה של האתר עוד לא נרשם. פנו לקב"ט.',
      );
    });

    test('with it, a patrol can start', () {
      expect(
        startProblem(noon, points, hasActive: false, markers: markers),
        isNull,
      );
    });

    test('the other reasons still come first', () {
      expect(
        startProblem(noon, points, hasActive: true, markers: const []),
        hasActivePatrol,
      );
      expect(
        startProblem(
          DateTime(2026, 12, 18, 12),
          points,
          hasActive: false,
          markers: const [],
        ),
        notInShiftHours,
      );
    });
  });

  group('the checkpoint toggle in the point form (FR-44.1)', () {
    const base = PointDraft(name: ' ארון 3 ', checkpoint: true);

    test('on for a point that was not one: new checkpoint with a new code', () {
      final w = checkpointWriteFor(
        draft: base,
        pointId: 'p9',
        existing: null,
        updatedBy: 'u1',
        newCode: () => 'NG1:aaaaaaaaaaaaaaaaaaaa',
      )!;
      expect(w.pointId, 'p9');
      expect(w.name, 'ארון 3');
      expect(w.active, isTrue);
      expect(w.code, 'NG1:aaaaaaaaaaaaaaaaaaaa');
      expect(w.codeHash, checkpointCodeHash(w.code!));
    });

    test('off for a point that never was one: nothing to write', () {
      expect(
        checkpointWriteFor(
          draft: base.copyWith(checkpoint: false),
          pointId: 'p9',
          existing: null,
          updatedBy: 'u1',
        ),
        isNull,
      );
    });

    test('off for an active one: inactive, same code', () {
      final existing = _cp('p9', 'ארון 3', 'X-1');
      final w = checkpointWriteFor(
        draft: base.copyWith(checkpoint: false),
        pointId: 'p9',
        existing: existing,
        updatedBy: 'u1',
      )!;
      expect(w.active, isFalse);
      expect(w.code, isNull);
      expect(w.codeHash, existing.codeHash);
    });

    test('on again for an inactive one: active, the code it had', () {
      final existing = _cp('p9', 'ארון 3', 'X-1', active: false);
      final w = checkpointWriteFor(
        draft: base,
        pointId: 'p9',
        existing: existing,
        updatedBy: 'u1',
      )!;
      expect(w.active, isTrue);
      expect(w.codeHash, existing.codeHash);
    });

    test('renaming the point renames the checkpoint, same code', () {
      final existing = _cp('p9', 'ארון 2', 'X-1');
      final w = checkpointWriteFor(
        draft: base,
        pointId: 'p9',
        existing: existing,
        updatedBy: 'u1',
      )!;
      expect(w.name, 'ארון 3');
      expect(w.codeHash, existing.codeHash);
    });

    test('nothing changed: nothing is written', () {
      expect(
        checkpointWriteFor(
          draft: base,
          pointId: 'p9',
          existing: _cp('p9', 'ארון 3', 'X-1'),
          updatedBy: 'u1',
        ),
        isNull,
      );
    });
  });
}
