import 'dart:async';

import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Declares application chrome that a floating Butlerly toast must clear.
///
/// Compact and Medium primary navigation is intentionally drawn over the page
/// body instead of using [Scaffold.bottomNavigationBar]. The region keeps that
/// app-owned geometry explicit without coupling the design-system component to
/// the navigation implementation.
class ButlerlyToastViewport extends StatefulWidget {
  const ButlerlyToastViewport({
    required this.bottomInset,
    this.leftInset = 0,
    this.rightInset = 0,
    this.maxWidth,
    required this.child,
    super.key,
  });

  final double bottomInset;
  final double leftInset;
  final double rightInset;
  final double? maxWidth;
  final Widget child;

  static double bottomInsetOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_ButlerlyToastViewportScope>()
          ?.bottomInset ??
      0;

  @override
  State<ButlerlyToastViewport> createState() => _ButlerlyToastViewportState();
}

class _ButlerlyToastViewportState extends State<ButlerlyToastViewport> {
  final Object _registrationToken = Object();
  ScaffoldMessengerState? _messenger;
  bool _routeIsCurrent = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _registerViewport();
  }

  @override
  void didUpdateWidget(ButlerlyToastViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    _registerViewport();
  }

  void _registerViewport() {
    final nextMessenger = ScaffoldMessenger.maybeOf(context);
    final nextRouteIsCurrent = ModalRoute.isCurrentOf(context) ?? true;
    if (!identical(_messenger, nextMessenger)) {
      final previousMessenger = _messenger;
      if (previousMessenger != null) {
        ButlerlyToast._unregisterViewport(
          previousMessenger,
          _registrationToken,
        );
      }
      _messenger = nextMessenger;
    }
    _routeIsCurrent = nextRouteIsCurrent;
    if (nextMessenger != null && nextRouteIsCurrent) {
      ButlerlyToast._registerViewport(
        nextMessenger,
        _registrationToken,
        bottomInset: widget.bottomInset,
        leftInset: widget.leftInset,
        rightInset: widget.rightInset,
        maxWidth: widget.maxWidth,
        viewportWidth: MediaQuery.sizeOf(context).width,
      );
    } else if (nextMessenger != null) {
      ButlerlyToast._unregisterViewport(nextMessenger, _registrationToken);
    }
  }

  @override
  void dispose() {
    final messenger = _messenger;
    if (messenger != null) {
      ButlerlyToast._unregisterViewport(messenger, _registrationToken);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep this State dependent on window geometry so active feedback is
    // re-presented at the correct content center after resize or rotation.
    MediaQuery.sizeOf(context);
    return _ButlerlyToastViewportScope(
      bottomInset: _routeIsCurrent ? widget.bottomInset : 0,
      child: widget.child,
    );
  }
}

class _ButlerlyToastViewportScope extends InheritedWidget {
  const _ButlerlyToastViewportScope({
    required this.bottomInset,
    required super.child,
  });

  final double bottomInset;

  @override
  bool updateShouldNotify(_ButlerlyToastViewportScope oldWidget) =>
      bottomInset != oldWidget.bottomInset;
}

/// An owned toast can only dismiss the same notification it created.
///
/// Disposing a route must never dismiss a newer toast posted by another route.
final class ButlerlyToastHandle {
  ButlerlyToastHandle._(this._messenger, this._token);

  ButlerlyToastHandle._inactive(this._messenger) : _token = null;

  final ScaffoldMessengerState _messenger;
  final Object? _token;

  void dismissAfterFrame() {
    final token = _token;
    if (token == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_messenger.mounted ||
          !identical(ButlerlyToast._activeToast[_messenger]?.token, token)) {
        return;
      }
      ButlerlyToast._activeToast[_messenger] = null;
      _messenger.removeCurrentSnackBar();
    });
    // Registering a post-frame callback alone does not schedule a frame.
    // Ensure cleanup also completes when navigation leaves the app idle.
    WidgetsBinding.instance.scheduleFrame();
  }
}

/// Shared visual and dismissal rules for status notifications.
///
/// Transient success, information, warning, and error feedback uses semantic
/// status colors and is dismissed after five seconds by default. Persistent
/// errors are retained until explicitly closed, with a Details action that
/// does not dismiss the notification.
///
/// Flutter's Snackbar API requires a duration even for a manually dismissed
/// message. The deliberately very long error duration is a compatibility
/// fallback; the visible Close control is the intended dismissal path.
abstract final class ButlerlyToast {
  static const transientDuration = Duration(seconds: 5);

  @visibleForTesting
  static void Function(ButlerlyToastStatus status, bool persistent)?
  presentationObserverForTesting;

