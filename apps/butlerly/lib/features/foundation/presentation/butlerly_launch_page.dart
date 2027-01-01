import 'dart:async';

import 'package:butlerly/app/session/butlerly_session_guard.dart';
import 'package:butlerly/design_system/components/butlerly_brand_icon.dart';
import 'package:butlerly/design_system/theme/butlerly_responsive_design_tokens.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Branded surface shared by startup, inactivity resets, and App Lock.
class ButlerlyLaunchSurface extends StatelessWidget {
  const ButlerlyLaunchSurface({
    this.footer,
    this.screenKey = const ValueKey('butlerly-launch-screen'),
    super.key,
  });

  final Widget? footer;
  final Key screenKey;

  static TextStyle taglineStyle(BuildContext context) =>
      ButlerlyTypography.editorialText(
        context.designTokens.homeTypography.subtitle(
          Theme.of(context).textTheme.bodySmall ?? const TextStyle(),
        ),
      ).copyWith(color: context.colors.warning);

  @override
  Widget build(BuildContext context) {
    final branding = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ButlerlyBrandIcon(size: 80),
        const SizedBox(height: ButlerlySpacing.section),
        Text(
          context.l10n.text('appName'),
          style: Theme.of(context).textTheme.displaySmall,
        ),
        const SizedBox(height: ButlerlySpacing.compact),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ButlerlySpacing.section,
          ),
          child: Text(
            context.l10n.text('brandTagline'),
            key: const ValueKey('butlerly-launch-tagline'),
            textAlign: TextAlign.center,
            softWrap: true,
            style: taglineStyle(context),
          ),
        ),
        if (footer != null) ...[
          const SizedBox(height: ButlerlySpacing.section),
          footer!,
        ],
      ],
    );
    return Scaffold(
      key: screenKey,
      backgroundColor: context.colors.background,
      body: SizedBox.expand(
        key: const ValueKey('butlerly-launch-content'),
        child: Semantics(
          label: context.l10n.text('appName'),
          child: footer == null
              ? Center(child: branding)
              : SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        vertical: ButlerlySpacing.lg,
                      ),
                      child: branding,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// In-app launch route used when a running Butlerly session is reset after
/// inactivity. Cold application startup uses [ButlerlyLaunchSurface] from the
/// startup gate so initialization and the five-second brand window happen on
/// one surface instead of two sequential launch screens.
class ButlerlyLaunchPage extends StatefulWidget {
  const ButlerlyLaunchPage({
    this.duration = ButlerlySessionConfig.launchDuration,
    this.elapsedNow,
    super.key,
  });

  final Duration duration;

  /// Injectable monotonic elapsed-time source for tests. Production owns a
  /// [Stopwatch], matching the inactivity guard's clock semantics.
  final ButlerlyElapsedNow? elapsedNow;

  @override
  State<ButlerlyLaunchPage> createState() => _ButlerlyLaunchPageState();
}

class _ButlerlyLaunchPageState extends State<ButlerlyLaunchPage>
    with WidgetsBindingObserver {
  Timer? _timer;
  Stopwatch? _ownedElapsedClock;
  late ButlerlyElapsedNow _elapsedNow;
  Duration? _startedAt;
  late Duration _remaining;
  late bool _foreground;

  @override
  void initState() {
    super.initState();
    _installElapsedClock(widget.elapsedNow);
    WidgetsBinding.instance.addObserver(this);
    _remaining = widget.duration;
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _foreground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    if (_foreground) _startCountdown();
  }

  @override
  void didUpdateWidget(covariant ButlerlyLaunchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clockChanged = !identical(oldWidget.elapsedNow, widget.elapsedNow);
    final durationChanged = oldWidget.duration != widget.duration;
    if (!clockChanged && !durationChanged) return;

    if (clockChanged && _foreground) _pauseCountdown();
    if (clockChanged) _installElapsedClock(widget.elapsedNow);
    if (durationChanged) {
      _timer?.cancel();
      _timer = null;
      _startedAt = null;
      _remaining = widget.duration;
    }
    if (_foreground) _startCountdown();
  }

  void _installElapsedClock(ButlerlyElapsedNow? injected) {
    _ownedElapsedClock?.stop();
    _ownedElapsedClock = null;
    if (injected != null) {
      _elapsedNow = injected;
      return;
    }
    final stopwatch = Stopwatch()..start();
    _ownedElapsedClock = stopwatch;
    _elapsedNow = () => stopwatch.elapsed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_foreground) return;
        _foreground = true;
        if (_remaining <= Duration.zero) {
          _finish();
        } else {
          _startCountdown();
        }
        return;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        if (!_foreground) return;
        _foreground = false;
        _pauseCountdown();
        return;
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    if (!_foreground || _remaining <= Duration.zero) return;
    _startedAt = _elapsedNow();
    _timer = Timer(_remaining, _finish);
  }

  void _pauseCountdown() {
    _timer?.cancel();
    _timer = null;
    final startedAt = _startedAt;
    _startedAt = null;
    if (startedAt == null) return;
    final rawElapsed = _elapsedNow() - startedAt;
    final elapsed = rawElapsed.isNegative ? Duration.zero : rawElapsed;
    if (elapsed <= Duration.zero) return;
    _remaining = elapsed >= _remaining ? Duration.zero : _remaining - elapsed;
  }

  void _finish() {
    _timer?.cancel();
    _timer = null;
    _startedAt = null;
    _remaining = Duration.zero;
    if (mounted) {
      context.go('/');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ownedElapsedClock?.stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const ButlerlyLaunchSurface();
}
