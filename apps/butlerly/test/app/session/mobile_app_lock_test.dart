import 'dart:async';

import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('butlerly/app_lock');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late GetIt services;
  late List<MethodCall> calls;

  setUp(() {
    services = GetIt.asNewInstance();
    calls = [];
  });

  tearDown(() async {
    await services.reset();
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<MobileAppLock> register(
    FutureOr<Object?> Function(MethodCall call) respond, {
    Duration? elapsedTime = Duration.zero,
  }) async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return respond(call);
    });
    final adapter = MobileAppLock(
      channel: channel,
      elapsedTime: () => elapsedTime,
    );
    await adapter.registerWith(services);
    adapter.session.setVisibility(AppLockVisibility.active);
    return adapter;
  }

  test(
    'standard mobile startup leaves App Lock off and setup available',
    () async {
      final adapter = await register(
        (call) => switch (call.method) {
          'readPolicy' => 'unenrolled',
          'enrollmentAvailability' => 'available',
          _ => throw StateError('Unexpected method'),
        },
      );
      expect(services<MobileAppLock>(), same(adapter));
      expect(services<AppLockSession>().status, AppLockStatus.unenrolled);
      expect(calls.map((call) => call.method), ['readPolicy']);
      expect(
        await adapter.enrollmentAvailability(),
        AppLockEnrollmentAvailability.available,
      );
    },
  );

  test('the one-time offer leaves enrollment off until verified', () async {
    var policy = 'unenrolled';
    final adapter = await register(
      (call) => switch (call.method) {
        'readPolicy' => policy,
        'enrollmentAvailability' => 'available',
        'claimEnrollmentOffer' when policy == 'unenrolled' => (() {
          policy = 'disabled-v2';
          return true;
        })(),
        'claimEnrollmentOffer' => false,
        'enroll' => false,
        _ => throw StateError('Unexpected method'),
      },
    );

    expect(await adapter.claimEnrollmentOffer(), isTrue);
    expect(await adapter.claimEnrollmentOffer(), isFalse);
    expect(adapter.session.status, AppLockStatus.unenrolled);
    expect(await adapter.enroll('Set up'), isFalse);
    expect(policy, 'disabled-v2');
    expect(
      await adapter.enrollmentAvailability(),
      AppLockEnrollmentAvailability.available,
    );
  });

  test(
    'enrollment persists through a fresh session and requires a new challenge',
    () async {
      var policy = 'unenrolled';
      final adapter = await register(
        (call) => switch (call.method) {
          'readPolicy' => policy,
          'enrollmentAvailability' => 'available',
          'enroll' => (() {
            policy = 'enrolled-v1';
            return true;
          })(),
          'authenticate' => true,
          _ => throw StateError('Unexpected method'),
        },
      );

      expect(
        await adapter.enrollmentAvailability(),
        AppLockEnrollmentAvailability.available,
      );
      expect(await adapter.enroll('Set up App Lock'), isTrue);
      expect(adapter.session.canShowWorkspace, isFalse);
      await adapter.session.unlock();
      expect(adapter.session.canShowWorkspace, isTrue);
      final prompts = calls.where(
        (call) => call.method == 'enroll' || call.method == 'authenticate',
      );
      expect(prompts.map((call) => call.arguments['id']), [1, 2]);

      await services.reset();
      final restarted = await register((call) => policy);
      expect(restarted.session.status, AppLockStatus.locked);
      expect(
        await restarted.enrollmentAvailability(),
        AppLockEnrollmentAvailability.unavailable,
      );
    },
  );

  test('cancelled enrollment preserves the unenrolled session', () async {
    final adapter = await register(
      (call) => switch (call.method) {
        'readPolicy' => 'unenrolled',
        'enroll' => false,
        _ => throw StateError('Unexpected method'),
      },
    );
    expect(await adapter.enroll('Set up'), isFalse);
    expect(adapter.session.status, AppLockStatus.unenrolled);
    expect(calls.map((call) => call.method), ['readPolicy', 'enroll']);
  });

  test('enrollment is withheld when the device clock is unavailable', () async {
    final adapter = await register((_) => 'unenrolled', elapsedTime: null);
    expect(
      await adapter.enrollmentAvailability(),
      AppLockEnrollmentAvailability.unavailable,
    );
    expect(await adapter.enroll('Set up'), isFalse);
    expect(calls.map((call) => call.method), ['readPolicy']);
  });

  test(
    'policy changes use the native result and persist across startup',
    () async {
      var wire = 'enrolled-v1';
      var confirm = false;
      final adapter = await register((call) {
        switch (call.method) {
          case 'readPolicy':
            return wire;
          case 'authenticate':
            return true;
          case 'changePolicy':
            if (!confirm) return false;
            wire = call.arguments['policy'] as String;
            return true;
          default:
            throw StateError('Unexpected method');
        }
      });
      const updated = AppLockPolicy(
        idleLimit: AppLockIdleLimit.thirtyMinutes,
        lockOnBackground: false,
      );
      expect(await adapter.changePolicy(updated, 'Verify'), isFalse);
      expect(calls.map((call) => call.method), ['readPolicy']);
      await adapter.session.unlock();
      expect(await adapter.changePolicy(updated, 'Verify'), isFalse);
      expect(adapter.session.policy!.idleLimit, AppLockIdleLimit.fiveMinutes);
      expect(adapter.session.policy!.lockOnBackground, isTrue);
      expect(await adapter.changePolicy(null, 'Verify'), isFalse);
      expect(adapter.session.status, AppLockStatus.unlocked);

      confirm = true;
      expect(await adapter.changePolicy(updated, 'Verify'), isTrue);
      expect(wire, 'enrolled-v2:30:0');
      expect(adapter.session.policy!.lockOnBackground, isFalse);
      await services.reset();

      final restarted = await register((call) {
        if (call.method == 'readPolicy') return wire;
        if (call.method == 'enrollmentAvailability') return 'available';
        if (call.method == 'claimEnrollmentOffer') return false;
        if (call.method == 'enroll') wire = 'enrolled-v2:5:1';
        if (call.method == 'changePolicy') {
          wire = call.arguments['policy'] as String;
        }
        return true;
      });
      expect(restarted.session.status, AppLockStatus.locked);
      expect(
        restarted.session.policy!.idleLimit,
        AppLockIdleLimit.thirtyMinutes,
      );
      await restarted.session.unlock();
      expect(await restarted.changePolicy(null, 'Verify'), isTrue);
      expect(wire, 'disabled-v2');
      expect(restarted.session.status, AppLockStatus.unenrolled);
      expect(await restarted.claimEnrollmentOffer(), isFalse);
      expect(await restarted.enroll('Set up App Lock again'), isTrue);
      expect(restarted.session.canShowWorkspace, isFalse);
      expect(wire, 'enrolled-v2:5:1');
      await services.reset();
      expect(
        (await register((_) => wire)).session.status,
        AppLockStatus.locked,
      );
    },
  );

  test(
    'a background transition cancels an outstanding policy challenge',
    () async {
      final decision = Completer<bool>();
      final adapter = await register(
        (call) => switch (call.method) {
          'readPolicy' => 'enrolled-v1',
          'authenticate' => true,
          'changePolicy' => decision.future,
          'cancel' => null,
          _ => throw StateError('Unexpected method'),
        },
      );
      await adapter.session.unlock();
      final pending = adapter.changePolicy(null, 'Verify');
      adapter.session.setVisibility(AppLockVisibility.background);
      decision.complete(false);
      expect(await pending, isFalse);
      expect(calls.last.method, 'cancel');
      expect(adapter.session.status, AppLockStatus.locked);
    },
  );

  test('invalid or unreadable native policy denies access', () async {
    final corrupt = await register((call) => 'unknown-version');
    expect(corrupt.session.status, AppLockStatus.unavailable);
    expect(corrupt.session.canShowWorkspace, isFalse);
    await services.reset();

    final missingChannel = await register(
      (call) => throw MissingPluginException(),
    );
    expect(missingChannel.session.status, AppLockStatus.unavailable);
    expect(missingChannel.session.canShowWorkspace, isFalse);
  });

  test('an unavailable device clock cannot complete an unlock', () async {
    final adapter = await register(
      (call) => switch (call.method) {
        'readPolicy' => 'enrolled-v1',
        'authenticate' => true,
        _ => throw StateError('Unexpected method'),
      },
      elapsedTime: null,
    );
    await adapter.session.unlock();
    expect(adapter.session.status, AppLockStatus.locked);
    expect(adapter.session.canShowWorkspace, isFalse);
  });
}
