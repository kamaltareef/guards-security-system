import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import 'checkpoint_reader.dart';
import 'scan_feedback.dart';

export 'checkpoint_reader.dart' show CodeRead;
export 'qr_reader.dart' show cameraViewProvider, noCamera, noCameraPermission;
export 'scan_feedback.dart' show FeedbackKind, ScanVerdict;

// מסך הסריקה (S-21, FR-44.5): מסגרת והסבר מעל מה שהמקור מציג (היום המצלמה).
// הקוד מזוהה לבד, בלי לחיצה. אותו מסך סורק את ברקוד ההתחלה, הנקודות וברקוד
// הסיום, ומדבקה קיימת ב-S-23. הקריאות מגיעות רק דרך [CheckpointReader]
// (FR-44.16), כך ש-NFC יהיה מקור נוסף בלי שינוי כאן. גם המשוב (רטט וצליל,
// FR-52.13) מופעל רק כאן, ולכן כל מקור וכל מי שפותח את המסך מקבלים אותו.

/// פותח את מסך הסריקה. [onCode] מחליט מה לעשות בקוד, ומחזיר את המשוב ואת
/// התוצאה: בלי תוצאה המסך נשאר פתוח (למשל אחרי הודעת שגיאה), ותוצאה סוגרת
/// אותו ומוחזרת מכאן.
Future<T?> openScanner<T extends Object>(
  BuildContext context, {
  required String hint,
  required Future<ScanVerdict<T>> Function(CodeRead read) onCode,
}) => Navigator.of(context).push<T>(
  MaterialPageRoute(
    builder: (_) => PatrolScanner<T>(hint: hint, onCode: onCode),
  ),
);

class PatrolScanner<T extends Object> extends ConsumerStatefulWidget {
  const PatrolScanner({super.key, required this.hint, required this.onCode});

  final String hint;
  final Future<ScanVerdict<T>> Function(CodeRead read) onCode;

  @override
  ConsumerState<PatrolScanner<T>> createState() => _PatrolScannerState<T>();
}

class _PatrolScannerState<T extends Object>
    extends ConsumerState<PatrolScanner<T>> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // הצלילים נטענים כשהמסך נפתח, ולא בסריקה (FR-52.7).
    unawaited(ref.read(scanFeedbackProvider).prepare());
  }

  String? _last;
  DateTime? _lastAt;

  /// המקור (למשל המצלמה) מזהה את אותו קוד הרבה פעמים בשנייה: אותו קוד נבדק
  /// פעם אחת בכל שתי שניות, ורק כשהבדיקה הקודמת נגמרה.
  Future<void> _onRead(CodeRead read) async {
    final now = DateTime.now();
    final code = read.code;
    if (_busy) return;
    if (code == _last &&
        _lastAt != null &&
        now.difference(_lastAt!) < const Duration(seconds: 2)) {
      return;
    }
    _last = code;
    _lastAt = now;
    _busy = true;
    try {
      final verdict = await widget.onCode(read);
      // בלי לחכות: המשוב לא מעכב את ההודעה ואת הסגירה (FR-52.7).
      unawaited(ref.read(scanFeedbackProvider).play(verdict.kind));
      final result = verdict.result;
      if (result != null && mounted) Navigator.of(context).pop(result);
    } finally {
      _busy = false;
      _lastAt = DateTime.now();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reader = ref.watch(checkpointReaderProvider);
    return Scaffold(
      key: const Key('scanner'),
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          reader.view(_onRead),
          _Frame(hint: widget.hint),
          reader.controls(_onRead),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: ScannerButton(
                      key: const Key('scanner-close'),
                      text: 'סגירה',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// המסגרת באמצע, בצבע של האפליקציה, וההסבר מעליה (לא עליה).
class _Frame extends StatelessWidget {
  const _Frame({required this.hint});

  final String hint;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              border: Border.all(color: AppTokens.signal, width: 4),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          // ההסבר נגמר 20 פיקסלים מעל המסגרת.
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, c) => Stack(
                children: [
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: c.maxHeight / 2 + 125 + 20,
                    child: Text(
                      hint,
                      key: const Key('scanner-hint'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        shadows: [Shadow(blurRadius: 6)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
