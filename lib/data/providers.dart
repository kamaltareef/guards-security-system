import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/map/models.dart';
import 'device_network.dart';
import 'mock/mock_backend.dart';
import 'repositories.dart';

// המקום היחיד שקובע מאיפה מגיעים הנתונים. כשיהיה Firebase מחליפים כאן את
// המימוש, והמסכים נשארים כמו שהם. בבדיקות מחליפים עם `overrideWithValue`.

/// הרשת של הטלפון. השרת המדומה "לא זמין" כשאין רשת, כמו Firestore.
final networkProvider = Provider<NetworkStatus>((ref) {
  final network = DeviceNetwork();
  ref.onDispose(network.dispose);
  return network;
});

/// `useOnline()`.
final onlineProvider = StreamProvider<bool>(
  (ref) => ref.watch(networkProvider).onlineChanges(),
);

final mockBackendProvider = Provider<MockBackend>(
  (ref) => MockBackend(network: ref.watch(networkProvider)),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final usersRepositoryProvider = Provider<UsersRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final mapRepositoryProvider = Provider<MapRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final reportsRepositoryProvider = Provider<ReportsRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final checklistRepositoryProvider = Provider<ChecklistRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final checkpointRepositoryProvider = Provider<CheckpointRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final patrolRepositoryProvider = Provider<PatrolRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final mapDataProvider = StreamProvider<MapData>(
  (ref) => ref.watch(mapRepositoryProvider).watchMap(),
);
