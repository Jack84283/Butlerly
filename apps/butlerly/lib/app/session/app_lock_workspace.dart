import 'package:butlerly/app/session/app_lock_handoffs.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Supplies the current workspace session to presentation entry points.
class AppLockWorkspace extends InheritedNotifier<AppLockHandoffs> {
  const AppLockWorkspace({
    required AppLockHandoffs handoffs,
    required super.child,
    super.key,
  }) : super(notifier: handoffs);

  static AppLockHandoffs? handoffsOf(
    BuildContext context, {
    bool listen = false,
  }) =>
      (listen
              ? context.dependOnInheritedWidgetOfExactType<AppLockWorkspace>()
              : context.getInheritedWidgetOfExactType<AppLockWorkspace>())
          ?.notifier;

  static AppLockSession? sessionOf(BuildContext context) =>
      handoffsOf(context)?.session;

  /// Recheck this authorization immediately before each deferred user action.
  /// An actual lock permanently invalidates the original intent.
  static bool Function() authorizeCommand(BuildContext context) {
    final session = sessionOf(context);
    final generation = session?.workspaceGeneration;
    return () =>
        context.mounted &&
        (session == null || session.canStartProtectedAction(generation!));
  }

  /// Rechecks an intent after it reaches the financial write queue. Once the
  /// operation starts, its normal atomic completion and refresh rules apply.
  static Future<T?> runAuthorized<T extends Object>(
    bool Function() authorized,
    AnalysisConsistencyGate? gate,
    Future<T> Function() operation,
  ) {
    Future<T?> start() async => authorized() ? operation() : null;
    return gate == null ? start() : gate.runExclusive(start);
  }

  static List<TextInputFormatter>? textInputFormatters(BuildContext context) {
    final session = sessionOf(context);
    if (session == null) return null;
    // EditableText invokes formatters for user edits, including IME composing
    // updates. Controller assignments bypass this path.
    return [
      TextInputFormatter.withFunction((oldValue, newValue) {
        if (!session.canShowWorkspace) return oldValue;
        session.recordActivity();
        return session.canShowWorkspace ? newValue : oldValue;
      }),
    ];
  }
}
