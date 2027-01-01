import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/providers.dart';
import 'package:guards_security_system/features/checklist/checklist_data.dart';
import 'package:guards_security_system/features/patrol/mock_checkpoints.dart';
import 'package:guards_security_system/features/patrol/models.dart';
import 'package:guards_security_system/features/patrol/patrol_controller.dart';
import 'package:guards_security_system/features/patrol/patrol_data.dart';
import 'package:guards_security_system/features/patrol/patrol_store.dart';
import 'package:guards_security_system/features/reports/outbox_store.dart';
import 'package:guards_security_system/features/reports/report_data.dart';

import 'contract/reports_contract.dart';

// שמירת סיור כשהתשובה לא הגיעה או שהאפליקציה נסגרה באמצע (FR-54.14).

// עם מיקרו-שניות, כמו שעון אמיתי.
final _now = DateTime(2026, 11, 4, 23, 0, 0, 123, 456);

typedef _Env = ({
  ProviderContainer container,
  MockBackend backend,
  MemoryPatrolStore store,
  PatrolController patrol,
});

Future<_Env> _env() async {
  final network = MockNetwork();
  final backend = MockBackend(
    latency: Duration.zero,
    network: network,
    clock: () => _now,
  );
  final store = MemoryPatrolStore();
  final c = ProviderContainer(
    overrides: [
      networkProvider.overrideWithValue(network),
      mockBackendProvider.overrideWithValue(backend),
      patrolStoreProvider.overrideWithValue(store),
      outboxStoreProvider.overrideWithValue(MemoryOutboxStore()),
      clockProvider.overrideWithValue(() => _now),
    ],
  );
  addTearDown(c.dispose);
  await signInAs(backend, guardId);
  final patrol = c.read(patrolControllerProvider.notifier);
  final problem = await patrol.start(
    guardProfile,
    code: mockMarkerCodes[MarkerKind.start]!,
    itemId: 'patrol',
  );
  expect(problem, isNull);
  for (final code in mockCheckpointCodes.values) {
    expect(await patrol.scan(code), isA<ScanOk>());
  }
  return (container: c, backend: backend, store: store, patrol: patrol);
}

void main() {
  test('closed after the server saved: ending again is fine, once', () async {
    final env = await _env();
    final file = await env.store.load();
    await env.patrol.finish();
    expect(env.backend.reportsOnServer, hasLength(1));

    // הקובץ לא הספיק להימחק, והאפליקציה נפתחה מחדש.
    await env.store.save(file!);
    expect(await env.patrol.restore(guardProfile), isNotNull);
    expect(await env.patrol.endNow(), PatrolEnd.saved);
    expect(env.container.read(patrolControllerProvider), isNull);
    expect(await env.store.load(), isNull);
    expect(env.backend.reportsOnServer, hasLength(1));
    expect(env.backend.checksOnServer, hasLength(1));
  });

  test('scan times are the same in the file and on the server', () async {
    final env = await _env();
    for (final s in (await env.store.load())!.scans) {
      expect(s.time, DateTime(2026, 11, 4, 23, 0, 0, 123));
    }
  });
}
