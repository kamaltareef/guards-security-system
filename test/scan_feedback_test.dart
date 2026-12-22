import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/patrol/checkpoint_register.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/patrol/patrol_data.dart';
import 'package:guards_security_system/features/patrol/scan_feedback.dart';

// המשוב בסריקה (FR-52, PRD-scan-feedback): כל שורה בטבלה של FR-52.2.

const ok = FeedbackKind.ok;
const notice = FeedbackKind.notice;
const reject = FeedbackKind.reject;

void main() {
  group('a patrol scan (FR-52.2)', () {
    const point = Checkpoint(
      id: 'gate-1',
      name: 'שער 1',
      codeHash: 'h',
      active: true,
    );

    test('a new point and the end barcode that saved: success', () {
      expect(feedbackForScan(const ScanOk(point)), ok);
      expect(feedbackForScan(const ScanSaved(queued: false)), ok);
      expect(feedbackForScan(const ScanSaved(queued: true)), ok);
    });

    test('a point scanned again: success, the guard forgot (Q-FB-1)', () {
      expect(feedbackForScan(const ScanError(scanAgain)), ok);
    });

    test('nothing happened and nothing broke: notice', () {
      expect(
        feedbackForScan(ScanError(missingText(['שער 1', 'שער 2']))),
        notice,
      );
      expect(feedbackForScan(const ScanError(scanAlreadyStarted)), notice);
      expect(feedbackForScan(const ScanEnd()), notice);
    });

    test('a code that cannot count here, or a failed save: reject', () {
      for (final m in const [
        scanUnknown,
        scanInactive,
        scanNotInPatrol,
        'לא הצלחנו לשמור את הסיור. נסו שוב.',
      ]) {
        expect(feedbackForScan(ScanError(m)), reject, reason: m);
      }
    });
  });

  group('the start scan (FR-52.2)', () {
    test('started: success', () {
      expect(feedbackForStart(null), ok);
    });

    test('a point, the end barcode or another code first: notice', () {
      expect(feedbackForStart(scanStartFirst), notice);
    });

    test('cannot start (no checkpoints, no start barcode): reject', () {
      for (final m in const [
        noActiveCheckpoints,
        startMarkerMissing,
        hasActivePatrol,
        scanUnknown,
      ]) {
        expect(feedbackForStart(m), reject, reason: m);
      }
    });
  });

  group('registering a sticker in S-23 (FR-52.2)', () {
    test('a sticker that can be registered: success', () {
      expect(feedbackForRegister(const RegisterOk('NG1:x')), ok);
    });

    test('a duplicate or an empty code: reject', () {
      expect(
        feedbackForRegister(RegisterError(duplicateMessage('שער 2'))),
        reject,
      );
      expect(feedbackForRegister(const RegisterError(registerUnknown)), reject);
    });
  });

  group('patterns and sounds (FR-52.4, FR-52.5)', () {
    test('every kind has a pattern and a sound file', () {
      for (final k in FeedbackKind.values) {
        expect(vibrationPatterns[k], isNotNull, reason: k.name);
        expect(soundAssets[k], startsWith('sounds/'), reason: k.name);
      }
    });

    test('the three patterns can be told apart without sound', () {
      int pulses(FeedbackKind k) => vibrationPatterns[k]!.length ~/ 2;
      int longest(FeedbackKind k) => [
        for (var i = 1; i < vibrationPatterns[k]!.length; i += 2)
          vibrationPatterns[k]![i],
      ].reduce((a, b) => a > b ? a : b);
      expect(vibrationPatterns[ok], [0, 80]);
      expect(vibrationPatterns[notice], [0, 60, 100, 60]);
      expect(vibrationPatterns[reject], [0, 400]);
      expect(pulses(ok), 1);
      expect(pulses(notice), 2);
      expect(pulses(reject), 1);
      expect(longest(reject), greaterThan(3 * longest(ok)));
    });
  });

  test('ScanVerdict: stay has no result', () {
    expect(const ScanVerdict<String>.stay(reject).result, isNull);
    expect(const ScanVerdict(ok, 'x'), const ScanVerdict(ok, 'x'));
    expect(const ScanVerdict(ok, 'x'), isNot(const ScanVerdict(notice, 'x')));
  });
}
