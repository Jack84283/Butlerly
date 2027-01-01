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
typedef AuthenticateDeviceOwner = AppLockChallenge Function();

final class AppLockChallenge {
  const AppLockChallenge({required this.result, required this.cancel});

  /// A settled result, including an error, means the native prompt has closed.
  final Future<bool> result;

  /// Cancellation is idempotent and acknowledges only once the prompt has
  /// closed. It may acknowledge even when the result callback was lost.
  final Future<void> Function() cancel;
}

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
  AppLockChallenge? _challenge;
  Completer<void>? _attempt;
  bool _verifiedWhileInactive = false;
  bool _cancelling = false;
  bool _disposed = false;
  Object _workspaceGeneration = Object();

  AppLockStatus get status => _status;
  AppLockPolicy? get policy => _policy;
  Stream<void> get changes => _changes.stream;
  Object get workspaceGeneration => _workspaceGeneration;
  Duration? get elapsedTime => _disposed ? null : _readTime();
  bool get canShowWorkspace =>
      _status == AppLockStatus.unenrolled ||
      (_status == AppLockStatus.unlocked &&
          _visibility == AppLockVisibility.active);
  bool get canUnlock =>
      _status == AppLockStatus.locked &&
      _visibility == AppLockVisibility.active &&
      !_cancelling;

  /// A read-only continuation may wait through a temporary cover. A lock
  /// invalidates its generation even if the user authenticates again later.
  Future<bool> waitForWorkspace(Object generation) async {
    bool valid() => !_disposed && _workspaceGeneration == generation;
    if (valid() && !canShowWorkspace) {
      await changes.firstWhere(
        (_) => !valid() || canShowWorkspace,
        orElse: () {},
      );
    }
    return valid() && canShowWorkspace;
  }

  Future<void> initialize() => _initialization ??= _load();

  Future<void> retryPolicyLoad() async {
    if (_disposed || _status != AppLockStatus.unavailable) return;
    _status = AppLockStatus.loading;
    _notify();
    await (_initialization = _load());
  }

  /// Rereads the authoritative marker after an enrollment attempt. A newly
  /// enrolled workspace requires a separate, current unlock challenge.
  Future<void> reloadAfterEnrollment() async {
    if (_disposed || _status != AppLockStatus.unenrolled) return;
    _status = AppLockStatus.loading;
    _notify();
    await (_initialization = _load());
  }

  bool canChangePolicy() {
    return _status == AppLockStatus.unlocked &&
        canStartProtectedAction(workspaceGeneration);
  }

  bool canStartProtectedAction(Object generation) {
    if (_disposed || _workspaceGeneration != generation) return false;
    _checkIdle();
    return _workspaceGeneration == generation && canShowWorkspace;
  }

  /// Reconciles a native policy write without granting a new unlock session.
  Future<void> refreshPolicy() async {
    try {
      final policy = await _readPolicy();
      if (_disposed) return;
      _checkIdle();
      if (policy == null) {
        lock();
        _policy = null;
        _status = AppLockStatus.unenrolled;
      } else {
        _policy = policy;
        if (_visibility == AppLockVisibility.background &&
            policy.lockOnBackground) {
          lock();
        } else {
          _checkIdle();
        }
      }
    } catch (_) {
      if (_disposed) return;
      lock();
      _status = AppLockStatus.unavailable;
    }
    _notify();
  }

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
    if (visibility == AppLockVisibility.background &&
        _status == AppLockStatus.locked) {
      _workspaceGeneration = Object();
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
    if (_challenge != null) {
      // An earlier cancellation failed or timed out. Retry closing the old
      // prompt before allowing a new one.
      final generation = _workspaceGeneration;
      await _cancelChallenge();
      if (_disposed ||
          !canUnlock ||
          _challenge != null ||
          _workspaceGeneration != generation) {
        return;
      }
    }
    final AppLockChallenge challenge;
    try {
      challenge = _authenticate();
    } catch (_) {
      return;
    }
    final attempt = Completer<void>();
    _attempt = attempt;
    _challenge = challenge;
    _status = AppLockStatus.authenticating;
    _notify();
    unawaited(
      challenge.result.then(
        (verified) => _finishChallenge(challenge, verified),
        onError: (Object error, StackTrace stack) =>
            _finishChallenge(challenge, false),
      ),
    );
    await attempt.future;
  }

  void _finishChallenge(AppLockChallenge challenge, bool verified) {
    if (_disposed || _challenge != challenge) return;
    _challenge = null;
    _cancelling = false;
    final attempt = _attempt;
    _attempt = null;
    if (attempt != null) {
      attempt.complete();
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

  Future<void> _cancelChallenge() async {
    final challenge = _challenge;
    if (challenge == null || _cancelling) return;
    _cancelling = true;
    _notify();
    try {
      await challenge.cancel().timeout(const Duration(seconds: 5));
      if (_challenge == challenge) _challenge = null;
    } catch (_) {
      // An unacknowledged cancellation never authorizes another prompt.
    } finally {
      if (!_disposed && (_challenge == null || _challenge == challenge)) {
        _cancelling = false;
        _notify();
      }
    }
  }

  void lock() {
    if (_disposed || _policy == null) return;
    _timer?.cancel();
    _attempt?.complete();
    _attempt = null;
    _verifiedWhileInactive = false;
    _lastActivity = null;
    _workspaceGeneration = Object();
    _status = AppLockStatus.locked;
    if (_challenge != null && !_cancelling) {
      unawaited(_cancelChallenge());
    } else {
      _notify();
    }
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
    lock();
    _disposed = true;
    _timer?.cancel();
    unawaited(_changes.close());
  }
}
