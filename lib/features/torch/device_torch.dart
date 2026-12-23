import 'package:torch_light/torch_light.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'torch.dart';

/// הפנס בטלפון: `torch_light`, בלי לפתוח מצלמה. כל עוד הוא דולק המסך לא נכבה
/// לבד (`wakelock_plus`, FR-53.12), אחרת הטלפון ננעל והפנס נכבה באמצע ההליכה.
class DeviceTorch implements Torch {
  const DeviceTorch();

  @override
  Future<bool> isAvailable() => TorchLight.isTorchAvailable();

  @override
  Future<void> turnOn() async {
    await TorchLight.enableTorch();
    await _keepScreenOn(true);
  }

  @override
  Future<void> turnOff() async {
    try {
      await TorchLight.disableTorch();
    } finally {
      await _keepScreenOn(false);
    }
  }

  Future<void> _keepScreenOn(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {
      // הפנס עובד גם בלי זה.
    }
  }
}
