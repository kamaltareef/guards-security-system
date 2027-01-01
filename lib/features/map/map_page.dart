import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/providers.dart';
import 'map_view.dart';

/// `MapView` (סעיף 5.5): טעינה ושגיאה, ואחר כך המפה עצמה (`SiteMapView`).
class MapPage extends ConsumerWidget {
  const MapPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final map = ref.watch(mapReadyProvider);
    if (map.value case final m?) return MapView(data: m.data, image: m.image);
    return _MapMessage(
      map.hasError
          ? 'לא הצלחנו לטעון את המפה. בדקו את החיבור ונסו שוב.'
          : 'טוען מפה…',
    );
  }
}

/// סרגל עם הכותרת "מפה" וההודעה, ומתחתיו רקע המפה.
class _MapMessage extends StatelessWidget {
  const _MapMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border(bottom: BorderSide(color: t.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              SizedBox(
                height: 38,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'מפה',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: t.ink,
                    ),
                  ),
                ),
              ),
              Text(message, style: TextStyle(fontSize: 14, color: t.muted)),
            ],
          ),
        ),
        const Expanded(child: ColoredBox(color: AppTokens.mapBackground)),
      ],
    );
  }
}
