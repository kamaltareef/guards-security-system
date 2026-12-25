import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/icons.dart';
import 'models.dart';
import 'qr_reader.dart';

// תשתית לקריאת קוד של נקודת ביקורת (FR-44.16, T3.1). מסך הסריקה (S-21) ורישום
// מדבקה קיימת (S-23) מקבלים קריאות רק דרך [CheckpointReader], ולא יודעים מאיפה
// הן באו. היום יש מימוש אחד, QR ([QrCheckpointReader]). NFC יהיה מימוש נוסף של
// אותו ממשק, ו-[checkpointReaderProvider] יבחר בו, בלי לשנות את הסיור: התוכן
// בתג זהה לקוד ב-QR (FR-44.3), והסריקה נשמרת עם `method` שכבר מכיר `nfc`.

/// קוד שנקרא, ואיך ([ScanMethod]). הזיהוי הוא לפי התוכן בלבד (hash).
@immutable
class CodeRead {
  const CodeRead(this.code, this.method);

  final String code;
  final ScanMethod method;

  @override
  bool operator ==(Object other) =>
      other is CodeRead && other.code == code && other.method == method;

  @override
  int get hashCode => Object.hash(code, method);

  @override
  String toString() => 'CodeRead($code, ${method.value})';
}

/// מקור של קריאות קוד. [view] הוא מה שמוצג במסך הסריקה מתחת למסגרת ולהסבר
/// (למשל המצלמה), ו-[controls] מעליהם (למשל הסריקה המדומה). שניהם קוראים
/// ל-onRead על כל קוד שזוהה. מסך הסריקה מסנן קריאות חוזרות של אותו קוד.
abstract interface class CheckpointReader {
  /// איך הקריאות של המקור הזה נשמרות בסריקה.
  ScanMethod get method;

  Widget view(ValueChanged<CodeRead> onRead);

  /// מעל המסגרת. בלי כלום: `SizedBox.shrink()`.
  Widget controls(ValueChanged<CodeRead> onRead);
}

/// המקור שפועל. בינתיים QR בלבד (בקורס אין NFC, FR-44.16). בבדיקות מחליפים
/// את המצלמה ב-`cameraViewProvider`, או את כל המקור כאן.
final checkpointReaderProvider = Provider<CheckpointReader>(
  (ref) => QrCheckpointReader(camera: ref.watch(cameraViewProvider)),
);

/// כפתור כהה מעל התמונה במסך הסריקה (סגירה, סריקה מדומה).
class ScannerButton extends StatelessWidget {
  const ScannerButton({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: ColoredBox(
        color: const Color(0x99000000),
        child: Tappable(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Text(
              text,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
        ),
      ),
    );
  }
}

/// כפתור הפנס במסך הסריקה: עיגול עם סימן פנס, בלי טקסט גלוי (בקשת המשתמש).
/// צהוב כשהפנס דולק, כמו הכפתור בכותרת. התווית לקורא מסך.
class ScannerTorchButton extends StatelessWidget {
  const ScannerTorchButton({super.key, required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: on ? 'כיבוי פנס' : 'הדלקת פנס',
      child: Tappable.circle(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? AppTokens.signal : const Color(0x99000000),
          ),
          child: LineIcon(
            ShellIcons.torch,
            size: 24,
            color: on ? AppTokens.signalInk : Colors.white,
          ),
        ),
      ),
    );
  }
}
