import 'package:flutter/painting.dart' show ImageProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/map/models.dart';
import '../features/patrol/models.dart';
import 'device_network.dart';
import 'backend.dart';
import 'firebase/firebase_auth_repository.dart';
import 'firebase/firestore_checklist_repository.dart';
import 'firebase/firestore_checkpoint_repository.dart';
import 'firebase/firestore_map_repository.dart';
import 'firebase/firestore_reports_repository.dart';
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
  (ref) => ref.watch(_notOnFirebaseYet),
);

/// המשתמש המחובר. מאזין שנשאר פתוח אחרי היציאה נדחה בשרת ולא חוזר, ולכן
/// נתונים שמשותפים לכל האפליקציה נטענים מחדש לכל משתמש.
final uidProvider = StreamProvider<String?>(
  (ref) => ref.watch(authRepositoryProvider).uidChanges(),
);

extension PerUser on Ref {
  /// טוען את ה-provider מחדש כשמשתמש אחר נכנס.
  void reloadPerUser() => watch(uidProvider.select((uid) => uid.value));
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
