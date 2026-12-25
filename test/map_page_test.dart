import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/theme/app_theme.dart';
import 'package:guards_security_system/data/providers.dart';
import 'package:guards_security_system/features/map/map_page.dart';
import 'package:guards_security_system/features/map/map_view.dart';
import 'package:guards_security_system/features/map/mock_map_data.dart';
import 'package:guards_security_system/features/map/models.dart';

// לשונית המפה לפני שהנתונים הגיעו: טעינה ושגיאה.

Future<void> _pump(WidgetTester tester, Override map) async {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [map],
      child: MaterialApp(
        theme: lightTheme,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: MapPage()),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('while loading: "טוען מפה…", without the map', (tester) async {
    final never = StreamController<MapData>();
    addTearDown(never.close);
    await _pump(tester, mapDataProvider.overrideWith((ref) => never.stream));
    expect(find.text('מפה'), findsOneWidget);
    expect(find.text('טוען מפה…'), findsOneWidget);
    expect(find.byType(MapView), findsNothing);

    // הנתונים מגיעים: המפה מחליפה את ההודעה.
    never.add(mockMapData);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('טוען מפה…'), findsNothing);
    expect(find.byType(MapView), findsOneWidget);
  });

  testWidgets('a load error shows the message', (tester) async {
    // `Error` ולא `Exception`: Riverpod לא מנסה שוב, ולא נשאר טיימר.
    await _pump(
      tester,
      mapDataProvider.overrideWith((ref) => Stream.error(StateError('x'))),
    );
    await tester.pump();
    expect(
      find.text('לא הצלחנו לטעון את המפה. בדקו את החיבור ונסו שוב.'),
      findsOneWidget,
    );
    expect(find.byType(MapView), findsNothing);
  });
}
