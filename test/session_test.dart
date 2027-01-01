import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/core/ids.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/providers.dart';
import 'package:guards_security_system/data/repositories.dart';
import 'package:guards_security_system/features/auth/session.dart';
import 'package:guards_security_system/features/checklist/models.dart';
import 'package:guards_security_system/features/patrol/patrol_controller.dart';
import 'package:guards_security_system/features/patrol/patrol_store.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:guards_security_system/features/reports/outbox_store.dart';
import 'package:guards_security_system/features/reports/report_data.dart';

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 5));

OutboxEntry _entry() => OutboxEntry(
  id: 'queued1',
  guardUid: 'u-guard',
  type: ReportType.open,
  note: '',
  alarm: false,
  alarmMode: null,
  photos: [
    OutboxPhoto(bytes: Uint8List.fromList([1]), w: 1, h: 1),
  ],
  shift: '2026-11-04',
  clientTime: DateTime(2026, 11, 4, 23),
);

typedef _Env = ({
  ProviderContainer container,
  MockBackend backend,
  MemoryOutboxStore store,
});

/// [auth]: מחליף את Firebase Auth; בלי זה השרת המדומה.
Future<_Env> _env({
  AuthRepository Function(MockBackend)? auth,
  UsersRepository? users,
}) async {
  final network = MockNetwork();
  final backend = MockBackend(latency: Duration.zero, network: network);
  final store = MemoryOutboxStore();
  await store.put(_entry());
  final container = ProviderContainer(
    overrides: [
      networkProvider.overrideWithValue(network),
      mockBackendProvider.overrideWithValue(backend),
      outboxStoreProvider.overrideWithValue(store),
      patrolStoreProvider.overrideWithValue(MemoryPatrolStore()),
      if (auth != null) authRepositoryProvider.overrideWithValue(auth(backend)),
      if (users != null) usersRepositoryProvider.overrideWithValue(users),
    ],
  );
  addTearDown(container.dispose);
  await container.read(outboxProvider).ready;
  return (container: container, backend: backend, store: store);
}

Future<void> _signIn(MockBackend backend, String id) =>
    backend.signIn(idToEmail(id), idToPassword(id));

void main() {
  test('signed out, then ready with the profile', () async {
    final env = await _env();
    final seen = <Session>[];
    env.container.listen(sessionProvider, (_, next) {
      if (next.value case final s?) seen.add(s);
    }, fireImmediately: true);
    await _settle();
    expect(seen.single, isA<SignedOut>());

    await _signIn(env.backend, '000000026');
    await _settle();
    final ready = seen.last as SessionReady;
    expect(ready.profile.uid, 'u-guard');
    expect(ready.profile.isOfficer, isFalse);
  });

  test('signing out clears the queue and keeps the notice', () async {
    final env = await _env();
    await _signIn(env.backend, '000000026');
    await env.container.read(signOutProvider)('להתראות');
    expect(env.store.entries, isEmpty);
    expect(env.container.read(outboxProvider).entries, isEmpty);
    expect(env.container.read(noticeProvider), 'להתראות');
    expect(await env.backend.uidChanges().first, isNull);

    env.container.read(noticeProvider.notifier).clear();
    expect(env.container.read(noticeProvider), '');
  });

  test('signing out without a notice leaves the notice alone', () async {
    final env = await _env();
    await env.container.read(signOutProvider)();
    expect(env.container.read(noticeProvider), '');
  });

  test('the queue is cleared even when the sign-out itself fails', () async {
    final env = await _env(auth: _FailingSignOut.new);
    await _signIn(env.backend, '000000026');
    await expectLater(
      env.container.read(signOutProvider)(),
      throwsA(isA<AuthFailure>()),
    );
    expect(env.store.entries, isEmpty);
  });

  test('signing out deletes writes that were not sent (FR-54.15)', () async {
    final env = await _env();
    await _signIn(env.backend, '000000026');
    env.backend.serverReachable = false;
    env.backend
        .commitCheck(
          CheckWrite(
            shift: '2026-11-04',
            item: defaultTemplate.items.first,
            guardUid: 'u-guard',
            guardName: 'שומר לדוגמה',
            clientTime: DateTime(2026, 11, 4, 23),
          ),
        )
        .ignore();
    const now = Duration(milliseconds: 1);
    expect(await env.backend.settle(now), isFalse);
    await env.container.read(signOutProvider)();
    expect(await env.backend.settle(now), isTrue);
    env.backend.serverReachable = true;
    await _settle();
    expect(env.backend.checksOnServer, isEmpty);
  });

  test('a second sign-out during the first one changes nothing', () async {
    final env = await _env();
    await _signIn(env.backend, '000000026');
    final signOut = env.container.read(signOutProvider);
    await Future.wait([signOut(), signOut(noPermissionNotice)]);
    expect(env.container.read(noticeProvider), '');
    // ואחרי שהסתיימה, יציאה חדשה עובדת.
    await signOut('שוב');
    expect(env.container.read(noticeProvider), 'שוב');
  });

  test('a deactivated user is signed out with the notice', () async {
    final env = await _env();
    final seen = <Session>[];
    env.container.listen(sessionProvider, (_, next) {
      if (next.value case final s?) seen.add(s);
    }, fireImmediately: true);
    await _signIn(env.backend, '000000034'); // לא פעיל
    await _settle();
    expect(seen.whereType<SessionReady>(), isEmpty);
    expect(seen.last, isA<SignedOut>());
    expect(env.container.read(noticeProvider), inactiveNotice);
    expect(env.store.entries, isEmpty);
  });

  test('a forced sign-out that fails does not crash the app', () async {
    // שגיאה שלא נתפסת מפילה את הבדיקה.
    final env = await _env(auth: _FailingSignOut.new);
    env.container.listen(sessionProvider, (_, _) {});
    await _signIn(env.backend, '000000034');
    await _settle();
    expect(env.container.read(noticeProvider), inactiveNotice);
    expect(env.store.entries, isEmpty);
  });

  test('a profile that cannot be read signs out: no permission', () async {
    // מחובר ב-Auth, אבל ה-Rules דוחים את קריאת הפרופיל.
    final env = await _env(
      auth: (b) => _FixedUid(b, 'u-guard'),
      users: _DeniedUsers(),
    );
    env.container.listen(sessionProvider, (_, _) {});
    await _settle();
    expect(env.container.read(noticeProvider), noPermissionNotice);
    expect(env.store.entries, isEmpty);
  });
}

/// Auth שהיציאה ממנו נכשלת.
class _FailingSignOut implements AuthRepository {
  _FailingSignOut(this._inner);

  final MockBackend _inner;

  @override
  Stream<String?> uidChanges() => _inner.uidChanges();

  @override
  Future<void> signIn(String email, String password) =>
      _inner.signIn(email, password);

  @override
  Future<void> signOut() async =>
      throw const AuthFailure('auth/network-request-failed');

  @override
  Future<String> createAccount(String email, String password) =>
      _inner.createAccount(email, password);

  @override
  Future<String> accountUid(String email, String password) =>
      _inner.accountUid(email, password);
}

/// `users/{uid}` שהקריאה שלו נדחית.
class _DeniedUsers implements UsersRepository {
  @override
  Stream<Profile?> watchProfile(String uid) =>
      Stream.error(const DataFailure('permission-denied'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Auth שמדווח על משתמש מחובר, בלי קשר לשרת.
class _FixedUid extends _FailingSignOut {
  _FixedUid(super.inner, this.uid);

  final String uid;

  @override
  Stream<String?> uidChanges() => Stream.value(uid);

  @override
  Future<void> signOut() async {}
}
