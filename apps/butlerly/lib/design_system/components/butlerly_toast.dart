import 'dart:async';

import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// An owned toast can only dismiss the same notification it created.
///
/// Disposing a route must never dismiss a newer toast posted by another route.
final class ButlerlyToastHandle {
  ButlerlyToastHandle._(this._messenger, this._token);

  final ScaffoldMessengerState _messenger;
  final Object _token;

  void dismissAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_messenger.mounted ||
          !identical(ButlerlyToast._activeToast[_messenger], _token)) {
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

  /// Kept for source compatibility with callers and tests written before the
  /// transient notification contract was generalized.
  static const successDuration = transientDuration;
  static const _manualDismissDuration = Duration(days: 36500);
  static final Expando<Object> _activeToast = Expando<Object>('active-toast');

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
    final messenger = ScaffoldMessenger.of(context);
    // Every Butlerly toast invalidates earlier route-owned dismissals.
    final token = Object();
    _activeToast[messenger] = token;
    // Display the most recent operation status, not a queue of stale toasts.
    messenger.removeCurrentSnackBar();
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
            child: Text(message, style: TextStyle(color: foreground)),
          ),
        ),
      ],
    );
    final content = persistent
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
                      onPressed: onDetails,
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF202020),
                        side: BorderSide.none,
                      ),
                      child: Text(detailsLabel!),
                    ),
                    IconButton(
                      key: const ValueKey('butlerly-toast-close'),
                      onPressed: messenger.hideCurrentSnackBar,
                      tooltip: closeLabel,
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
    final controller = messenger.showSnackBar(
      SnackBar(
        key: ValueKey('butlerly-${status.name}-toast'),
        backgroundColor: background,
        behavior: SnackBarBehavior.floating,
        duration: persistent ? _manualDismissDuration : duration,
        action: !persistent && actionLabel != null && onAction != null
            ? SnackBarAction(
                label: actionLabel,
                textColor: foreground,
                onPressed: onAction,
              )
            : null,
        content: Semantics(
          container: true,
          liveRegion: true,
          label: '${_semanticStatusLabel(context, status)}: $message',
          child: content,
        ),
      ),
    );
    unawaited(
      controller.closed.then((_) {
        if (identical(_activeToast[messenger], token)) {
          _activeToast[messenger] = null;
        }
      }),
    );
    return ButlerlyToastHandle._(messenger, token);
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
}

enum ButlerlyToastStatus { success, information, warning, error }
