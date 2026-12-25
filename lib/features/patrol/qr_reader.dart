import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'checkpoint_reader.dart';
import 'mock_checkpoints.dart';
import 'models.dart';

// קריאת קוד ב-QR דרך המצלמה (FR-44.5), המימוש היחיד של [CheckpointReader]
// בקורס (FR-44.16). הקוד מזוהה לבד, בלי לחיצה.

/// בלי הרשאת מצלמה (FR-44.7).
const noCameraPermission =
    'בלי הרשאת מצלמה אי אפשר לסרוק. אפשר לאשר בהגדרות הטלפון.';
const noCamera = 'לא הצלחנו לפתוח את המצלמה.';

/// התמונה מהמצלמה. [onCode] מקבל כל קוד שזוהה. בבדיקות מוחלף (אין מצלמה).
final cameraViewProvider = Provider<Widget Function(ValueChanged<String>)>(
  (ref) =>
      (onCode) => _LiveCamera(onCode: onCode),
);

/// QR: המצלמה ([camera]), ובגרסת פיתוח ([fakeCodes]) גם כפתורי סריקה מדומה
/// עם הקודים של האתר המדומה. כל קריאה יוצאת עם [ScanMethod.qr].
class QrCheckpointReader implements CheckpointReader {
  const QrCheckpointReader({required this.camera, this.fakeCodes = kDebugMode});

  final Widget Function(ValueChanged<String>) camera;
  final bool fakeCodes;

  @override
  ScanMethod get method => ScanMethod.qr;

  @override
  Widget view(ValueChanged<CodeRead> onRead) =>
      camera((code) => onRead(CodeRead(code, method)));

  /// בגרסת פיתוח: כפתורי הסריקה המדומה בתחתית, מעל המסגרת.
  @override
  Widget controls(ValueChanged<CodeRead> onRead) {
    if (!fakeCodes) return const SizedBox.shrink();
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: _FakeCodes(onCode: (code) => onRead(CodeRead(code, method))),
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
                  return ScannerButton(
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
      child: ScannerButton(
        key: Key('fake-scan-$key'),
        text: label,
        onTap: () => onCode(code),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
