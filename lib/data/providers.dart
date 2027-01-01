import 'package:flutter/painting.dart' show ImageProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/map/models.dart';
import '../features/patrol/models.dart';
import 'device_network.dart';
import 'backend.dart';
import 'firebase/firebase_auth_repository.dart';
import 'firebase/firestore_cache.dart';
import 'firebase/firestore_checklist_repository.dart';
import 'firebase/firestore_checkpoint_repository.dart';
import 'firebase/firestore_map_repository.dart';
import 'firebase/firestore_patrol_repository.dart';
import 'firebase/firestore_reports_repository.dart';
import 'firebase/firebase_setup_repository.dart';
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

final setupRepositoryProvider = Provider<SetupRepository>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirebaseSetupRepository(),
  },
);

final mapRepositoryProvider = Provider<MapRepository>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirestoreMapRepository(),
  },
);

final reportsRepositoryProvider = Provider<ReportsRepository>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirestoreReportsRepository(),
  },
);

final checklistRepositoryProvider = Provider<ChecklistRepository>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirestoreChecklistRepository(),
  },
);

final checkpointRepositoryProvider = Provider<CheckpointRepository>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirestoreCheckpointRepository(),
  },
);

final patrolRepositoryProvider = Provider<PatrolRepository>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirestorePatrolRepository(),
  },
);

final localCacheProvider = Provider<LocalCache>(
  (ref) => switch (ref.watch(backendProvider)) {
    Backend.mock => ref.watch(mockBackendProvider),
    _ => FirestoreCache(),
  },
);

/// המשתמש המחובר. מאזין שנשאר פתוח אחרי היציאה נדחה בשרת ולא חוזר, ולכן
/// נתונים שמשותפים לכל האפליקציה נטענים מחדש לכל משתמש.
final uidProvider = StreamProvider<String?>(
  (ref) => ref.watch(authRepositoryProvider).uidChanges(),
);

/// מתקדם אחרי כל יציאה: המטמון נמחק, והמאזינים שהיו פתוחים כבר לא מקבלים
/// כלום. בלי זה, כניסה חוזרת של אותו משתמש הייתה נשארת עם מאזינים כאלה.
class CacheEpoch extends Notifier<int> {
  @override
  int build() => 0;

  void next() => state++;
}

final cacheEpochProvider = NotifierProvider<CacheEpoch, int>(CacheEpoch.new);

extension PerUser on Ref {
  /// טוען את ה-provider מחדש אחרי יציאה, וכשמשתמש אחר נכנס.
  void reloadPerUser() {
    watch(cacheEpochProvider);
    watch(uidProvider.select((uid) => uid.value));
  }
}

final mapDataProvider = StreamProvider<MapData>((ref) {
  ref.reloadPerUser();
  return ref.watch(mapRepositoryProvider).watchMap();
});

/// תמונת המפה (FR-54.12). אם הטעינה נכשלה, מנסים שוב כשהקליטה חוזרת.
final mapImageProvider = FutureProvider<ImageProvider>((ref) async {
  final map = ref.watch(mapRepositoryProvider);
  final path = await ref.watch(
    mapDataProvider.selectAsync((data) => data.site.image),
  );
  try {
    return await map.loadMapImage(path);
  } catch (_) {
    if (!ref.mounted) rethrow;
    ref.listen(onlineProvider, (before, now) {
      if (before?.value == false && now.value == true) ref.invalidateSelf();
    });
    rethrow;
  }
});

/// המפה מוכנה לתצוגה: הנתונים והתמונה יחד.
final mapReadyProvider =
    Provider<AsyncValue<({MapData data, ImageProvider image})>>((ref) {
      final data = ref.watch(mapDataProvider);
      final image = ref.watch(mapImageProvider);
      if ((data.value, image.value) case (final d?, final i?)) {
        return AsyncData((data: d, image: i));
      }
      for (final v in [data, image]) {
        if (v.hasError) return AsyncError(v.error!, v.stackTrace!);
      }
      return const AsyncLoading();
    });
