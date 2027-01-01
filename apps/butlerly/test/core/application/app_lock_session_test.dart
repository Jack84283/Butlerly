import 'dart:async';

import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'cancellation acknowledgement permits retry without a result callback',
    () async {
      final stale = Completer<bool>();
      final current = Completer<bool>();
      final cancelled = Completer<void>();
      var starts = 0;
      final session = await _start(
        startChallenge: () => ++starts == 1
            ? AppLockChallenge(
                result: stale.future,
                cancel: () => cancelled.future,
              )
            : AppLockChallenge(result: current.future, cancel: () async {}),
      );
      final pending = session.unlock();
      session.setVisibility(AppLockVisibility.inactive);
      session.setVisibility(AppLockVisibility.background);
      session.setVisibility(AppLockVisibility.active);
      expect(session.canUnlock, isFalse);
      await pending;
      await session.unlock();
      expect(starts, 1);
      cancelled.complete();
      await Future<void>.delayed(Duration.zero);
      expect(session.canShowWorkspace, isFalse);
      expect(session.canUnlock, isTrue);
      final retry = session.unlock();
      stale.complete(true);
      await Future<void>.delayed(Duration.zero);
      expect(session.status, AppLockStatus.authenticating);
      expect(starts, 2);
      current.complete(true);
      await retry;
      expect(session.canShowWorkspace, isTrue);
    },
  );

  test(
    'Unlock retries a failed cancellation before starting another prompt',
    () async {
      var cancellations = 0;
      var starts = 0;
      final cancellationRetry = Completer<void>();
      final session = await _start(
        startChallenge: () {
          if (++starts == 2) {
            return AppLockChallenge(
              result: Future.value(true),
              cancel: () async {},
            );
          }
          return AppLockChallenge(
            result: Completer<bool>().future,
            cancel: () async {
              if (++cancellations == 1) throw StateError('Cancellation failed');
              await cancellationRetry.future;
            },
          );
        },
      );
      final pending = session.unlock();
      session.lock();
      await pending;
      await Future<void>.delayed(Duration.zero);
      expect(session.canUnlock, isTrue);
      final retry = session.unlock();
      expect(cancellations, 2);
      expect(starts, 1);
      expect(session.canShowWorkspace, isFalse);
      cancellationRetry.complete();
      await retry;
      expect(starts, 2);
      expect(session.canShowWorkspace, isTrue);
    },
  );

  test('an inactive prompt only reveals content on return to active', () async {
    final result = Completer<bool>();
    final session = await _start(authenticate: () => result.future);
    final pending = session.unlock();
    session.setVisibility(AppLockVisibility.inactive);
    result.complete(true);
    await pending;
    expect(session.canShowWorkspace, isFalse);
    session.setVisibility(AppLockVisibility.active);
    expect(session.canShowWorkspace, isTrue);
  });

  test(
    'cancellation and authentication errors stay locked until retry',
    () async {
      var attempts = 0;
      final session = await _start(
        authenticate: () async => switch (++attempts) {
          1 => false,
          2 => throw StateError('OS authentication failed'),
          _ => true,
        },
      );
      await session.unlock();
      expect(session.status, AppLockStatus.locked);
      await session.unlock();
      expect(session.status, AppLockStatus.locked);
      await session.unlock();
      expect(session.canShowWorkspace, isTrue);
      session.lock();
      expect(session.canShowWorkspace, isFalse);
      expect(attempts, 3);
    },
  );

  test('activity refreshes the default limit only before expiry', () async {
    var elapsed = Duration.zero;
    final session = await _start(elapsedTime: () => elapsed);
    await session.unlock();
    elapsed = const Duration(minutes: 4);
    session.recordActivity();
    elapsed = const Duration(minutes: 8);
    session.recordActivity();
    expect(session.canShowWorkspace, isTrue);
    elapsed = const Duration(minutes: 13);
    session.recordActivity();
    expect(session.canShowWorkspace, isFalse);
  });

  for (final limit in AppLockIdleLimit.values) {
    test(
      'protected commands expire at the ${limit.minutes}-minute boundary',
      () async {
        var elapsed = Duration.zero;
        final session = await _start(
          policy: AppLockPolicy(idleLimit: limit),
          elapsedTime: () => elapsed,
        );
        await session.unlock();
        final generation = session.workspaceGeneration;

        elapsed = limit.duration - const Duration(microseconds: 1);
        expect(session.canStartProtectedAction(generation), isTrue);
        elapsed = limit.duration;
        expect(session.canStartProtectedAction(generation), isFalse);
        expect(session.status, AppLockStatus.locked);

        await session.unlock();
        expect(session.canShowWorkspace, isTrue);
        expect(session.canStartProtectedAction(generation), isFalse);
      },
    );
  }

  test('background opt-out still checks elapsed time and clock loss', () async {
    Duration? elapsed = Duration.zero;
    final session = await _start(
      policy: const AppLockPolicy(lockOnBackground: false),
      elapsedTime: () => elapsed,
    );
    await session.unlock();
    session.setVisibility(AppLockVisibility.background);
    expect(session.canShowWorkspace, isFalse);
    elapsed = const Duration(minutes: 4);
    session.setVisibility(AppLockVisibility.active);
    expect(session.canShowWorkspace, isTrue);
    session.setVisibility(AppLockVisibility.background);
    elapsed = const Duration(minutes: 5);
    session.setVisibility(AppLockVisibility.active);
    expect(session.canShowWorkspace, isFalse);
    await session.unlock();
    session.setVisibility(AppLockVisibility.background);
    elapsed = null;
    session.setVisibility(AppLockVisibility.active);
    expect(session.canShowWorkspace, isFalse);
  });
}

Future<AppLockSession> _start({
  AppLockPolicy policy = const AppLockPolicy(),
  Future<bool> Function()? authenticate,
  AuthenticateDeviceOwner? startChallenge,
  AppLockElapsedTime? elapsedTime,
}) async {
  final session = AppLockSession(
    readPolicy: () async => policy,
    authenticate:
        startChallenge ??
        () => AppLockChallenge(
          result: authenticate?.call() ?? Future.value(true),
          cancel: () async {},
        ),
    elapsedTime: elapsedTime ?? () => Duration.zero,
  );
  addTearDown(session.dispose);
  session.setVisibility(AppLockVisibility.active);
  await session.initialize();
  return session;
}
