import 'package:material_ui/material_ui.dart';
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
import 'package:guards_security_system/features/patrol/scan_feedback.dart';
import 'package:guards_security_system/features/reports/outbox_store.dart';
import 'package:guards_security_system/features/reports/report_data.dart';
import 'package:guards_security_system/features/torch/torch.dart';
import 'package:guards_security_system/main.dart';

/// משוב מדומה בסריקה (FR-52.14): רושם את הקבוצות, בלי רטט וצליל.
class RecordingScanFeedback implements ScanFeedback {
  final played = <FeedbackKind>[];
  int prepared = 0;

  @override
  Future<void> prepare() async => prepared++;

  @override
  Future<void> play(FeedbackKind kind) async => played.add(kind);
}

/// פנס מדומה (FR-53): רושם כל ניסיון לפי הסדר. [failOn] הוא מספר ההדלקות
/// הבאות שייכשלו (מצלמה שעוד לא השתחררה), ו-[failOff] מכשיל כל כיבוי.
class RecordingTorch implements Torch {
  RecordingTorch({this.available = true, this.failOn = 0});

  final bool available;
  int failOn;
  bool failOff = false;
  bool lit = false;
  final calls = <String>[];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> turnOn() async {
    if (failOn > 0) {
      failOn--;
      calls.add('on failed');
      throw Exception('camera in use');
    }
    calls.add('on');
    lit = true;
  }

  @override
  Future<void> turnOff() async {
    if (failOff) {
      calls.add('off failed');
      throw Exception('camera in use');
    }
    calls.add('off');
    lit = false;
  }
}

/// מריץ את כל האפליקציה מול שרת מדומה בלי השהיה. עם [idNumber] גם נכנס.
/// הרשת היא [MockNetwork] (`backend.network`), והתור והסיור הפעיל בזיכרון.
/// [clock] הוא השעה של השרת המדומה (ברירת המחדל: השעה האמיתית). [feedback]
/// מקבל את המשוב בסריקה (ברירת המחדל: משוב מדומה שאיש לא בודק). [torch] הוא
/// הפנס (ברירת המחדל: פנס מדומה שעובד).
Future<MockBackend> pumpApp(
  WidgetTester tester, {
  String? idNumber,
  List<Override> overrides = const [],
  PatrolStore? patrolStore,
  DateTime Function()? clock,
  Set<MarkerKind> registeredMarkers = const {MarkerKind.start, MarkerKind.end},
  Widget Function(ValueChanged<String>)? cameraView,
  ScanFeedback? feedback,
  Torch? torch,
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
        // בלי רטט וצליל בבדיקות. [feedback] רושם את הקבוצות.
        scanFeedbackProvider.overrideWithValue(
          feedback ?? RecordingScanFeedback(),
        ),
        torchProvider.overrideWithValue(torch ?? RecordingTorch()),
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
