import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/map/models.dart';
import 'mock/mock_backend.dart';
import 'repositories.dart';

// המקום היחיד שקובע מאיפה מגיעים הנתונים. כשיהיה Firebase מחליפים כאן את
// המימוש, והמסכים נשארים כמו שהם. בבדיקות מחליפים עם `overrideWithValue`.

final mockBackendProvider = Provider<MockBackend>((ref) => MockBackend());

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final usersRepositoryProvider = Provider<UsersRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final mapRepositoryProvider = Provider<MapRepository>(
  (ref) => ref.watch(mockBackendProvider),
);

final mapDataProvider = StreamProvider<MapData>(
  (ref) => ref.watch(mapRepositoryProvider).watchMap(),
);
