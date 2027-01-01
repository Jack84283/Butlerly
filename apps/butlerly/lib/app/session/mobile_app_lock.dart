import 'dart:async';

import 'package:butlerly/app/session/mobile_app_lock_clock_stub.dart'
    if (dart.library.ffi) 'package:butlerly/app/session/mobile_app_lock_clock.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';

enum AppLockEnrollmentAvailability {
  available,
  deviceCredential,
  unsupported,
  unavailable,
}

/// Bridges the registered mobile app session to installation-local policy and
/// native device-owner authentication.
final class MobileAppLock {
  MobileAppLock({
    required AppLockElapsedTime elapsedTime,
    MethodChannel channel = const MethodChannel('butlerly/app_lock'),
    this.deviceTestEnrollment = false,
  }) : _channel = channel {
    session = AppLockSession(
      readPolicy: _readPolicy,
      authenticate: _authenticate,
      elapsedTime: elapsedTime,
    );
  }

  static MobileAppLock? forCurrentPlatform() {
    if (kIsWeb) return null;
    final platform = defaultTargetPlatform;
    if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
      return null;
    }
    return MobileAppLock(
      elapsedTime: mobileAppLockClock(platform),
      deviceTestEnrollment: const bool.fromEnvironment(
        'BUTLERLY_APP_LOCK_DEVICE_TEST',
      ),
    );
  }

  final MethodChannel _channel;
  final bool deviceTestEnrollment;
  late final AppLockSession session;
  int _nextChallenge = 0;
  bool _changingPolicy = false;
  String unlockReason = 'Unlock Butlerly';

  int _nextForegroundAttempt = 0;

  int beginForegroundAttempt() => ++_nextForegroundAttempt;

  void setForegroundHandler(Future<dynamic> Function(MethodCall)? handler) {
    _channel.setMethodCallHandler(handler);
  }

  Future<({int epoch, int deviceLockEpoch, bool covered})?> foregroundState(
    int attempt,
  ) async {
    try {
      final state = await _channel
          .invokeMapMethod<String, Object?>('foregroundState', {
            'attempt': attempt,
          })
          .timeout(const Duration(seconds: 1));
      final privacy = state?['privacy'];
      final lock = state?['deviceLock'];
      final covered = state?['covered'];
      if (privacy is! int ||
          lock is! int ||
          covered is! bool ||
          privacy < 0 ||
          lock < 0) {
        return null;
      }
      return (epoch: privacy, deviceLockEpoch: lock, covered: covered);
    } on TimeoutException {
      return null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> configurePrivacyCover({
    required int background,
    required int foreground,
    required String title,
    required double titleSize,
    required String tagline,
    required int taglineColor,
    required double taglineSize,
    required String retry,
  }) async {
    try {
      await _channel.invokeMethod<void>('configurePrivacyCover', {
        'background': background,
        'foreground': foreground,
        'title': title,
        'titleSize': titleSize,
        'tagline': tagline,
        'taglineColor': taglineColor,
        'taglineSize': taglineSize,
        'retry': retry,
      });
    } on PlatformException {
      // Native defaults remain opaque and readable.
    } on MissingPluginException {
      // Native defaults remain opaque and readable.
    }
  }

  Future<void> registerWith(GetIt services) async {
    if (deviceTestEnrollment) {
      // This decision comes from the compiled Dart entry point, never from
      // local preferences, a route, or an external intent. Native enrollment
      // defaults off until the trusted engine explicitly opts in.
      try {
        await _channel.invokeMethod<void>('enableAcceptanceEnrollment');
      } on PlatformException {
        // The native capability check remains unavailable.
      } on MissingPluginException {
        // An incompatible native binary cannot enroll.
      }
    }
    await session.initialize();
    services.registerSingleton(this);
    services.registerSingleton<AppLockSession>(
      session,
      dispose: (value) => value.dispose(),
    );
  }

  Future<AppLockPolicy?> _readPolicy() async {
    final wire = await _channel.invokeMethod<String>('readPolicy');
    if (wire == 'unenrolled' || wire == 'disabled-v2') return null;
    if (wire == 'enrolled-v1') return const AppLockPolicy();
    for (final limit in AppLockIdleLimit.values) {
      for (final background in [true, false]) {
        final policy = AppLockPolicy(
          idleLimit: limit,
          lockOnBackground: background,
        );
        if (_encode(policy) == wire) return policy;
      }
    }
    throw const FormatException('Invalid App Lock policy state.');
  }

  String _encode(AppLockPolicy? policy) => policy == null
      ? 'disabled-v2'
      : 'enrolled-v2:${policy.idleLimit.minutes}:${policy.lockOnBackground ? 1 : 0}';

  Future<bool> changePolicy(AppLockPolicy? policy, String reason) async {
    if (_changingPolicy || !session.canChangePolicy()) return false;
    _changingPolicy = true;
    final id = ++_nextChallenge;
    final generation = session.workspaceGeneration;
    var cancelled = false;
    final subscription = session.changes.listen((_) {
      if (!cancelled && session.workspaceGeneration != generation) {
        // Native background handling also invalidates an in-flight prompt.
        cancelled = true;
        unawaited(_cancel(id));
      }
    });
    try {
      final result = await _request(
        'changePolicy',
        id,
        reason,
        policy: _encode(policy),
      );
      if (result == false) return false;
      await session.refreshPolicy();
      return session.status != AppLockStatus.unavailable &&
          _encode(session.policy) == _encode(policy);
    } finally {
      await subscription.cancel();
      _changingPolicy = false;
    }
  }

  Future<void> _cancel(int id) async {
    try {
      await _channel.invokeMethod<void>('cancel', {'id': id});
    } on PlatformException {
      // Native code owns the authorization decision.
    } on MissingPluginException {
      // The policy read will fail closed if the channel is lost.
    }
  }

  AppLockChallenge _authenticate() {
    final challenge = ++_nextChallenge;
    return AppLockChallenge(
      result: _channel
          .invokeMethod<bool>('authenticate', {
            'id': challenge,
            'reason': unlockReason,
          })
          .then((result) => result == true),
      cancel: () => _channel.invokeMethod<void>('cancel', {'id': challenge}),
    );
  }

  Future<AppLockEnrollmentAvailability> enrollmentAvailability() async {
    if (!deviceTestEnrollment ||
        session.status != AppLockStatus.unenrolled ||
        session.elapsedTime == null) {
      return AppLockEnrollmentAvailability.unavailable;
    }
    try {
      final status = await _channel.invokeMethod<String>(
        'enrollmentAvailability',
      );
      return AppLockEnrollmentAvailability.values.byName(
        status ?? 'unavailable',
      );
    } on PlatformException {
      return AppLockEnrollmentAvailability.unavailable;
    } on MissingPluginException {
      return AppLockEnrollmentAvailability.unavailable;
    } on ArgumentError {
      return AppLockEnrollmentAvailability.unavailable;
    }
  }

  Future<bool> claimEnrollmentOffer() async {
    if (await enrollmentAvailability() !=
        AppLockEnrollmentAvailability.available) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('claimEnrollmentOffer') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> enroll(String reason) async {
    if (_changingPolicy ||
        !deviceTestEnrollment ||
        session.status != AppLockStatus.unenrolled ||
        session.elapsedTime == null) {
      return false;
    }
    _changingPolicy = true;
    try {
      if (await _request('enroll', ++_nextChallenge, reason) == false) {
        return false;
      }
      await session.reloadAfterEnrollment();
      return session.status == AppLockStatus.locked;
    } finally {
      _changingPolicy = false;
    }
  }

  Future<bool?> _request(
    String method,
    int id,
    String reason, {
    String? policy,
  }) async {
    try {
      final accepted = await _channel.invokeMethod<bool>(method, {
        'id': id,
        'reason': reason,
        'policy': ?policy,
      });
      return accepted;
    } on PlatformException {
      // Reconcile the authoritative marker even when the result is uncertain.
    } on MissingPluginException {
      // Losing the channel must not grant access to the workspace.
    }
    return null;
  }
}
