import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../data/profile.dart';
import 'checkpoint_register.dart';
import 'code_screen.dart';
import 'models.dart';
import 'patrol_controller.dart';

// הכרטיס "ברקודי הסיור" בלשונית הצ'ק ליסט, לקב"ט בלבד (S-26, FR-44.15):
// ברקוד התחלה וברקוד סיום, רשום או חסר. לחיצה פותחת את מסך הקוד (S-23).

const barcodesTitle = 'ברקודי הסיור';
const barcodesSubtitle = 'מתחילים ומסיימים כל סיור';

String markerRole(MarkerKind k) =>
    k == MarkerKind.start ? 'פותח את הסיור' : 'סוגר את הסיור';

class BarcodesCard extends ConsumerWidget {
  const BarcodesCard({super.key, required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final markers = ref.watch(markersProvider).value ?? const [];
    return Container(
      key: const Key('barcodes-card'),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  barcodesTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: t.ink,
                  ),
                ),
                Text(
                  barcodesSubtitle,
                  style: TextStyle(fontSize: 14, color: t.muted),
                ),
              ],
            ),
          ),
          for (final k in MarkerKind.values)
            _Row(
              kind: k,
              status: markerStatus(k, markers),
              onTap: () => openCodeScreen(
                context,
                profile: profile,
                target: MarkerTarget(k),
                subtitle: markerRole(k),
              ),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.kind, required this.status, required this.onTap});

  final MarkerKind kind;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Tappable(
      key: Key('barcode-${kind.value}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: t.line))),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kind.label,
                    style: TextStyle(fontWeight: FontWeight.w500, color: t.ink),
                  ),
                  Text(
                    markerRole(kind),
                    style: TextStyle(fontSize: 14, color: t.muted),
                  ),
                ],
              ),
            ),
            AppTag(
              status,
              key: Key('barcode-${kind.value}-status'),
              kind: status == codeRegistered ? TagKind.ok : TagKind.off,
            ),
          ],
        ),
      ),
    );
  }
}
