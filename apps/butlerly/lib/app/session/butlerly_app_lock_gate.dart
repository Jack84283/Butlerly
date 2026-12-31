import 'dart:async';
import 'dart:ui' as ui;

import 'package:butlerly/app/session/app_lock_handoffs.dart';
import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/design_system/components/butlerly_responsive_body.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Covers the workspace and the routerless recovery screens at the same root.
class ButlerlyAppLockGate extends StatefulWidget {
  const ButlerlyAppLockGate({
    required this.session,
    required this.child,
    required this.unenrolledChild,
    this.autoUnlockOnColdLaunch = false,
    this.mobileLock,
    super.key,
  });

  final AppLockSession session;
  final Widget child;
  final Widget unenrolledChild;
  final bool autoUnlockOnColdLaunch;
  final MobileAppLock? mobileLock;

  @override
  State<ButlerlyAppLockGate> createState() => _ButlerlyAppLockGateState();
}

class _ButlerlyAppLockGateState extends State<ButlerlyAppLockGate>
    with WidgetsBindingObserver {
  late final StreamSubscription<void> _subscription;
  late final AppLockHandoffs _handoffs = AppLockHandoffs(widget.session);
  final _workspacePointers = <int>{};
  late bool _offerColdUnlock = widget.autoUnlockOnColdLaunch;
  bool _coldUnlockScheduled = false;
  Object? _foregroundAttempt;
  int _deviceLockEpoch = 0;
  ({int timestamp, Completer<void> rasterized})? _frameToReveal;

  bool _isCurrentForeground(Object attempt) =>
      mounted && _foregroundAttempt == attempt;

  Future<void> _reconcileForeground(
    MobileAppLock mobileLock,
    Object attempt,
  ) async {
    for (var retry = 0; retry < 3; retry++) {
      final state = await mobileLock.foregroundState();
      if (!_isCurrentForeground(attempt)) return;
      if (state == null || state.deviceLockEpoch != _deviceLockEpoch) {
        widget.session.lock();
      }
      if (state != null) {
        _deviceLockEpoch = state.deviceLockEpoch;
        widget.session.setVisibility(AppLockVisibility.active);
        final rasterized = Completer<void>();
        final binding = WidgetsBinding.instance;
        binding.addPostFrameCallback((_) {
          if (!_isCurrentForeground(attempt) || rasterized.isCompleted) return;
          _frameToReveal = (
            timestamp: binding.currentSystemFrameTimeStamp.inMicroseconds,
            rasterized: rasterized,
          );
        });
        binding.ensureVisualUpdate();
        try {
          await rasterized.future.timeout(const Duration(seconds: 2));
          if (!_isCurrentForeground(attempt)) return;
          final revealed = await mobileLock.revealForeground(state.epoch);
          if (!_isCurrentForeground(attempt) || revealed) return;
        } on TimeoutException {
          if (!_isCurrentForeground(attempt)) return;
          if (!rasterized.isCompleted) rasterized.complete();
          _frameToReveal = null;
        }
        // A rejected epoch or unavailable frame is inconclusive. Draw the
        // locked workspace before making another attempt to lift the cover.
        widget.session.lock();
      }
    }
  }

  void _onRasterized(List<ui.FrameTiming> timings) {
    final frame = _frameToReveal;
    if (frame == null ||
        !timings.any(
          (timing) =>
              timing.timestampInMicroseconds(ui.FramePhase.vsyncStart) >=
              frame.timestamp,
        )) {
      return;
    }
    _frameToReveal = null;
    frame.rasterized.complete();
  }

  void _scheduleColdUnlock(AppLockSession session) {
    if (!_offerColdUnlock || _coldUnlockScheduled) return;
    if (session.status != AppLockStatus.loading &&
        session.status != AppLockStatus.locked) {
      _offerColdUnlock = false;
      return;
    }
    if (!session.canUnlock) return;
    _coldUnlockScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _coldUnlockScheduled = false;
      if (!session.canUnlock) return;
      _offerColdUnlock = false;
      unawaited(session.unlock());
    });
  }

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    if (widget.mobileLock != null) binding.addTimingsCallback(_onRasterized);
    binding.addSemanticsActionListener(_handleSemantics);
    HardwareKeyboard.instance.addHandler(_handleKey);
    didChangeAppLifecycleState(
      binding.lifecycleState ?? AppLifecycleState.detached,
    );
    _subscription = widget.session.changes.listen((_) {
      if (!widget.session.canShowWorkspace) {
        for (final pointer in _workspacePointers) {
          GestureBinding.instance.cancelPointer(pointer);
        }
        _workspacePointers.clear();
      }
      setState(() {});
    });
    unawaited(widget.session.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foregroundAttempt = null;
    _frameToReveal = null;
    final mobileLock = widget.mobileLock;
    if (state == AppLifecycleState.resumed && mobileLock != null) {
      final attempt = Object();
      _foregroundAttempt = attempt;
      unawaited(_reconcileForeground(mobileLock, attempt));
      return;
    }
    widget.session.setVisibility(switch (state) {
      AppLifecycleState.resumed => AppLockVisibility.active,
      AppLifecycleState.inactive => AppLockVisibility.inactive,
      AppLifecycleState.hidden ||
      AppLifecycleState.paused ||
      AppLifecycleState.detached => AppLockVisibility.background,
    });
  }

  bool _handleKey(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      widget.session.recordActivity();
    }
    return false;
  }

  void _handleSemantics(ui.SemanticsActionEvent event) =>
      widget.session.recordActivity();

  @override
  void dispose() {
    final binding = WidgetsBinding.instance;
    binding.removeObserver(this);
    if (widget.mobileLock != null) binding.removeTimingsCallback(_onRasterized);
    binding.removeSemanticsActionListener(_handleSemantics);
    HardwareKeyboard.instance.removeHandler(_handleKey);
    unawaited(_subscription.cancel());
    _handoffs.dispose();
    widget.session.lock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    _scheduleColdUnlock(session);
    if (session.status == AppLockStatus.unenrolled) {
      return widget.unenrolledChild;
    }
    final visible = session.canShowWorkspace;
    return Stack(
      fit: StackFit.expand,
      children: [
        // A covered, still-authorized workspace can resume in place. An
        // actual lock removes it and invalidates pending confirmations.
        if (session.status == AppLockStatus.unlocked)
          Offstage(
            key: ObjectKey(session.workspaceGeneration),
            offstage: !visible,
            child: ExcludeFocus(
              excluding: !visible,
              child: ExcludeSemantics(
                excluding: !visible,
                child: TickerMode(
                  enabled: visible,
                  child: Listener(
                    onPointerDown: (event) {
                      _workspacePointers.add(event.pointer);
                      session.recordActivity();
                    },
                    onPointerMove: (_) => session.recordActivity(),
                    onPointerPanZoomUpdate: (_) => session.recordActivity(),
                    onPointerUp: (event) =>
                        _workspacePointers.remove(event.pointer),
                    onPointerCancel: (event) =>
                        _workspacePointers.remove(event.pointer),
                    onPointerSignal: (_) => session.recordActivity(),
                    child: AppLockWorkspace(
                      handoffs: _handoffs,
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (!visible) _buildCover(context, session),
      ],
    );
  }

  Widget _buildCover(BuildContext context, AppLockSession session) {
    final strings = AppLocalizations.of(context);
    final locked = session.status == AppLockStatus.locked;
    final authenticating = session.status == AppLockStatus.authenticating;
    final message = switch (session.status) {
      AppLockStatus.loading => 'loading',
      AppLockStatus.unavailable => 'appLockUnavailable',
      AppLockStatus.authenticating => 'appLockAuthenticating',
      _ => 'appLockTitle',
    };
    return Scaffold(
      body: ButlerlyResponsiveBody(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(ButlerlySpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    liveRegion: authenticating,
                    child: Text(
                      strings.text(message),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (locked) ...[
                    const SizedBox(height: ButlerlySpacing.md),
                    Text(
                      strings.text('appLockUnlockHelp'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: ButlerlySpacing.md),
                    FilledButton(
                      onPressed: session.canUnlock ? session.unlock : null,
                      child: Text(strings.text('appLockUnlock')),
                    ),
                  ],
                  if (session.status == AppLockStatus.unavailable) ...[
                    const SizedBox(height: ButlerlySpacing.md),
                    FilledButton(
                      onPressed: session.retryPolicyLoad,
                      child: Text(strings.text('tryAgain')),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
