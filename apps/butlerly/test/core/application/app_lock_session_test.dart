import 'dart:async';

import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('real background invalidates a pending system prompt', () async {
    final result = Completer<bool>();
    final session = await _start(authenticate: () => result.future);
    final pending = session.unlock();
    session.setVisibility(AppLockVisibility.inactive);
    session.setVisibility(AppLockVisibility.background);
    session.setVisibility(AppLockVisibility.active);
    expect(session.canUnlock, isFalse);
    result.complete(true);
    await pending;
    expect(session.canShowWorkspace, isFalse);
    expect(session.canUnlock, isTrue);
  });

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
  AuthenticateDeviceOwner? authenticate,
  AppLockElapsedTime? elapsedTime,
}) async {
  final session = AppLockSession(
    readPolicy: () async => policy,
    authenticate: authenticate ?? () async => true,
    elapsedTime: elapsedTime ?? () => Duration.zero,
  );
  addTearDown(session.dispose);
  session.setVisibility(AppLockVisibility.active);
  await session.initialize();
  return session;
}
