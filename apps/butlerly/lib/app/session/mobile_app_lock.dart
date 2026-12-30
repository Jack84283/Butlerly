import 'package:butlerly/app/session/mobile_app_lock_clock_stub.dart'
    if (dart.library.ffi) 'package:butlerly/app/session/mobile_app_lock_clock.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';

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
      deviceTestEnrollment:
          kDebugMode &&
          const bool.fromEnvironment('BUTLERLY_APP_LOCK_DEVICE_TEST'),
    );
  }

  final MethodChannel _channel;
  final bool deviceTestEnrollment;
  late final AppLockSession session;
  int _nextChallenge = 0;
  bool _enrolling = false;
  String unlockReason = 'Unlock Butlerly';

  Future<void> registerWith(GetIt services) async {
    await session.initialize();
    services.registerSingleton(this);
    services.registerSingleton<AppLockSession>(
      session,
      dispose: (value) => value.dispose(),
    );
  }

  Future<AppLockPolicy?> _readPolicy() async {
    return switch (await _channel.invokeMethod<String>('readPolicy')) {
      'unenrolled' => null,
      'enrolled-v1' => const AppLockPolicy(),
      _ => throw const FormatException('Invalid App Lock policy state.'),
    };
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

  Future<bool> canEnrollForDeviceTest() async {
    if (!deviceTestEnrollment || session.status != AppLockStatus.unenrolled) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('canEnroll') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> enrollForDeviceTest(String reason) async {
    if (_enrolling ||
        !deviceTestEnrollment ||
        session.status != AppLockStatus.unenrolled) {
      return false;
    }
    _enrolling = true;
    try {
      if (await _requestEnrollment(reason) == false) return false;
      await session.reloadAfterEnrollment();
      return session.status == AppLockStatus.locked;
    } finally {
      _enrolling = false;
    }
  }

  Future<bool?> _requestEnrollment(String reason) async {
    try {
      final accepted = await _channel.invokeMethod<bool>('enroll', {
        'id': ++_nextChallenge,
        'reason': reason,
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
