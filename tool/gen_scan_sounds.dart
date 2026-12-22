// מייצר את צלילי המשוב בסריקה (FR-52.5, PRD-scan-feedback סעיף 8): שלושה
// קבצי WAV קצרים, מגלי סינוס שלנו, בלי צלילים מהרשת ובלי רישיון של צד שלישי.
//
//   dart run tool/gen_scan_sounds.dart
//
// הפלט: assets/sounds/scan_ok.wav, scan_notice.wav, scan_reject.wav.
// `test/scan_sounds_test.dart` מוודא שהקבצים זהים לפלט של הסקריפט.

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const sampleRate = 22050;

/// צליל אחד: [freq] הרץ במשך [ms], עם [harmonics] (גל "מרובע" מעוגל).
typedef Tone = ({double freq, int ms, bool harmonics});

/// הפסקה של [ms].
Tone gap(int ms) => (freq: 0, ms: ms, harmonics: false);

/// הצלחה: "דינג" עולה, 880 ואז 1320.
const ok = <Tone>[
  (freq: 880, ms: 70, harmonics: false),
  (freq: 1320, ms: 90, harmonics: false),
];

/// שים לב: שני צפצופים שווים, 660.
final notice = <Tone>[
  (freq: 660, ms: 70, harmonics: false),
  gap(60),
  (freq: 660, ms: 70, harmonics: false),
];

/// דחייה: נמוך וצורם, 220 עם הרמוניות.
const reject = <Tone>[(freq: 220, ms: 350, harmonics: true)];

/// שם הקובץ (בלי סיומת) והצלילים שלו.
final sounds = <String, List<Tone>>{
  'scan_ok': ok,
  'scan_notice': notice,
  'scan_reject': reject,
};

/// הדגימות (16 ביט) של [tones], עם עלייה ודעיכה של 8ms לכל צליל, כדי שלא
/// יהיה "קליק" בהתחלה ובסוף.
Int16List samples(List<Tone> tones) {
  final out = <int>[];
  const fade = sampleRate * 8 ~/ 1000;
  for (final t in tones) {
    final n = sampleRate * t.ms ~/ 1000;
    for (var i = 0; i < n; i++) {
      if (t.freq == 0) {
        out.add(0);
        continue;
      }
      final x = 2 * pi * t.freq * i / sampleRate;
      var v = sin(x);
      if (t.harmonics) v += sin(3 * x) / 3 + sin(5 * x) / 5 + sin(7 * x) / 7;
      final env = min(1.0, min(i / fade, (n - 1 - i) / fade));
      out.add((v * env * 0.6 * 32767 / (t.harmonics ? 1.3 : 1)).round());
    }
  }
  return Int16List.fromList(out);
}

/// קובץ WAV (PCM, מונו, 16 ביט) של [tones].
Uint8List wav(List<Tone> tones) {
  final data = samples(tones);
  final size = data.length * 2;
  final b = ByteData(44 + size);
  void str(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  b.setUint32(4, 36 + size, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, 1, Endian.little); // מונו
  b.setUint32(24, sampleRate, Endian.little);
  b.setUint32(28, sampleRate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  str(36, 'data');
  b.setUint32(40, size, Endian.little);
  for (var i = 0; i < data.length; i++) {
    b.setInt16(44 + i * 2, data[i], Endian.little);
  }
  return b.buffer.asUint8List();
}

void main() {
  Directory('assets/sounds').createSync(recursive: true);
  for (final e in sounds.entries) {
    final f = File('assets/sounds/${e.key}.wav')
      ..writeAsBytesSync(wav(e.value));
    stdout.writeln('${f.path} ${f.lengthSync()}');
  }
}
