import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_torch.dart';

// הפנס של הטלפון (FR-53): מקום אחד שמחזיק את המצב. הכותרת, דף הסיור, המקומות
// שפותחים את מסך הסריקה, הרקע והיציאה פונים רק ל-[TorchController], והוא פונה
// לטלפון רק דרך [Torch].

/// הפנס בטלפון. כל פעולה זורקת אם נכשלה. בבדיקות מוחלף בפנס מדומה.
abstract interface class Torch {
  Future<bool> isAvailable();

  /// נכשל כל עוד מצלמה פתוחה.
  Future<void> turnOn();

  Future<void> turnOff();
}

final torchProvider = Provider<Torch>((ref) => const DeviceTorch());

enum TorchStatus {
  /// אין פנס, או שעוד לא ידוע: הכפתור לא מוצג (FR-53.5).
  unavailable,
  off,
  on,
}

const torchOnFailed = 'לא הצלחנו להדליק את הפנס. נסו שוב.';
const torchOffFailed = 'לא הצלחנו לכבות את הפנס. נסו שוב.';

/// מתי מנסים להדליק שוב, מרגע שמסך הסריקה נסגר (FR-53.9). המסך מחזיר תשובה
/// לפני שאנימציית הסגירה נגמרת והמצלמה משתחררת, ועד אז ההדלקה נדחית. בטלפון
/// הבדיקה CameraX משחררת אותה אחרי כ-1,750ms, ולכן הניסיונות צפופים שם.
const torchRestoreAt = [
  Duration(milliseconds: 500),
  Duration(milliseconds: 1000),
  Duration(milliseconds: 1500),
  Duration(milliseconds: 1800),
  Duration(milliseconds: 2000),
  Duration(milliseconds: 2300),
  Duration(milliseconds: 2700),
  Duration(milliseconds: 3200),
  Duration(milliseconds: 4000),
];

final torchControllerProvider = NotifierProvider<TorchController, TorchStatus>(
  TorchController.new,
);

class TorchController extends Notifier<TorchStatus> {
  late Torch _torch;

  /// הפעולות בטלפון רצות אחת אחרי השנייה.
  Future<void> _queue = Future.value();

  /// המצב האחרון שהתבקש, גם אם עוד לא בוצע.
  bool _target = false;

  /// הפנס היה דולק לפני הסריקה, וצריך להחזיר אותו (FR-53.6).
  bool _owed = false;

  /// כל פעולה חדשה מקדמת אותו, וכך מבטלת הדלקה חוזרת שעוד רצה (FR-53.10).
  int _generation = 0;

  bool _opening = false;

  @override
  TorchStatus build() {
    _torch = ref.watch(torchProvider);
    unawaited(_check());
    return TorchStatus.unavailable;
  }

  Future<void> _check() async {
    try {
      final available = await _torch.isAvailable();
      if (available && ref.mounted) state = TorchStatus.off;
    } catch (_) {
      // בלי תשובה אין כפתור.
    }
  }

  /// לחיצה על הכפתור. מחזיר הודעה אם נכשלה, אחרת `null` (FR-53.15).
  Future<String?> toggle() async {
    if (state == TorchStatus.unavailable) return null;
    _cancelRestore();
    final on = !_target;
    if (await _set(on)) return null;
    return on ? torchOnFailed : torchOffFailed;
  }

  /// רקע ויציאה מהחשבון (FR-53.11, FR-53.13): מכבה, ולא מחזיר אחר כך.
  Future<void> off() {
    _cancelRestore();
    return _set(false, silent: true);
  }

  /// עוטף כל פתיחה של מסך הסריקה (FR-53.6 – FR-53.10): מכבה לפני [open],
  /// ומדליק אחריו אם היה דולק. ההדלקה לא מעכבת את התשובה. כשהפנס כבוי, [open]
  /// נקרא מיד.
  Future<T?> duringScan<T>(Future<T?> Function() open) async {
    // לחיצה כפולה בזמן שהפנס נכבה לא פותחת שתי מצלמות.
    if (_opening) return null;
    _generation++;
    if (!_owed && !_target) return open();
    _owed = true;
    _opening = true;
    await _set(false, silent: true);
    _opening = false;
    try {
      return await open();
    } finally {
      if (_owed) unawaited(_restore());
    }
  }

  Future<void> _restore() async {
    final generation = ++_generation;
    var waited = Duration.zero;
    for (final at in torchRestoreAt) {
      await Future<void>.delayed(at - waited);
      waited = at;
      if (!ref.mounted || generation != _generation) return;
      final done = await _set(true);
      if (generation != _generation) return;
      if (done) break;
    }
    _owed = false;
  }

  void _cancelRestore() {
    _generation++;
    _owed = false;
  }

  /// `false` אם נכשל. [silent]: כיבוי שנכשל נחשב כבוי. זה קורה כשמצלמה פתוחה,
  /// והיא ממילא מכבה את הפנס.
  Future<bool> _set(bool on, {bool silent = false}) {
    _target = on;
    final result = _queue.then((_) => _apply(on, silent));
    _queue = result;
    return result;
  }

  Future<bool> _apply(bool on, bool silent) async {
    // בקשה חדשה יותר כבר בתור, או שזה המצב ממילא.
    if (!ref.mounted || _target != on) return true;
    if ((state == TorchStatus.on) == on) return true;
    try {
      await (on ? _torch.turnOn() : _torch.turnOff());
    } catch (_) {
      if (!silent) {
        if (_target == on) _target = !on;
        return false;
      }
    }
    if (ref.mounted) state = on ? TorchStatus.on : TorchStatus.off;
    return true;
  }
}
