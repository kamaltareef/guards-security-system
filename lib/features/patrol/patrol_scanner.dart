import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import 'mock_checkpoints.dart';
import 'models.dart';

// המצלמה לסריקה (S-21, FR-44.5): מסגרת, הסבר ופנס. הקוד מזוהה לבד, בלי
// לחיצה. אותה מצלמה סורקת את ברקוד ההתחלה, הנקודות וברקוד הסיום.

/// בלי הרשאת מצלמה (FR-44.7).
const noCameraPermission =
    'בלי הרשאת מצלמה אי אפשר לסרוק. אפשר לאשר בהגדרות הטלפון.';
const noCamera = 'לא הצלחנו לפתוח את המצלמה.';

/// התמונה מהמצלמה. [onCode] מקבל כל קוד שזוהה. בבדיקות מוחלף (אין מצלמה).
final cameraViewProvider = Provider<Widget Function(ValueChanged<String>)>(
  (ref) =>
      (onCode) => _LiveCamera(onCode: onCode),
);

/// פותח את המצלמה. [onCode] מחליט מה לעשות בקוד: `null` משאיר את המצלמה
/// פתוחה (למשל אחרי הודעת שגיאה), וכל ערך אחר סוגר אותה ומוחזר מכאן.
Future<T?> openScanner<T extends Object>(
  BuildContext context, {
  required String hint,
  required Future<T?> Function(String code) onCode,
}) => Navigator.of(context).push<T>(
  MaterialPageRoute(
    builder: (_) => PatrolScanner<T>(hint: hint, onCode: onCode),
  ),
);

class PatrolScanner<T extends Object> extends ConsumerStatefulWidget {
  const PatrolScanner({super.key, required this.hint, required this.onCode});

  final String hint;
  final Future<T?> Function(String code) onCode;

  @override
  ConsumerState<PatrolScanner<T>> createState() => _PatrolScannerState<T>();
}

class _PatrolScannerState<T extends Object>
    extends ConsumerState<PatrolScanner<T>> {
  bool _busy = false;
  String? _last;
  DateTime? _lastAt;

  /// המצלמה מזהה את אותו קוד הרבה פעמים בשנייה: אותו קוד נבדק פעם אחת בכל
  /// שתי שניות, ורק כשהבדיקה הקודמת נגמרה.
  Future<void> _onCode(String code) async {
    final now = DateTime.now();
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
      final result = await widget.onCode(code);
      if (result != null && mounted) Navigator.of(context).pop(result);
    } finally {
      _busy = false;
      _lastAt = DateTime.now();
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = ref.watch(cameraViewProvider);
    return Scaffold(
      key: const Key('scanner'),
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          camera(_onCode),
          _Frame(hint: widget.hint),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _DarkButton(
                      key: const Key('scanner-close'),
                      text: 'סגירה',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                const Spacer(),
                if (kDebugMode) _FakeCodes(onCode: _onCode),
                const SizedBox(height: 24),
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

class _DarkButton extends StatelessWidget {
  const _DarkButton({super.key, required this.text, required this.onTap});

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

/// המצלמה עצמה (`mobile_scanner`), עם פנס ושגיאות הרשאה.
class _LiveCamera extends StatefulWidget {
  const _LiveCamera({required this.onCode});

  final ValueChanged<String> onCode;

  @override
  State<_LiveCamera> createState() => _LiveCameraState();
}

class _LiveCameraState extends State<_LiveCamera> {
  final _controller = MobileScannerController(formats: [BarcodeFormat.qrCode]);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _controller,
          onDetect: (capture) {
            for (final b in capture.barcodes) {
              final v = b.rawValue;
              if (v != null && v.isNotEmpty) {
                widget.onCode(v);
                return;
              }
            }
          },
          errorBuilder: (context, error) => ColoredBox(
            color: Colors.black,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? noCameraPermission
                      : noCamera,
                  key: const Key('scanner-error'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ValueListenableBuilder(
                valueListenable: _controller,
                builder: (context, state, _) {
                  if (state.torchState == TorchState.unavailable) {
                    return const SizedBox.shrink();
                  }
                  final on = state.torchState == TorchState.on;
                  return _DarkButton(
                    key: const Key('scanner-torch'),
                    text: on ? 'כיבוי פנס' : 'פנס',
                    onTap: _controller.toggleTorch,
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// בגרסת פיתוח: הקודים של האתר המדומה, כדי לבדוק בלי מדבקות מודפסות. כולל
/// קוד שלא של האתר, כדי לראות את ההודעה.
class _FakeCodes extends StatelessWidget {
  const _FakeCodes({required this.onCode});

  final ValueChanged<String> onCode;

  @override
  Widget build(BuildContext context) {
    Widget chip(String key, String label, String code) => Padding(
      padding: const EdgeInsets.all(3),
      child: _DarkButton(
        key: Key('fake-scan-$key'),
        text: label,
        onTap: () => onCode(code),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      child: Column(
        children: [
          const Text(
            'סריקה מדומה (פיתוח)',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              chip(
                'start',
                MarkerKind.start.label,
                mockMarkerCodes[MarkerKind.start]!,
              ),
              for (final e in mockCheckpointCodes.entries)
                chip(e.key, e.key, e.value),
              chip(
                'end',
                MarkerKind.end.label,
                mockMarkerCodes[MarkerKind.end]!,
              ),
              chip('unknown', 'קוד זר', 'NG1:NotOurSite000000000'),
            ],
          ),
        ],
      ),
    );
  }
}
