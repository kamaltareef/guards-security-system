import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/controls.dart';
import '../../core/widgets/icons.dart';
import '../../core/widgets/toast.dart';
import 'torch.dart';

/// כפתור הפנס (S-31), בכותרת ובדף הסיור. צהוב כשהפנס דולק. בטלפון בלי פנס
/// מי שמציג אותו לא מציג כלום ([TorchStatus.unavailable]).
class TorchButton extends ConsumerWidget {
  const TorchButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(torchControllerProvider) == TorchStatus.on;
    return GhostButton.icon(
      label: on ? 'כיבוי פנס' : 'הדלקת פנס',
      active: on,
      onPressed: () async {
        final problem = await ref
            .read(torchControllerProvider.notifier)
            .toggle();
        if (problem != null) toast(problem);
      },
      child: LineIcon(
        ShellIcons.torch,
        size: 20,
        color: on ? AppTokens.signalInk : context.tokens.ink,
      ),
    );
  }
}
