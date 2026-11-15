import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/data/device_network.dart';

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late StreamController<List<ConnectivityResult>> changes;

  setUp(() => changes = StreamController<List<ConnectivityResult>>());
  tearDown(() => changes.close());

  DeviceNetwork network({Future<List<ConnectivityResult>> Function()? check}) {
    final n = DeviceNetwork(
      changes: changes.stream,
      check: check ?? () async => [ConnectivityResult.wifi],
    );
    addTearDown(n.dispose);
    return n;
  }

  test('online until the first check says otherwise', () async {
    final n = network(check: () async => [ConnectivityResult.none]);
    expect(n.online, isTrue);
    await _settle();
    expect(n.online, isFalse);
  });

  test('any connection counts as online', () async {
    final n = network();
    for (final r in ConnectivityResult.values) {
      changes.add([r]);
      await _settle();
      expect(n.online, r != ConnectivityResult.none, reason: '$r');
    }
    changes.add([ConnectivityResult.none, ConnectivityResult.mobile]);
    await _settle();
    expect(n.online, isTrue);
    changes.add([]);
    await _settle();
    expect(n.online, isFalse);
  });

  test('onlineChanges sends the current value, then real changes', () async {
    final n = network();
    await _settle();
    final seen = <bool>[];
    final sub = n.onlineChanges().listen(seen.add);
    await _settle();
    changes.add([ConnectivityResult.wifi]); // בלי שינוי
    changes.add([ConnectivityResult.none]);
    changes.add([ConnectivityResult.none]); // בלי שינוי
    changes.add([ConnectivityResult.mobile]);
    await _settle();
    expect(seen, [true, false, true]);
    await sub.cancel();
    changes.add([ConnectivityResult.none]);
    await _settle();
    expect(seen, [true, false, true]);
    // מאזין חדש מקבל את המצב הנוכחי.
    expect(await n.onlineChanges().first, isFalse);
  });

  test('a failing check or a plugin error keeps the last state', () async {
    final n = network(check: () => Future.error(StateError('no plugin')));
    await _settle();
    expect(n.online, isTrue);
    changes.addError(StateError('boom'));
    await _settle();
    expect(n.online, isTrue);
    changes.add([ConnectivityResult.none]);
    await _settle();
    expect(n.online, isFalse);
  });

  test('a check that returns after dispose is ignored', () async {
    final late = Completer<List<ConnectivityResult>>();
    final n = DeviceNetwork(changes: changes.stream, check: () => late.future);
    n.dispose();
    late.complete([ConnectivityResult.none]);
    await _settle();
    expect(n.online, isTrue);
  });
}