  /// Kept for source compatibility with callers and tests written before the
  /// transient notification contract was generalized.
  static const successDuration = transientDuration;
  static const _manualDismissDuration = Duration(days: 36500);
  static final Expando<_ActiveButlerlyToast> _activeToast =
      Expando<_ActiveButlerlyToast>('active-toast');
  static final Expando<_ButlerlyToastViewportRegistration>
  _viewportByMessenger = Expando<_ButlerlyToastViewportRegistration>(
    'toast-viewport',
  );
  static final Expando<bool> _viewportRefreshPending = Expando<bool>(
    'toast-viewport-refresh-pending',
  );

  static void success(
    BuildContext context,
    String message, {
    Duration duration = transientDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    context,
    message: message,
    status: ButlerlyToastStatus.success,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  /// Shows success feedback on a messenger retained across route disposal.
  static void successOn(
    ScaffoldMessengerState messenger,
    String message, {
    Duration duration = transientDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    messenger.context,
    messenger: messenger,
    message: message,
    status: ButlerlyToastStatus.success,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  /// Publishes retained success feedback after the current route or sheet has
  /// finished closing, without reading from a disposed feature context.
  static void successOnNextFrame(
    ScaffoldMessengerState messenger,
    String message, {
    Duration duration = transientDuration,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!messenger.mounted) return;
      successOn(messenger, message, duration: duration);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  static void info(
    BuildContext context,
    String message, {
    Duration duration = transientDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    context,
    message: message,
    status: ButlerlyToastStatus.information,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static void warning(
    BuildContext context,
    String message, {
    Duration duration = transientDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    context,
    message: message,
    status: ButlerlyToastStatus.warning,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  /// Shows warning feedback on a messenger retained across route disposal.
  static void warningOn(
    ScaffoldMessengerState messenger,
    String message, {
    Duration duration = transientDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    messenger.context,
    messenger: messenger,
    message: message,
    status: ButlerlyToastStatus.warning,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static void transientError(
    BuildContext context,
    String message, {
    Duration duration = transientDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    context,
    message: message,
    status: ButlerlyToastStatus.error,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  /// Shows a transient notification whose originating route owns its action.
  ///
  /// The returned handle lets route disposal remove only this notification;
  /// it cannot dismiss newer feedback published by another route.
  static ButlerlyToastHandle ownedTransient(
    BuildContext context,
    String message, {
    required ButlerlyToastStatus status,
    Duration duration = transientDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    context,
    message: message,
    status: status,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static void error(
    BuildContext context,
    String message, {
    required String closeLabel,
    required String detailsLabel,
    required VoidCallback onDetails,
  }) {
    _show(
      context,
      message: message,
      status: ButlerlyToastStatus.error,
      persistent: true,
      closeLabel: closeLabel,
      detailsLabel: detailsLabel,
      onDetails: onDetails,
    );
  }

  /// Returns an ownership handle for errors tied to a particular route.
  static ButlerlyToastHandle ownedError(
    BuildContext context,
    String message, {
    required String closeLabel,
    required String detailsLabel,
    required VoidCallback onDetails,
  }) => _show(
    context,
    message: message,
    status: ButlerlyToastStatus.error,
    persistent: true,
    closeLabel: closeLabel,
    detailsLabel: detailsLabel,
    onDetails: onDetails,
  );

  static ButlerlyToastHandle _show(
    BuildContext context, {
    ScaffoldMessengerState? messenger,
    required String message,
    required ButlerlyToastStatus status,
    bool persistent = false,
    Duration duration = transientDuration,
    String? actionLabel,
    VoidCallback? onAction,
    String? closeLabel,
    String? detailsLabel,
    VoidCallback? onDetails,
  }) {
    final colors = context.colors;
    final background = switch (status) {
      ButlerlyToastStatus.success => colors.success,
      ButlerlyToastStatus.information => colors.info,
      ButlerlyToastStatus.warning => colors.warning,
      ButlerlyToastStatus.error => colors.error,
    };
    final foreground =
        ThemeData.estimateBrightnessForColor(background) == Brightness.dark
        ? Colors.white
        : Colors.black;
    final targetMessenger = messenger ?? ScaffoldMessenger.of(context);
    final activeToast = _activeToast[targetMessenger];
    // An unresolved persistent error keeps its recovery controls until the
    // user closes it or its owner explicitly resolves it. Transient feedback
    // is intentionally suppressed instead of queueing stale operation results.
    if (!persistent && activeToast?.persistent == true) {
      return ButlerlyToastHandle._inactive(targetMessenger);
    }

    // A new visible Butlerly toast invalidates earlier route-owned dismissals.
    final token = Object();
    final toast = _ActiveButlerlyToast(
      token: token,
      persistent: persistent,
      initialDuration: duration,
      expiresAt: persistent ? null : DateTime.now().add(duration),
      presentation: _ButlerlyToastPresentation(
        message: message,
        status: status,
        background: background,
        foreground: foreground,
        semanticLabel: '${_semanticStatusLabel(context, status)}: $message',
        actionLabel: actionLabel,
        onAction: onAction,
        closeLabel: closeLabel,
        detailsLabel: detailsLabel,
        onDetails: onDetails,
      ),
    );
    _activeToast[targetMessenger] = toast;
    _present(targetMessenger, toast, replaceCurrent: activeToast != null);
    return ButlerlyToastHandle._(targetMessenger, token);
  }

  static void _present(
    ScaffoldMessengerState messenger,
    _ActiveButlerlyToast toast, {
    required bool replaceCurrent,
  }) {
    final duration = toast.revision == 0
        ? toast.initialDuration
        : toast.remainingDuration;
    if (!toast.persistent && duration <= Duration.zero) {
      if (identical(_activeToast[messenger], toast)) {
        _activeToast[messenger] = null;
      }
      if (replaceCurrent) messenger.removeCurrentSnackBar();
      return;
    }

    toast.margin = _responsiveMargin(messenger);
    final revision = ++toast.revision;
    if (replaceCurrent) messenger.removeCurrentSnackBar();
    presentationObserverForTesting?.call(
      toast.presentation.status,
      toast.persistent,
    );
    final controller = messenger.showSnackBar(
      _buildSnackBar(messenger, toast, duration),
      snackBarAnimationStyle: _disableAnimations(messenger)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(),
    );
    unawaited(
      controller.closed.then((_) {
        if (identical(_activeToast[messenger], toast) &&
            toast.revision == revision) {
          _activeToast[messenger] = null;
        }
      }),
    );
  }

  static bool _disableAnimations(ScaffoldMessengerState messenger) =>
      MediaQuery.maybeDisableAnimationsOf(messenger.context) ?? false;

  static SnackBar _buildSnackBar(
    ScaffoldMessengerState messenger,
    _ActiveButlerlyToast toast,
    Duration duration,
  ) {
    final presentation = toast.presentation;
    final status = presentation.status;
    final foreground = presentation.foreground;
    final messageRow = Row(
      children: [
        ExcludeSemantics(
          child: Icon(switch (status) {
            ButlerlyToastStatus.success => Icons.check_circle_outline_rounded,
            ButlerlyToastStatus.information => Icons.info_outline_rounded,
            ButlerlyToastStatus.warning => Icons.warning_amber_rounded,
            ButlerlyToastStatus.error => Icons.error_outline_rounded,
          }, color: foreground),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ExcludeSemantics(
            child: Text(
              presentation.message,
              style: TextStyle(color: foreground),
            ),
          ),
        ),
      ],
    );
    final content = toast.persistent
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              messageRow,
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // The app-wide TextButton/IconButton themes can supply a
                    // white background. Explicitly pair the persistent error
                    // actions' white surface with dark labels/icons.
                    TextButton(
                      key: const ValueKey('butlerly-toast-details'),
                      onPressed: presentation.onDetails,
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF202020),
                        side: BorderSide.none,
                      ),
                      child: Text(presentation.detailsLabel!),
                    ),
                    IconButton(
                      key: const ValueKey('butlerly-toast-close'),
                      onPressed: () {
                        if (identical(_activeToast[messenger], toast)) {
                          _activeToast[messenger] = null;
                        }
                        // Reduce Motion can change while a persistent error is
                        // visible. Its presentation controller may be stale.
                        if (_disableAnimations(messenger)) {
                          messenger.removeCurrentSnackBar(
                            reason: SnackBarClosedReason.hide,
                          );
                        } else {
                          messenger.hideCurrentSnackBar();
                        }
                      },
                      tooltip: presentation.closeLabel,
                      icon: const Icon(Icons.close_rounded),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF202020),
                        side: BorderSide.none,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          )
        : messageRow;
    return SnackBar(
      key: ValueKey('butlerly-${status.name}-toast'),
      backgroundColor: presentation.background,
      behavior: SnackBarBehavior.floating,
      margin: toast.margin,
      duration: toast.persistent ? _manualDismissDuration : duration,
      action:
          !toast.persistent &&
              presentation.actionLabel != null &&
              presentation.onAction != null
          ? SnackBarAction(
              label: presentation.actionLabel!,
              textColor: foreground,
              onPressed: presentation.onAction!,
            )
          : null,
      content: Semantics(
        key: ValueKey('butlerly-${status.name}-toast-content'),
        container: true,
        liveRegion: true,
        label: presentation.semanticLabel,
        child: content,
      ),
    );
  }

  static String _semanticStatusLabel(
    BuildContext context,
    ButlerlyToastStatus status,
  ) => context.l10n.text(switch (status) {
    ButlerlyToastStatus.success => 'notificationSuccess',
    ButlerlyToastStatus.information => 'notificationInformation',
    ButlerlyToastStatus.warning => 'notificationWarning',
    ButlerlyToastStatus.error => 'notificationError',
  });

  static EdgeInsets? _responsiveMargin(ScaffoldMessengerState messenger) {
    final viewport = _viewportByMessenger[messenger];
    if (viewport == null) return null;
    final bottomInset = viewport.bottomInset;
    final leftInset = viewport.leftInset;
    final rightInset = viewport.rightInset;
    final maxWidth = viewport.maxWidth;
    final availableWidth = viewport.viewportWidth - leftInset - rightInset;
    const horizontalMargin = ButlerlySpacing.standard;
    final centeredMargin =
        (maxWidth == null
                ? horizontalMargin
                : ((availableWidth - maxWidth) / 2).clamp(
                    horizontalMargin,
                    double.infinity,
                  ))
            .toDouble();

    // Preserve Flutter's floating Snackbar defaults while reserving the exact
    // app-chrome region declared by ButlerlyToastViewport. Wide layouts add
    // the rail to the leading margin and constrain the toast to the content
    // area's shared readable-width token, so the toast is centered on the
    // active page rather than the entire application window.
    return EdgeInsets.fromLTRB(
      leftInset + centeredMargin,
      ButlerlySpacing.micro,
      rightInset + centeredMargin,
      ButlerlySpacing.small + bottomInset,
    );
  }

  static void _registerViewport(
    ScaffoldMessengerState messenger,
    Object token, {
    required double bottomInset,
    required double leftInset,
    required double rightInset,
    required double? maxWidth,
    required double viewportWidth,
  }) {
    final current = _viewportByMessenger[messenger];
    if (identical(current?.token, token) &&
        current?.bottomInset == bottomInset &&
        current?.leftInset == leftInset &&
        current?.rightInset == rightInset &&
        current?.maxWidth == maxWidth &&
        current?.viewportWidth == viewportWidth) {
      return;
    }
    _viewportByMessenger[messenger] = _ButlerlyToastViewportRegistration(
      token,
      bottomInset: bottomInset,
      leftInset: leftInset,
      rightInset: rightInset,
      maxWidth: maxWidth,
      viewportWidth: viewportWidth,
    );
    _refreshActiveToastForViewport(messenger);
  }

  static void _unregisterViewport(
    ScaffoldMessengerState messenger,
    Object token,
  ) {
    if (identical(_viewportByMessenger[messenger]?.token, token)) {
      _viewportByMessenger[messenger] = null;
      _refreshActiveToastForViewport(messenger);
    }
  }

  static void _refreshActiveToastForViewport(ScaffoldMessengerState messenger) {
    if (_viewportRefreshPending[messenger] == true) return;
    _viewportRefreshPending[messenger] = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _viewportRefreshPending[messenger] = false;
      if (!messenger.mounted) return;
      final toast = _activeToast[messenger];
      if (toast == null) return;
      final nextMargin = _responsiveMargin(messenger);
      if (nextMargin == toast.margin) return;
      _present(messenger, toast, replaceCurrent: true);
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}

enum ButlerlyToastStatus { success, information, warning, error }

final class _ActiveButlerlyToast {
  _ActiveButlerlyToast({
    required this.token,
    required this.persistent,
    required this.initialDuration,
    required this.expiresAt,
    required this.presentation,
  });

  final Object token;
  final bool persistent;
  final Duration initialDuration;
  final DateTime? expiresAt;
  final _ButlerlyToastPresentation presentation;
  EdgeInsets? margin;
  int revision = 0;

  Duration get remainingDuration =>
      expiresAt?.difference(DateTime.now()) ?? Duration.zero;
}

final class _ButlerlyToastPresentation {
  const _ButlerlyToastPresentation({
    required this.message,
    required this.status,
    required this.background,
    required this.foreground,
    required this.semanticLabel,
    required this.actionLabel,
    required this.onAction,
    required this.closeLabel,
    required this.detailsLabel,
    required this.onDetails,
  });

  final String message;
  final ButlerlyToastStatus status;
  final Color background;
  final Color foreground;
  final String semanticLabel;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? closeLabel;
  final String? detailsLabel;
  final VoidCallback? onDetails;
}

final class _ButlerlyToastViewportRegistration {
  const _ButlerlyToastViewportRegistration(
    this.token, {
    required this.bottomInset,
    required this.leftInset,
    required this.rightInset,
    required this.maxWidth,
    required this.viewportWidth,
  });

  final Object token;
  final double bottomInset;
  final double leftInset;
  final double rightInset;
  final double? maxWidth;
  final double viewportWidth;
}
