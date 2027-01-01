import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/backend.dart';
import 'package:guards_security_system/data/firebase/convert.dart';
import 'package:guards_security_system/data/firebase/firestore_users_repository.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/data/profile.dart';
import 'package:guards_security_system/data/providers.dart';
import 'package:guards_security_system/data/repositories.dart';

void main() {
  group('which backend (FR-54.1, FR-54.2)', () {
    test('the mock is the default, and a typo stops', () {
      expect(Backend.fromEnvironment(), Backend.mock);
      expect(Backend.parse('emulator'), Backend.emulator);
      expect(Backend.parse('firebase'), Backend.firebase);
      expect(() => Backend.parse('Firebase'), throwsStateError);
      expect(() => Backend.parse(''), throwsStateError);
    });

    test('by default every repository is the mock', () {
      final c = ProviderContainer(
        overrides: [networkProvider.overrideWithValue(MockNetwork())],
      );
      addTearDown(c.dispose);
      for (final r in [
        c.read(authRepositoryProvider),
        c.read(usersRepositoryProvider),
        c.read(mapRepositoryProvider),
        c.read(reportsRepositoryProvider),
        c.read(checklistRepositoryProvider),
        c.read(checkpointRepositoryProvider),
        c.read(patrolRepositoryProvider),
        c.read(localCacheProvider),
      ]) {
        expect(r, isA<MockBackend>());
      }
    });

    test('firebase without config stops and names what is missing', () {
      expect(
        () => FirebaseConfig.of(Backend.firebase),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('FIREBASE_API_KEY'),
              contains('FIREBASE_PROJECT_ID'),
            ),
          ),
        ),
      );
      const full = FirebaseConfig(
        apiKey: 'a',
        appId: 'b',
        messagingSenderId: 'c',
        projectId: 'd',
      );
      expect(FirebaseConfig.of(Backend.firebase, environment: full), full);
    });

    test('the emulator can only reach a demo project', () {
      expect(
        FirebaseConfig.of(Backend.emulator).projectId,
        startsWith('demo-'),
      );
    });

    test('the real project never shows mock data', () {
      final c = ProviderContainer(
        overrides: [
          networkProvider.overrideWithValue(MockNetwork()),
          backendProvider.overrideWithValue(Backend.firebase),
        ],
      );
      addTearDown(c.dispose);
      // בלי אתחול של Firebase כל ממשק עוצר, ואף אחד לא חוזר לשרת המדומה.
      for (final p in [
        authRepositoryProvider,
        usersRepositoryProvider,
        mapRepositoryProvider,
        reportsRepositoryProvider,
        checklistRepositoryProvider,
        checkpointRepositoryProvider,
        patrolRepositoryProvider,
        localCacheProvider,
      ]) {
        expect(
          () => c.read<Object>(p),
          throwsA(predicate((Object e) => '$e'.contains('core/no-app'))),
        );
      }
    });
  });

  group('conversion', () {
    final at = DateTime(2027, 1, 1, 22, 30, 5, 123);
    final bytes = Uint8List.fromList([1, 2, 255]);

    test('dates and bytes, at any depth, there and back', () {
      final doc = <String, Object?>{
        'at': at,
        'data': bytes,
        'name': 'שער',
        'n': 3,
        'none': null,
        'scans': [
          {'t': at, 'method': 'qr'},
        ],
      };
      final stored = docTo(doc);
      expect(stored['at'], Timestamp.fromDate(at));
      expect(stored['data'], Blob(bytes));
      expect(((stored['scans']! as List).single as Map)['t'], isA<Timestamp>());
      expect(docFrom(stored), doc);
    });

    test('a list of numbers is not bytes; FieldValue passes through', () {
      expect(toFirestore([1, 2]), [1, 2]);
      final v = FieldValue.serverTimestamp();
      expect(toFirestore(v), same(v));
    });
  });

  group('errors keep the codes of the screens (FR-54.10)', () {
    test('auth gets the prefix, once', () {
      for (final code in ['invalid-credential', 'auth/invalid-credential']) {
        expect(
          failure(FirebaseAuthException(code: code)),
          isA<AuthFailure>().having(
            (e) => e.code,
            'code',
            'auth/invalid-credential',
          ),
        );
      }
    });

    test('firestore keeps the code; anything else passes through', () async {
      final denied = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
      final isDenied = isA<DataFailure>().having(
        (e) => e.code,
        'code',
        'permission-denied',
      );
      expect(failure(denied), isDenied);
      await expectLater(
        translated(() async => throw denied),
        throwsA(isDenied),
      );
      await expectLater(
        Stream<int>.error(denied).translateErrors(),
        emitsError(isDenied),
      );
      final other = StateError('x');
      expect(failure(other), same(other));
    });
  });

  test('a cached profile counts only when active (FR-54.5)', () {
    const on = Profile(uid: 'u', name: 'a', role: Role.guard, active: true);
    final off = on.copyWith(active: false);
    expect(trustProfile(on, fromCache: true), isTrue);
    expect(trustProfile(null, fromCache: true), isFalse);
    expect(trustProfile(off, fromCache: true), isFalse);
    expect(trustProfile(null, fromCache: false), isTrue);
    expect(trustProfile(off, fromCache: false), isTrue);
  });
}
