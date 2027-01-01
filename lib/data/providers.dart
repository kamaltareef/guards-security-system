import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/map/models.dart';
import '../features/patrol/models.dart';
import 'device_network.dart';
import 'backend.dart';
import 'firebase/firebase_auth_repository.dart';
import 'firebase/firestore_users_repository.dart';
import 'mock/mock_backend.dart';
import 'repositories.dart';

// המקום היחיד שקובע מאיפה מגיעים הנתונים (`Backend`). המסכים לא יודעים מה
// נבחר. בבדיקות מחליפים עם `overrideWithValue`.

final backendProvider = Provider<Backend>((ref) => Backend.fromEnvironment());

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

/// `--dart-define=NG_MOCK_NO_START=true`: האתר המדומה בלי ברקוד התחלה רשום,
/// כדי לבדוק בטלפון את FR-44.15.
const _noStartMarker = bool.fromEnvironment('NG_MOCK_NO_START');

final mockBackendProvider = Provider<MockBackend>(
  (ref) => MockBackend(
    network: ref.watch(networkProvider),
    registeredMarkers: _noStartMarker
        ? const {MarkerKind.end}
        : const {MarkerKind.start, MarkerKind.end},
  ),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirebaseAuthRepository(),
  },
);

final usersRepositoryProvider = Provider<UsersRepository>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirestoreUsersRepository(),
  },
);

/// זמני, עד D5: ממשק שעוד אין לו מימוש של Firebase. מול האמולטור ממשיכים עם
/// השרת המדומה, בשם מי שמחובר ב-Firebase. בפרויקט האמיתי עוצרים, כדי שנתונים
/// מדומים לא ייראו כמו אמיתיים.
final _notOnFirebaseYet = Provider<MockBackend>((ref) {
  final mock = ref.watch(mockBackendProvider);
  switch (ref.watch(backendProvider)) {
    case Backend.mock:
      break;
    case Backend.emulator:
      final sub = ref
          .watch(authRepositoryProvider)
          .uidChanges()
          .listen(mock.actAs);
      ref.onDispose(sub.cancel);
    case Backend.firebase:
      throw StateError('החלק הזה עוד לא מחובר ל-Firebase.');
  }
  return mock;
});

final mapRepositoryProvider = Provider<MapRepository>(
  (ref) => ref.watch(_notOnFirebaseYet),
);

final reportsRepositoryProvider = Provider<ReportsRepository>(
  (ref) => ref.watch(_notOnFirebaseYet),
);

final checklistRepositoryProvider = Provider<ChecklistRepository>(
  (ref) => ref.watch(_notOnFirebaseYet),
);

final checkpointRepositoryProvider = Provider<CheckpointRepository>(
  (ref) => ref.watch(_notOnFirebaseYet),
);

final patrolRepositoryProvider = Provider<PatrolRepository>(
  (ref) => ref.watch(_notOnFirebaseYet),
);

final mapDataProvider = StreamProvider<MapData>(
  (ref) => ref.watch(mapRepositoryProvider).watchMap(),
);
