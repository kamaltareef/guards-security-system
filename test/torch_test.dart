import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/features/torch/torch.dart';

import 'app_harness.dart' show RecordingTorch;

// הלוגיקה של הפנס (FR-53), בלי מסכים. `testWidgets` רק בשביל השעון המדומה.

typedef _Env = ({ProviderContainer container, TorchController torch});

Future<_Env> _env(WidgetTester tester, Torch device) async {
  final container = ProviderContainer(
    overrides: [torchProvider.overrideWithValue(device)],
  );
  addTearDown(container.dispose);
  final torch = container.read(torchControllerProvider.notifier);
  await tester.pump();
  return (container: container, torch: torch);
}

extension on _Env {
  TorchStatus get status => container.read(torchControllerProvider);
}

/// פנס שכל פעולה בו מחכה ל-[finish].
class _SlowTorch extends RecordingTorch {
  final _pending = <Completer<void>>[];

  void finish() => _pending.removeAt(0).complete();

  Future<void> _wait() {
    final c = Completer<void>();
    _pending.add(c);
    return c.future;
  }

  @override
  Future<void> turnOn() async {
    await _wait();
    await super.turnOn();
  }

  @override
  Future<void> turnOff() async {
    await _wait();
    await super.turnOff();
  }
}

class _BrokenTorch extends RecordingTorch {
  @override
  Future<bool> isAvailable() => throw StateError('no plugin');
}

