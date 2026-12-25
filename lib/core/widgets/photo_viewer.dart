import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// `PhotoViewer` (סעיף 11 בהשלמות): תמונה על כל המסך, על רקע שחור 92%, בלי
/// אנימציה ובלי זום. לחיצה בכל מקום סוגרת, גם על התמונה. זה מסך משלו, ולכן
/// "חזרה" סוגרת רק אותו ולא את הכרטיס שמתחתיו (פער 23).
Future<void> showPhotoViewer(BuildContext context, Uint8List bytes) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, _, _) => _PhotoViewer(bytes),
    ),
  );
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer(this.bytes);

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('photo-viewer'),
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(),
      child: ColoredBox(
        color: AppTokens.photoBackdrop,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  semanticLabel: 'תמונה מוגדלת',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
