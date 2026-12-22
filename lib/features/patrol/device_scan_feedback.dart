import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:vibration/vibration.dart';

import 'scan_feedback.dart';

// המשוב בטלפון (FR-52.4 – FR-52.7): רטט עם `vibration` וצליל עם `audioplayers`.
// הצליל פועל תמיד, גם במצב רטט ושקט (Q-FB-4): באנדרואיד בזרם המדיה, וב-iOS
// בקטגוריה `playback`, ובשניהם בלי לעצור מוזיקה (מתערבב). העוצמה היא עוצמת
// המדיה של הטלפון (FR-52.11).

/// זרם המדיה, בלי audio focus (אנדרואיד); `playback` עם `mixWithOthers` (iOS).
final scanAudioContext = AudioContextConfig(
  focus: AudioContextConfigFocus.mixWithOthers,
).build();

class DeviceScanFeedback implements ScanFeedback {
  final _players = <FeedbackKind, AudioPlayer>{};
  Future<void>? _prepared;
  bool? _hasVibrator;

  /// טוען את שלושת הצלילים פעם אחת (FR-52.7). קריאה נוספת מחכה לראשונה.
  @override
  Future<void> prepare() => _prepared ??= _load();

  Future<void> _load() async {
    for (final kind in FeedbackKind.values) {
      try {
        final p = AudioPlayer(playerId: 'scan-${kind.name}');
        await p.setAudioContext(scanAudioContext);
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setSource(AssetSource(soundAssets[kind]!));
        _players[kind] = p;
      } catch (_) {
        // בלי הצליל הזה: נשארים הרטט וההודעה.
      }
    }
    try {
      _hasVibrator = await Vibration.hasVibrator();
    } catch (_) {
      _hasVibrator = false;
    }
  }

  @override
  Future<void> play(FeedbackKind kind) async {
    await prepare();
    await Future.wait([_sound(kind), _vibrate(kind)]);
  }

  Future<void> _sound(FeedbackKind kind) async {
    final p = _players[kind];
    if (p == null) return;
    try {
      await p.stop();
      await p.resume();
    } catch (_) {
      // שגיאה בצליל לא עוצרת את הסריקה (FR-52.7).
    }
  }

  Future<void> _vibrate(FeedbackKind kind) async {
    if (_hasVibrator != true) return;
    try {
      await Vibration.vibrate(pattern: vibrationPatterns[kind]!);
    } catch (_) {
      // טלפון בלי רטט, או שהמערכת חסמה.
    }
  }

  void dispose() {
    for (final p in _players.values) {
      unawaited(p.dispose().catchError((Object _) {}));
    }
    _players.clear();
  }
}
