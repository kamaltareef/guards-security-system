import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/profile.dart';
import '../../data/providers.dart';
import '../patrol/patrol_controller.dart';
import '../reports/report_data.dart';
import '../torch/torch.dart';

// `session.ts` (סעיף 5.4 במפרט): המשתמש המחובר, בזמן אמת. משתמש שהושבת מנותק מיד.

sealed class Session {
  const Session();
}

class SignedOut extends Session {
  const SignedOut();
}

class SessionReady extends Session {
  const SessionReady(this.profile);

  final Profile profile;
}

const inactiveNotice = 'המשתמש לא פעיל. לפרטים פנו לקב"ט.';
const noPermissionNotice = 'אין הרשאה. התחברו מחדש.';

/// ההודעה שמסך הכניסה מציג אחרי ניתוק (`pkh_notice`).
class NoticeNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String notice) => state = notice;

  void clear() => state = '';
}

final noticeProvider = NotifierProvider<NoticeNotifier, String>(
  NoticeNotifier.new,
);

/// `signOutAndClear(notice?)`: יציאה, כולל מחיקת תור הדיווחים מהטלפון. המטמון
/// של Firestore יימחק כאן כשיהיה Firebase.
///
/// סיור פעיל מסתיים קודם (FR-43.10). התור והסיור נמחקים גם אם היציאה עצמה
/// נכשלה, כדי שדיווחים ותמונות של המשתמש לא יישארו בטלפון.
Future<void> signOutAndClear(Ref ref, [String? notice]) async {
  if (notice != null) ref.read(noticeProvider.notifier).set(notice);
  // לפני ההמתנה לשרת, ובלי לעכב את היציאה (FR-53.13).
  unawaited(ref.read(torchControllerProvider.notifier).off());
  final outbox = ref.read(outboxProvider);
  // סיור פעיל מסתיים לפני היציאה, כל עוד יש בשם מי לכתוב (FR-43.10).
  await ref.read(patrolControllerProvider.notifier).endForSignOut();
  try {
    await ref.read(authRepositoryProvider).signOut();
  } finally {
    await outbox.clear();
    try {
      await ref.read(patrolStoreProvider).clear();
    } catch (_) {}
  }
}

/// ניתוק שהמערכת יוזמת (משתמש שהושבת, אין הרשאה). אין מי שיטפל בשגיאה, ולכן
/// היא לא יוצאת מכאן.
void _forceSignOut(Ref ref, String notice) {
  unawaited(signOutAndClear(ref, notice).catchError((Object _) {}));
}

final signOutProvider = Provider<Future<void> Function([String? notice])>(
  (ref) =>
      ([notice]) => signOutAndClear(ref, notice),
);

/// `useSession()`. בטעינה ה-provider עוד בלי ערך (`loading`).
final sessionProvider = StreamProvider<Session>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final users = ref.watch(usersRepositoryProvider);
  return _switchMap(auth.uidChanges(), (uid) {
    if (uid == null) return Stream.value(const SignedOut());
    return users
        .watchProfile(uid)
        .transform(
          StreamTransformer<Profile?, Session>.fromHandlers(
            handleData: (profile, sink) {
              if (profile == null || !profile.active) {
                _forceSignOut(ref, inactiveNotice);
              } else {
                sink.add(SessionReady(profile));
              }
            },
            handleError: (_, _, _) => _forceSignOut(ref, noPermissionNotice),
          ),
        );
  });
});

/// כמו `onAuthStateChanged` שבתוכו `onSnapshot`: כל uid חדש מבטל את ההאזנה הקודמת.
Stream<R> _switchMap<T, R>(Stream<T> source, Stream<R> Function(T) inner) {
  StreamSubscription<T>? outerSub;
  StreamSubscription<R>? innerSub;
  late final StreamController<R> controller;
  controller = StreamController<R>(
    onListen: () {
      outerSub = source.listen(
        (value) {
          innerSub?.cancel();
          innerSub = inner(value)
              .listen(controller.add, onError: controller.addError);
        },
        onError: controller.addError,
        onDone: controller.close,
      );
    },
    onCancel: () async {
      await innerSub?.cancel();
      await outerSub?.cancel();
    },
  );
  return controller.stream;
}
