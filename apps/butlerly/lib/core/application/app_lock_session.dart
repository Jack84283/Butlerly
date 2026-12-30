import 'dart:async';

enum AppLockStatus {
  loading,
  unenrolled,
  locked,
  authenticating,
  unlocked,
  unavailable,
}

enum AppLockVisibility { active, inactive, background }

enum AppLockIdleLimit {
  oneMinute(1),
  fiveMinutes(5),
  fifteenMinutes(15),
  thirtyMinutes(30);

  const AppLockIdleLimit(this.minutes);

  final int minutes;
  Duration get duration => Duration(minutes: minutes);
}

final class AppLockPolicy {
  const AppLockPolicy({
    this.idleLimit = AppLockIdleLimit.fiveMinutes,
    this.lockOnBackground = true,
  });

  final AppLockIdleLimit idleLimit;
  final bool lockOnBackground;
}

/// Null means the local installation has never enrolled or was disabled with
/// authorization. An unreadable policy must raise an error.
typedef ReadAppLockPolicy = Future<AppLockPolicy?> Function();

/// A fresh device-owner authentication. Success must come from the OS.
typedef AuthenticateDeviceOwner = Future<bool> Function();

/// A suspend-inclusive monotonic clock. Null means its reading is unavailable.
typedef AppLockElapsedTime = Duration? Function();

/// Governs access without depending on presentation or financial storage.
final class AppLockSession {
  AppLockSession({
    required ReadAppLockPolicy readPolicy,
    required AuthenticateDeviceOwner authenticate,
    required AppLockElapsedTime elapsedTime,
  }) : _readPolicy = readPolicy,
       _authenticate = authenticate,
       _elapsedTime = elapsedTime;

  final ReadAppLockPolicy _readPolicy;
  final AuthenticateDeviceOwner _authenticate;
  final AppLockElapsedTime _elapsedTime;
  final _changes = StreamController<void>.broadcast(sync: true);
  AppLockPolicy? _policy;
  AppLockStatus _status = AppLockStatus.loading;
  AppLockVisibility _visibility = AppLockVisibility.inactive;
  Future<void>? _initialization;
  Timer? _timer;
  Duration? _lastActivity;
  Object? _attempt;
  bool _verifiedWhileInactive = false;
  bool _authenticatorBusy = false;
  bool _disposed = false;

  AppLockStatus get status => _status;
  Stream<void> get changes => _changes.stream;
  bool get canShowWorkspace =>
      _status == AppLockStatus.unenrolled ||
      (_status == AppLockStatus.unlocked &&
          _visibility == AppLockVisibility.active);
  bool get canUnlock =>
      _status == AppLockStatus.locked &&
      _visibility == AppLockVisibility.active &&
      !_authenticatorBusy;

  Future<void> initialize() => _initialization ??= _load();

  Future<void> _load() async {
    try {
      final policy = await _readPolicy();
      if (_disposed) return;
      _policy = policy;
      _status = policy == null
          ? AppLockStatus.unenrolled
          : AppLockStatus.locked;
    } catch (_) {
      if (_disposed) return;
      _status = AppLockStatus.unavailable;
    }
    _notify();
  }

  void setVisibility(AppLockVisibility visibility) {
    if (_disposed || visibility == _visibility) return;
    _visibility = visibility;
    _timer?.cancel();
    if (visibility == AppLockVisibility.background &&
        (_status == AppLockStatus.authenticating ||
            (_status == AppLockStatus.unlocked && _policy!.lockOnBackground))) {
      lock();
      return;
    }
    if (visibility == AppLockVisibility.active) {
      if (_verifiedWhileInactive) {
        _completeUnlock();
      } else {
        _checkIdle();
      }
    }
    _notify();
  }

  Future<void> unlock() async {
    if (_disposed || !canUnlock) return;
    final attempt = Object();
    _attempt = attempt;
    _authenticatorBusy = true;
    _status = AppLockStatus.authenticating;
    _notify();
    var verified = false;
    try {
      verified = await _authenticate();
    } catch (_) {
      // Authentication is fail-closed. The user can explicitly retry.
    } finally {
      _authenticatorBusy = false;
    }
    if (_disposed) return;
    if (_attempt == attempt) {
      if (!verified) {
        lock();
        return;
      }
      if (_visibility == AppLockVisibility.active) {
        _completeUnlock();
      } else {
        _verifiedWhileInactive = true;
      }
    }
    _notify();
  }

  void lock() {
    if (_disposed || _policy == null) return;
    _timer?.cancel();
    _attempt = null;
    _verifiedWhileInactive = false;
    _lastActivity = null;
    _status = AppLockStatus.locked;
    _notify();
  }

  void recordActivity() {
    if (_disposed ||
        _status != AppLockStatus.unlocked ||
        _visibility != AppLockVisibility.active) {
      return;
    }
    _checkIdle(refresh: true);
  }

  void _completeUnlock() {
    _verifiedWhileInactive = false;
    _attempt = null;
    final now = _readTime();
    if (now == null) {
      _status = AppLockStatus.locked;
      return;
    }
    _status = AppLockStatus.unlocked;
    _lastActivity = now;
    _schedule(_policy!.idleLimit.duration);
  }

  void _checkIdle({bool refresh = false}) {
    if (_status != AppLockStatus.unlocked ||
        _visibility != AppLockVisibility.active) {
      return;
    }
    final now = _readTime();
    final lastActivity = _lastActivity!;
    final limit = _policy!.idleLimit.duration;
    if (now == null || now < lastActivity || now - lastActivity >= limit) {
      lock();
      return;
    }
    if (refresh) _lastActivity = now;
    _schedule(limit - (now - _lastActivity!));
  }

  Duration? _readTime() {
    try {
      final now = _elapsedTime();
      return now != null && !now.isNegative ? now : null;
    } catch (_) {
      return null;
    }
  }

  void _schedule(Duration remaining) {
    _timer?.cancel();
    _timer = Timer(remaining, _checkIdle);
  }

  void _notify() => _changes.add(null);

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_changes.close());
  }
}
