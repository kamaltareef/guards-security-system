import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/core/theme/app_theme.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/providers.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/patrol/patrol_controller.dart';
import 'package:guards_security_system/features/patrol/patrol_scanner.dart';
import 'package:guards_security_system/features/patrol/patrol_store.dart';
import 'package:guards_security_system/features/reports/outbox_store.dart';
import 'package:guards_security_system/features/reports/report_data.dart';
import 'package:guards_security_system/main.dart';

/// מריץ את כל האפליקציה מול שרת מדומה בלי השהיה. עם [idNumber] גם נכנס.
/// הרשת היא [MockNetwork] (`backend.network`), והתור והסיור הפעיל בזיכרון.
/// [clock] הוא השעה של השרת המדומה (ברירת המחדל: השעה האמיתית).
Future<MockBackend> pumpApp(
  WidgetTester tester, {
  String? idNumber,
  List<Override> overrides = const [],
  PatrolStore? patrolStore,
  DateTime Function()? clock,
  Set<MarkerKind> registeredMarkers = const {MarkerKind.start, MarkerKind.end},
  Widget Function(ValueChanged<String>)? cameraView,
}) async {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() => themeMode.value = ThemeMode.system);
  final network = MockNetwork();
  final backend = MockBackend(
    latency: Duration.zero,
    network: network,
    clock: clock,
    registeredMarkers: registeredMarkers,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        networkProvider.overrideWithValue(network),
        mockBackendProvider.overrideWithValue(backend),
        outboxStoreProvider.overrideWithValue(MemoryOutboxStore()),
        patrolStoreProvider.overrideWithValue(
          patrolStore ?? MemoryPatrolStore(),
        ),
        // אין מצלמה בבדיקות: סורקים בסריקה המדומה של גרסת הפיתוח.
        cameraViewProvider.overrideWithValue(
          cameraView ?? (_) => const SizedBox.expand(),
        ),
        ...overrides,
      ],
      child: const GuardsApp(),
    ),
  );
  await tester.pump();
  if (idNumber != null) {
    // ההשהיה של השרת המדומה היא טיימר, והוא מתקדם רק עם pump.
    final signIn = backend.signIn(idToEmail(idNumber), idToPassword(idNumber));
    await tester.pump(const Duration(milliseconds: 1));
    await signIn;
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 100));
  return backend;
}
