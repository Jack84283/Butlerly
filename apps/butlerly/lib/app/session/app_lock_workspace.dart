import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Supplies the current workspace session to presentation entry points.
class AppLockWorkspace extends InheritedWidget {
  const AppLockWorkspace({
    required this.session,
    required super.child,
    super.key,
  });

  final AppLockSession session;

  static AppLockSession? sessionOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppLockWorkspace>()?.session;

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

  @override
  bool updateShouldNotify(AppLockWorkspace oldWidget) =>
      session != oldWidget.session;
}
