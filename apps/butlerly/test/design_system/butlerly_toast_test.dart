import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('success toast uses green and expires after five seconds', (
    tester,
  ) async {
    late BuildContext toastContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              toastContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    ButlerlyToast.success(toastContext, 'Encrypted backup saved');
    await tester.pump();
    await tester.pumpAndSettle();
    final snackbar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackbar.backgroundColor, ButlerlySemanticColors.light.success);
    expect(snackbar.duration, const Duration(seconds: 5));
    expect(snackbar.margin, isNull);
    expect(find.text('Encrypted backup saved'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Encrypted backup saved'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Encrypted backup saved'), findsNothing);
  });

  testWidgets(
    'information, warning, and transient error use semantic styling',
    (tester) async {
      late BuildContext toastContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                toastContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      final cases =
          <({VoidCallback show, Color color, IconData icon, String key})>[
            (
              show: () =>
                  ButlerlyToast.info(toastContext, 'Information message'),
              color: ButlerlySemanticColors.light.info,
              icon: Icons.info_outline_rounded,
              key: 'butlerly-information-toast',
            ),
            (
              show: () =>
                  ButlerlyToast.warning(toastContext, 'Warning message'),
              color: ButlerlySemanticColors.light.warning,
              icon: Icons.warning_amber_rounded,
              key: 'butlerly-warning-toast',
            ),
            (
              show: () =>
                  ButlerlyToast.transientError(toastContext, 'Error message'),
              color: ButlerlySemanticColors.light.error,
              icon: Icons.error_outline_rounded,
              key: 'butlerly-error-toast',
            ),
          ];

      for (final value in cases) {
        value.show();
        await tester.pumpAndSettle();
        final snackbar = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(snackbar.backgroundColor, value.color);
        expect(snackbar.duration, ButlerlyToast.transientDuration);
        expect(find.byIcon(value.icon), findsOneWidget);
        expect(find.byKey(ValueKey(value.key)), findsOneWidget);
      }
    },
  );

  testWidgets('action remains usable and a newer result replaces a stale one', (
    tester,
  ) async {
    late BuildContext toastContext;
    var retryCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              toastContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    ButlerlyToast.warning(
      toastContext,
      'Evidence cleanup is pending',
      duration: const Duration(seconds: 4),
      actionLabel: 'Retry',
      onAction: () => retryCount++,
    );
    await tester.pumpAndSettle();
    final snackbar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackbar.duration, const Duration(seconds: 4));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(retryCount, 1);

    ButlerlyToast.info(toastContext, 'Older result');
    await tester.pumpAndSettle();
    ButlerlyToast.success(toastContext, 'Current result');
    await tester.pumpAndSettle();
    expect(find.text('Older result'), findsNothing);
    expect(find.text('Current result'), findsOneWidget);
  });

  testWidgets('localized multiline toast is readable at compact large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    late BuildContext toastContext;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              toastContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    const message =
        'No se pudo completar la operación. Tus datos existentes se conservaron.';
    ButlerlyToast.warning(toastContext, message);
    await tester.pumpAndSettle();

    expect(find.text(message), findsOneWidget);
    expect(find.bySemanticsLabel('Advertencia: $message'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact toast clears declared floating navigation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    late BuildContext toastContext;
    const navigationHeight = 76.0;
    const navigationKey = ValueKey('test-floating-navigation');
    await tester.pumpWidget(
      MaterialApp(
        home: ButlerlyToastViewport(
          bottomInset: navigationHeight,
          child: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                Builder(
                  builder: (context) {
                    toastContext = context;
                    return const SizedBox.shrink();
                  },
                ),
                const Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    key: navigationKey,
                    width: double.infinity,
                    height: navigationHeight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    ButlerlyToast.success(toastContext, 'Saved');
    await tester.pumpAndSettle();

    final snackbar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackbar.margin, const EdgeInsets.fromLTRB(15, 5, 15, 86));
    expect(
      tester
          .getRect(find.byKey(const ValueKey('butlerly-success-toast-content')))
          .bottom,
      lessThanOrEqualTo(tester.getRect(find.byKey(navigationKey)).top),
    );
  });

  testWidgets(
    'retained messenger target shows post-route feedback with current inset',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      late ScaffoldMessengerState messenger;
      late StateSetter setHostState;
      var showNavigation = true;
      var retryCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              final content = Scaffold(
                body: Builder(
                  builder: (context) {
                    messenger = ScaffoldMessenger.of(context);
                    return const SizedBox.shrink();
                  },
                ),
              );
              return showNavigation
                  ? ButlerlyToastViewport(bottomInset: 76, child: content)
                  : content;
            },
          ),
        ),
      );

      // The retained messenger's own context is not below its inherited
      // ScaffoldMessenger scope. This API must not resolve it again.
      ButlerlyToast.warningOn(
        messenger,
        'Cleanup pending',
        duration: const Duration(seconds: 4),
        actionLabel: 'Retry',
        onAction: () => retryCount++,
      );
      await tester.pumpAndSettle();

      final snackbar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackbar.margin, const EdgeInsets.fromLTRB(15, 5, 15, 86));
      expect(find.text('Cleanup pending'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(retryCount, 1);

      setHostState(() => showNavigation = false);
      await tester.pumpAndSettle();
      ButlerlyToast.successOn(messenger, 'Cleanup complete');
      await tester.pumpAndSettle();
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).margin, isNull);
      expect(find.text('Cleanup complete'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('error toast stays red until Close and Details never closes it', (
    tester,
  ) async {
    late BuildContext toastContext;
    var detailCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              toastContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    ButlerlyToast.error(
      toastContext,
      'Backup could not be verified',
      closeLabel: 'Close',
      detailsLabel: 'Details',
      onDetails: () => detailCount++,
    );
    await tester.pump();
    await tester.pumpAndSettle();
    final snackbar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackbar.backgroundColor, ButlerlySemanticColors.dark.error);
    expect(find.text('Backup could not be verified'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('butlerly-toast-details')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('butlerly-toast-close')), findsOneWidget);

    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Backup could not be verified'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('butlerly-toast-details')));
    await tester.pump();
    expect(detailCount, 1);
    expect(find.text('Backup could not be verified'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('butlerly-toast-close')));
    await tester.pumpAndSettle();
    expect(find.text('Backup could not be verified'), findsNothing);
  });

  testWidgets('persistent error actions wrap at compact large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    late BuildContext toastContext;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              toastContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    ButlerlyToast.error(
      toastContext,
      'The encrypted backup could not be verified. Your data was preserved.',
      closeLabel: 'Close',
      detailsLabel: 'View details',
      onDetails: () {},
    );
    await tester.pumpAndSettle();

    expect(find.text('View details'), findsOneWidget);
    expect(find.byKey(const ValueKey('butlerly-toast-close')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owned receipt toast cannot dismiss a newer screen toast', (
    tester,
  ) async {
    late BuildContext toastContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              toastContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final receiptError = ButlerlyToast.ownedError(
      toastContext,
      'Receipt attachment incomplete',
      closeLabel: 'Close',
      detailsLabel: 'Details',
      onDetails: () {},
    );
    await tester.pumpAndSettle();
    expect(find.text('Receipt attachment incomplete'), findsOneWidget);

    // Route disposal defers cleanup. Another route can publish a newer
    // notification before that callback runs; the old owner cannot clear it.
    receiptError.dismissAfterFrame();
    ButlerlyToast.success(toastContext, 'Newer transaction saved');
    await tester.pump();
    expect(find.text('Newer transaction saved'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Newer transaction saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owned error cleanup removes its own notification', (
    tester,
  ) async {
    late BuildContext toastContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              toastContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    final receiptError = ButlerlyToast.ownedError(
      toastContext,
      'Receipt needs recovery',
      closeLabel: 'Close',
      detailsLabel: 'Details',
      onDetails: () {},
    );
    await tester.pumpAndSettle();
    receiptError.dismissAfterFrame();
    await tester.pumpAndSettle();
    expect(find.text('Receipt needs recovery'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('error action labels and close icons contrast with white buttons '
      'in both app themes', (tester) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      late BuildContext toastContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                toastContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      ButlerlyToast.error(
        toastContext,
        'Backup merge failed',
        closeLabel: 'Close',
        detailsLabel: 'Details',
        onDetails: () {},
      );
      await tester.pump();
      await tester.pumpAndSettle();

      final details = tester.widget<TextButton>(
        find.byKey(const ValueKey('butlerly-toast-details')),
      );
      final close = tester.widget<IconButton>(
        find.byKey(const ValueKey('butlerly-toast-close')),
      );
      const white = Colors.white;
      const darkText = Color(0xFF202020);

      expect(details.style?.backgroundColor?.resolve({}), white);
      expect(details.style?.foregroundColor?.resolve({}), darkText);
      expect(close.style?.backgroundColor?.resolve({}), white);
      expect(close.style?.foregroundColor?.resolve({}), darkText);
      final closeIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('butlerly-toast-close')),
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      // The icon inherits the dark foreground from the IconButton style.
      expect(closeIcon.color, isNull);

      final lighter = white.computeLuminance() + 0.05;
      final darker = darkText.computeLuminance() + 0.05;
      expect(lighter / darker, greaterThanOrEqualTo(4.5));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('butlerly-toast-close')));
      await tester.pumpAndSettle();
    }
  });
}