void main() {
  testWidgets('toggle turns on, then off', (tester) async {
    final device = RecordingTorch();
    final env = await _env(tester, device);
    expect(env.status, TorchStatus.off);
    expect(await env.torch.toggle(), isNull);
    expect(env.status, TorchStatus.on);
    expect(await env.torch.toggle(), isNull);
    expect(env.status, TorchStatus.off);
    expect(device.calls, ['on', 'off']);
  });

  testWidgets('no torch, or a failed check: unavailable, and never called', (
    tester,
  ) async {
    for (final device in [RecordingTorch(available: false), _BrokenTorch()]) {
      final env = await _env(tester, device);
      expect(env.status, TorchStatus.unavailable);
      expect(await env.torch.toggle(), isNull);
      await env.torch.off();
      expect(await env.torch.duringScan(() async => 'code'), 'code');
      expect(device.calls, isEmpty);
    }
  });

  testWidgets('a failed press keeps the state and says so (FR-53.15)', (
    tester,
  ) async {
    final device = RecordingTorch(failOn: 1);
    final env = await _env(tester, device);
    expect(await env.torch.toggle(), torchOnFailed);
    expect(env.status, TorchStatus.off);
    expect(await env.torch.toggle(), isNull);
    expect(env.status, TorchStatus.on);

    device.failOff = true;
    expect(await env.torch.toggle(), torchOffFailed);
    expect(env.status, TorchStatus.on);
    device.failOff = false;
    expect(await env.torch.toggle(), isNull);
    expect(env.status, TorchStatus.off);
  });

  testWidgets('quick presses run in order and the last one wins (FR-53.3)', (
    tester,
  ) async {
    final device = _SlowTorch();
    final env = await _env(tester, device);
    unawaited(env.torch.toggle());
    await tester.pump();
    expect(env.status, TorchStatus.off, reason: 'not confirmed yet');
    unawaited(env.torch.toggle());
    device.finish();
    await tester.pump();
    device.finish();
    await tester.pump();
    expect(env.status, TorchStatus.off);
    expect(device.calls, ['on', 'off']);
  });

  testWidgets('going to the background while turning on ends up off', (
    tester,
  ) async {
    final device = _SlowTorch();
    final env = await _env(tester, device);
    unawaited(env.torch.toggle());
    await tester.pump();
    unawaited(env.torch.off());
    device.finish();
    await tester.pump();
    device.finish();
    await tester.pump();
    expect(device.lit, isFalse);
    expect(env.status, TorchStatus.off);
  });

  testWidgets('a silent off that fails still counts as off', (tester) async {
    final device = RecordingTorch();
    final env = await _env(tester, device);
    await env.torch.toggle();
    device.failOff = true;
    await env.torch.off();
    expect(env.status, TorchStatus.off);
  });

  group('around a scan', () {
    testWidgets('torch off: opens at once and nothing is called (FR-53.7)', (
      tester,
    ) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      var opened = false;
      final scan = env.torch.duringScan(() async {
        opened = true;
        return 1;
      });
      expect(opened, isTrue);
      expect(await scan, 1);
      await tester.pump(const Duration(seconds: 6));
      expect(device.calls, isEmpty);
    });

    testWidgets('torch on: off before opening, on after closing', (
      tester,
    ) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      await env.torch.toggle();
      final result = await env.torch.duringScan(() async {
        expect(device.lit, isFalse);
        expect(env.status, TorchStatus.off);
        return 'code';
      });
      // התשובה לא מחכה להדלקה.
      expect(result, 'code');
      expect(device.lit, isFalse);
      await tester.pump(torchRestoreAt.first);
      expect(device.calls, ['on', 'off', 'on']);
      expect(env.status, TorchStatus.on);
      await tester.pump(const Duration(seconds: 6));
      expect(device.calls, hasLength(3));
    });

    testWidgets('closed without a code, or an error: still comes back', (
      tester,
    ) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      await env.torch.toggle();
      expect(await env.torch.duringScan<int>(() async => null), isNull);
      await tester.pump(torchRestoreAt.first);
      expect(device.lit, isTrue);
      await expectLater(
        env.torch.duringScan<int>(() async => throw StateError('x')),
        throwsStateError,
      );
      await tester.pump(torchRestoreAt.first);
      expect(device.lit, isTrue);
    });

    testWidgets('a failed off does not block the scan', (tester) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      await env.torch.toggle();
      device.failOff = true;
      expect(await env.torch.duringScan(() async => 1), 1);
      expect(env.status, TorchStatus.off);
      await tester.pump(torchRestoreAt.first);
      expect(env.status, TorchStatus.on);
    });

    testWidgets('the camera is still busy: tries again (FR-53.9)', (
      tester,
    ) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      await env.torch.toggle();
      device.failOn = 2;
      await env.torch.duringScan(() async => 1);
      await tester.pump(torchRestoreAt[0]);
      await tester.pump(torchRestoreAt[1] - torchRestoreAt[0]);
      expect(env.status, TorchStatus.off);
      await tester.pump(torchRestoreAt[2] - torchRestoreAt[1]);
      expect(env.status, TorchStatus.on);
      expect(device.calls, ['on', 'off', 'on failed', 'on failed', 'on']);
    });

    testWidgets('all attempts fail: off, and a press turns it on', (
      tester,
    ) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      await env.torch.toggle();
      device.failOn = torchRestoreAt.length;
      await env.torch.duringScan(() async => 1);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(
        device.calls.where((c) => c == 'on failed'),
        hasLength(torchRestoreAt.length),
      );
      expect(env.status, TorchStatus.off);
      // ויתרנו: סריקה נוספת לא מדליקה.
      await env.torch.duringScan(() async => 1);
      await tester.pump(const Duration(seconds: 1));
      expect(env.status, TorchStatus.off);
      expect(await env.torch.toggle(), isNull);
      expect(env.status, TorchStatus.on);
    });

    testWidgets('a press while waiting wins, once (FR-53.10)', (tester) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      await env.torch.toggle();
      await env.torch.duringScan(() async => 1);
      await env.torch.toggle();
      expect(env.status, TorchStatus.on);
      await env.torch.toggle();
      await tester.pump(const Duration(seconds: 6));
      expect(env.status, TorchStatus.off);
      expect(device.calls, ['on', 'off', 'on', 'off']);
    });

    testWidgets('background during or after the scan: stays off', (
      tester,
    ) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      await env.torch.toggle();
      await env.torch.duringScan(() async {
        await env.torch.off();
        return 1;
      });
      await tester.pump(const Duration(seconds: 6));
      expect(device.calls, ['on', 'off']);

      await env.torch.toggle();
      await env.torch.duringScan(() async => 1);
      await env.torch.off();
      await tester.pump(const Duration(seconds: 6));
      expect(device.calls, ['on', 'off', 'on', 'off']);
    });

    testWidgets('a second scan right away takes the memory with it', (
      tester,
    ) async {
      final device = RecordingTorch();
      final env = await _env(tester, device);
      await env.torch.toggle();
      await env.torch.duringScan(() async => 1);
      final open = Completer<int>();
      final second = env.torch.duringScan(() => open.future);
      await tester.pump(const Duration(seconds: 6));
      expect(device.calls, ['on', 'off'], reason: 'the camera is open');
      open.complete(2);
      expect(await second, 2);
      await tester.pump(torchRestoreAt.first);
      expect(device.lit, isTrue);
    });

    testWidgets('a double press opens one scanner', (tester) async {
      final device = _SlowTorch();
      final env = await _env(tester, device);
      unawaited(env.torch.toggle());
      await tester.pump();
      device.finish();
      await tester.pump();
      var opened = 0;
      Future<int?> open() async => ++opened;
      final first = env.torch.duringScan(open);
      final second = env.torch.duringScan(open);
      await tester.pump();
      device.finish();
      expect(await second, isNull);
      expect(await first, 1);
      expect(opened, 1);
      await env.torch.off();
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
