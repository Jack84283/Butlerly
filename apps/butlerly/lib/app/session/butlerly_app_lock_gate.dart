import 'dart:async';
import 'dart:ui' as ui;

import 'package:butlerly/app/session/app_lock_handoffs.dart';
import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/design_system/components/butlerly_brand_icon.dart';
import 'package:butlerly/design_system/components/butlerly_responsive_body.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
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
  int? _foregroundAttempt;
  int _deviceLockEpoch = 0;
  ({int epoch, int attempt})? _safeFrame;
  bool _resumed = false;
  bool _foregroundFailed = false;
  bool _foregroundRetrying = false;

  void _retryForeground() {
    final mobileLock = widget.mobileLock;
    if (mobileLock == null ||
        !_resumed ||
        !_foregroundFailed ||
        _foregroundRetrying) {
      return;
    }
    unawaited(_reconcileForeground(mobileLock));
  }

  Future<void> _reconcileForeground(MobileAppLock mobileLock) async {
    if (_foregroundFailed || _safeFrame != null) {
      setState(() {
        _foregroundRetrying = true;
        _safeFrame = null;
      });
    }
    for (var retry = 0; retry < 3; retry++) {
      final attempt = mobileLock.beginForegroundAttempt();
      _foregroundAttempt = attempt;
      final state = await mobileLock.foregroundState(attempt);
      if (!mounted || !_resumed || _foregroundAttempt != attempt) return;
      if (state == null || state.deviceLockEpoch != _deviceLockEpoch) {
        widget.session.lock();
      }
      if (state == null) continue;
      _deviceLockEpoch = state.deviceLockEpoch;
      widget.session.setVisibility(AppLockVisibility.active);
      setState(() {
        _foregroundFailed = false;
        _foregroundRetrying = false;
        _safeFrame = state.covered
            ? (epoch: state.epoch, attempt: attempt)
            : null;
      });
      return;
    }
    if (mounted && _resumed) {
      setState(() {
        _foregroundFailed = true;
        _foregroundRetrying = false;
      });
    }
  }

  Future<void> _onNativeForegroundEvent(MethodCall call) async {
    final mobileLock = widget.mobileLock;
    if (!mounted || !_resumed || mobileLock == null) return;
    if (call.method == 'retryForeground') {
      unawaited(_reconcileForeground(mobileLock));
    } else if (call.method == 'safeFramePresented' &&
        call.arguments == _safeFrame?.attempt) {
      setState(() => _safeFrame = null);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mobileLock = widget.mobileLock;
    if (mobileLock == null) return;
    unawaited(
      mobileLock.configurePrivacyCover(
        background: context.colors.background.toARGB32(),
        foreground: context.colors.primaryText.toARGB32(),
        retry: context.l10n.text('tryAgain'),
      ),
    );
  }

  void _scheduleColdUnlock(AppLockSession session) {
    if (!_offerColdUnlock ||
        _coldUnlockScheduled ||
        _safeFrame != null ||
        _foregroundFailed) {
      return;
    }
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
    widget.mobileLock?.setForegroundHandler(_onNativeForegroundEvent);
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
    _resumed = state == AppLifecycleState.resumed;
    _foregroundAttempt = null;
    _safeFrame = null;
    _foregroundFailed = false;
    _foregroundRetrying = false;
    final mobileLock = widget.mobileLock;
    if (_resumed && mobileLock != null) {
      unawaited(_reconcileForeground(mobileLock));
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
    widget.mobileLock?.setForegroundHandler(null);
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
    final unenrolled = session.status == AppLockStatus.unenrolled;
    final frame = _safeFrame;
    final visible = session.canShowWorkspace;
    return Stack(
      fit: StackFit.expand,
      children: [
        // A covered, still-authorized workspace can resume in place. An
        // actual lock removes it and invalidates pending confirmations.
        if (unenrolled && !_foregroundFailed) widget.unenrolledChild,
        if (!unenrolled && session.status == AppLockStatus.unlocked)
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
        if (_foregroundFailed || (!unenrolled && !visible))
          _buildCover(context, session),
        if (frame != null)
          Positioned(
            top: 0,
            left: 0,
            width: 1,
            height: 1,
            child: _SafeForegroundFrame(
              key: ValueKey(frame),
              epoch: frame.epoch,
              attempt: frame.attempt,
            ),
          ),
      ],
    );
  }

  Widget _buildCover(BuildContext context, AppLockSession session) {
    final strings = AppLocalizations.of(context);
    final locked = session.status == AppLockStatus.locked && !_foregroundFailed;
    final authenticating = session.status == AppLockStatus.authenticating;
    final message = _foregroundFailed
        ? 'appLockForegroundUnavailable'
        : switch (session.status) {
            AppLockStatus.loading => 'loading',
            AppLockStatus.unavailable => 'appLockUnavailable',
            AppLockStatus.authenticating => 'appLockAuthenticating',
            _ => 'appLockTitle',
          };
    return Scaffold(
      backgroundColor: context.colors.background,
      body: ButlerlyResponsiveBody(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(ButlerlySpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ButlerlyBrandIcon(size: 80),
                  const SizedBox(height: ButlerlySpacing.section),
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
                  if (_foregroundFailed ||
                      session.status == AppLockStatus.unavailable) ...[
                    const SizedBox(height: ButlerlySpacing.md),
                    FilledButton(
                      onPressed: _foregroundRetrying
                          ? null
                          : (_foregroundFailed
                                ? _retryForeground
                                : session.retryPolicyLoad),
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

/// The native platform view only acknowledges the frame in which the engine
/// composites it. Creating the widget or finishing Flutter layout cannot lift
/// the cover. The marker is transparent, noninteractive, and scoped to one
/// foreground attempt.
class _SafeForegroundFrame extends StatelessWidget {
  const _SafeForegroundFrame({
    required this.epoch,
    required this.attempt,
    super.key,
  });

  final int epoch;
  final int attempt;
  static const _type = 'butlerly/app_lock_frame';

  @override
  Widget build(BuildContext context) {
    final args = {'epoch': epoch, 'attempt': attempt};
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return ExcludeSemantics(
        child: UiKitView(
          viewType: _type,
          creationParams: args,
          creationParamsCodec: const StandardMessageCodec(),
        ),
      );
    }
    return ExcludeSemantics(
      child: PlatformViewLink(
        viewType: _type,
        surfaceFactory: (context, controller) => AndroidViewSurface(
          controller: controller as AndroidViewController,
          gestureRecognizers: const {},
          hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        ),
        onCreatePlatformView: (params) =>
            PlatformViewsService.initExpensiveAndroidView(
                id: params.id,
                viewType: _type,
                layoutDirection: Directionality.of(context),
                creationParams: args,
                creationParamsCodec: const StandardMessageCodec(),
              )
              ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
              ..create(),
      ),
    );
  }
}
