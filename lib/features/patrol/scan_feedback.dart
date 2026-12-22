import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'checkpoint_register.dart';
import 'device_scan_feedback.dart';
import 'patrol_data.dart';

// משוב בסריקה (FR-52, PRD-scan-feedback): לכל קוד שמסך הסריקה בודק, רטט וצליל
// באחת משלוש קבוצות. כאן הלוגיקה, בלי תצוגה ובלי תוספים: הקבוצות, מה מסך
// הסריקה מקבל ([ScanVerdict]), ואיזו קבוצה כל תוצאה מקבלת. המשוב מופעל רק
// במסך הסריקה (FR-52.13), דרך [ScanFeedback].

/// הקבוצות (FR-52.1).
enum FeedbackKind {
  /// משהו נשמר או התקדם, או שהנקודה כבר רשומה בסיור.
  ok,

  /// הקוד שלנו ובמקום, אבל לא קרה כלום ואין נזק.
  notice,

  /// הקוד לא יכול להיקלט כאן, או שהפעולה נכשלה.
  reject,
}

/// דפוס הרטט, באלפיות שנייה: המתנה, רטט, המתנה, רטט… (FR-52.4).
const vibrationPatterns = <FeedbackKind, List<int>>{
  FeedbackKind.ok: [0, 80],
  FeedbackKind.notice: [0, 60, 100, 60],
  FeedbackKind.reject: [0, 400],
};

/// קובץ הצליל בנכסים (FR-52.5), יחסית ל-`assets/`.
const soundAssets = <FeedbackKind, String>{
  FeedbackKind.ok: 'sounds/scan_ok.wav',
  FeedbackKind.notice: 'sounds/scan_notice.wav',
  FeedbackKind.reject: 'sounds/scan_reject.wav',
};

/// מה מחזיר `onCode` של מסך הסריקה: איזה משוב, ו-[result] שאיתו המסך נסגר
/// (`null`: נשאר פתוח, למשל אחרי הודעת שגיאה).
@immutable
class ScanVerdict<T extends Object> {
  const ScanVerdict(this.kind, [this.result]);

  /// נשאר במצלמה.
  const ScanVerdict.stay(this.kind) : result = null;

  final FeedbackKind kind;
  final T? result;

  @override
  bool operator ==(Object other) =>
      other is ScanVerdict && other.kind == kind && other.result == result;

  @override
  int get hashCode => Object.hash(kind, result);

  @override
  String toString() => 'ScanVerdict(${kind.name}, $result)';
}

/// ההודעות שאינן דחייה (FR-52.2). כל הודעה אחרת היא דחייה.
FeedbackKind feedbackForMessage(String message) {
  // השומר שכח שסרק: הנקודה רשומה, והוא ממשיך (Q-FB-1).
  if (message == scanAgain) return FeedbackKind.ok;
  if (message == scanAlreadyStarted ||
      message == scanStartFirst ||
      message.startsWith(missingPrefix)) {
    return FeedbackKind.notice;
  }
  return FeedbackKind.reject;
}

/// סריקה בסיור הפעיל (FR-52.2). ה-`switch` ממצה: תוצאה חדשה בלי קבוצה לא
/// מתקמפלת (FR-52.3).
FeedbackKind feedbackForScan(ScanOutcome outcome) => switch (outcome) {
  ScanOk() => FeedbackKind.ok,
  ScanSaved() => FeedbackKind.ok,
  // הבקר הופך את ScanEnd לשמירה או ל"חסרות", ולכן לא אמור להגיע לכאן.
  ScanEnd() => FeedbackKind.notice,
  ScanError(:final message) => feedbackForMessage(message),
};

/// סריקה לפני ההתחלה: `null` = הסיור התחיל, ואחרת ההודעה (FR-52.2).
FeedbackKind feedbackForStart(String? problem) =>
    problem == null ? FeedbackKind.ok : feedbackForMessage(problem);

/// רישום מדבקה ב-S-23 (FR-52.2): אפשר לרשום, או כפילות וקוד לא תקין.
FeedbackKind feedbackForRegister(RegisterOutcome outcome) => switch (outcome) {
  RegisterOk() => FeedbackKind.ok,
  RegisterError() => FeedbackKind.reject,
};

/// מפעיל רטט וצליל. מסך הסריקה קורא ל-[prepare] כשהוא נפתח, ול-[play] על כל
/// קוד שנבדק, בלי לחכות (FR-52.7). שגיאות נבלעות בפנים.
abstract interface class ScanFeedback {
  Future<void> prepare();

  Future<void> play(FeedbackKind kind);
}

/// המשוב שפועל: בטלפון רטט וצליל ([DeviceScanFeedback]). בבדיקות מחליפים
/// במשוב מדומה שרושם את הקבוצות (FR-52.14).
final scanFeedbackProvider = Provider<ScanFeedback>((ref) {
  final f = DeviceScanFeedback();
  ref.onDispose(f.dispose);
  return f;
});
