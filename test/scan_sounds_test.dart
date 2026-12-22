import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/patrol/scan_feedback.dart';

import '../tool/gen_scan_sounds.dart' as gen;

// צלילי המשוב (FR-52.5): הקבצים בנכסים הם בדיוק הפלט של
// `tool/gen_scan_sounds.dart` (צלילים שלנו, בלי רישיון של צד שלישי), קצרים
// וקטנים.

void main() {
  test('the asset files are the generator output', () {
    for (final e in gen.sounds.entries) {
      final f = File('assets/sounds/${e.key}.wav');
      expect(f.existsSync(), isTrue, reason: f.path);
      expect(
        f.readAsBytesSync(),
        gen.wav(e.value),
        reason: '${f.path}: run `dart run tool/gen_scan_sounds.dart`',
      );
    }
  });

  test('every kind plays one of them', () {
    expect(
      {for (final p in soundAssets.values) p},
      {for (final name in gen.sounds.keys) 'sounds/$name.wav'},
    );
  });

  test('mono 16-bit PCM, at most 400ms and 40KB', () {
    for (final name in gen.sounds.keys) {
      final bytes = File('assets/sounds/$name.wav').readAsBytesSync();
      final b = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      expect(b.getUint16(20, Endian.little), 1, reason: 'PCM');
      expect(b.getUint16(22, Endian.little), 1, reason: 'mono');
      expect(b.getUint16(34, Endian.little), 16);
      final rate = b.getUint32(24, Endian.little);
      final data = b.getUint32(40, Endian.little);
      final ms = data / 2 / rate * 1000;
      expect(ms, inInclusiveRange(100, 400), reason: name);
      expect(bytes.length, lessThan(40 * 1024), reason: name);
    }
  });

  test('the sound starts and ends quietly (no click)', () {
    for (final tones in gen.sounds.values) {
      final s = gen.samples(tones);
      expect(s.first.abs(), lessThan(100));
      expect(s.last.abs(), lessThan(100));
      expect(
        s.reduce((a, b) => a.abs() > b.abs() ? a : b).abs(),
        lessThan(32767),
      );
    }
  });
}
