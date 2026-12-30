import 'package:butlerly/app/shell/shared/bottom_navigation_primary_shell.dart';
import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final reducedMotion in [false, true]) {
    testWidgets('toast respects reduced motion: $reducedMotion', (
      tester,
    ) async {
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reducedMotion);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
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
      expect(MediaQuery.disableAnimationsOf(toastContext), reducedMotion);
      ButlerlyToast.success(toastContext, 'Saved locally');
      await tester.pump();

      final snackbar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackbar.animation!.value, reducedMotion ? 1.0 : 0.0);
      expect(snackbar.duration, ButlerlyToast.transientDuration);
      await tester.pumpAndSettle();
      expect(find.text('Saved locally'), findsOneWidget);

      await tester.pump(ButlerlyToast.transientDuration);
      await tester.pumpAndSettle();
      expect(find.text('Saved locally'), findsNothing);
    });
  }

  testWidgets('Close follows Reduce Motion changes in the same session', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    void setReducedMotion(bool enabled) {
      dispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
        disableAnimations: enabled,
      );
    }

    late BuildContext toastContext;
    setReducedMotion(false);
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

    void showError() => ButlerlyToast.error(
      toastContext,
      'Backup failed',
      closeLabel: 'Close',
      detailsLabel: 'Details',
      onDetails: () {},
    );
    final snackBar = find.byType(SnackBar);
    final close = find.byKey(const ValueKey('butlerly-toast-close'));
    double animationValue() =>
        tester.widget<SnackBar>(snackBar).animation!.value;

    showError();
    await tester.pump();
    expect(animationValue(), 0);
    await tester.pumpAndSettle();

    setReducedMotion(true);
    await tester.pump();
    expect(MediaQuery.disableAnimationsOf(toastContext), isTrue);
    expect(snackBar, findsOneWidget);
    await tester.tap(close);
    await tester.pump();
    expect(snackBar, findsNothing);

    showError();
    await tester.pump();
    expect(animationValue(), 1);
    await tester.tap(close);
    await tester.pump();
    expect(snackBar, findsNothing);

    setReducedMotion(false);
    await tester.pump();
    showError();
    await tester.pump();
    expect(animationValue(), 0);
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pump();
    expect(snackBar, findsOneWidget);
    await tester.pumpAndSettle();
    expect(snackBar, findsNothing);
  });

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
    expect(snackbar.margin, const EdgeInsets.fromLTRB(16, 4, 16, 88));
    expect(
      tester
          .getRect(find.byKey(const ValueKey('butlerly-success-toast-content')))
          .bottom,
      lessThanOrEqualTo(tester.getRect(find.byKey(navigationKey)).top),
    );
  });

  testWidgets('wide toast stays centered in the active content area', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    late BuildContext toastContext;
    late StateSetter setHostState;
    var railWidth = 188.0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return ButlerlyToastViewport(
              bottomInset: 0,
              leftInset: railWidth,
              maxWidth: 520,
              child: Scaffold(
                body: Builder(
                  builder: (context) {
                    toastContext = context;
                    return const SizedBox.shrink();
                  },
                ),
              ),
            );
          },
        ),
      ),
    );

    ButlerlyToast.success(toastContext, 'Saved');
    await tester.pumpAndSettle();

    SnackBar snackBar() => tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar().margin, const EdgeInsets.fromLTRB(554, 4, 366, 12));

    setHostState(() => railWidth = 72);
    await tester.pumpAndSettle();
    expect(snackBar().margin, const EdgeInsets.fromLTRB(496, 4, 424, 12));

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    expect(snackBar().margin, const EdgeInsets.fromLTRB(376, 4, 304, 12));
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(390, 800), const Size(834, 900)]) {
    testWidgets(
      '${size.width.toInt()}px production primary shell clears navigation',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        late BuildContext toastContext;
        const navigationKey = ValueKey('production-test-navigation');
        await tester.pumpWidget(
          MaterialApp(
            home: BottomNavigationPrimaryShell(
              body: Builder(
                builder: (context) {
                  toastContext = context;
                  return const SizedBox.shrink();
                },
              ),
              destinations: const {
                0: NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  label: 'Home',
                ),
                1: NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  label: 'Transactions',
                ),
                2: NavigationDestination(
                  icon: Icon(Icons.add_rounded),
                  label: 'Add',
                ),
                3: NavigationDestination(
                  icon: Icon(Icons.build_outlined),
                  label: 'Tools',
                ),
                4: NavigationDestination(
                  icon: Icon(Icons.more_horiz_rounded),
                  label: 'More',
                ),
              },
              visualBranchIndexes: const [0, 1, 2, 3, 4],
              currentIndex: 0,
              onSelected: (_) {},
              bodySurfaceKey: const ValueKey('production-test-body'),
              navigationKey: navigationKey,
            ),
          ),
        );

        ButlerlyToast.success(toastContext, 'Saved in primary shell');
        await tester.pumpAndSettle();

        final snackbar = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(snackbar.margin, isNotNull);
        expect(
          tester
              .getRect(
                find.byKey(const ValueKey('butlerly-success-toast-content')),
              )
              .bottom,
          lessThanOrEqualTo(tester.getRect(find.byKey(navigationKey)).top),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'actual route transitions reflow surviving feedback with active geometry',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final navigatorKey = GlobalKey<NavigatorState>();
      late ScaffoldMessengerState messenger;
      late StateSetter setHostState;
      late BuildContext secondaryContext;
      var navigationInset = 76.0;
      var retryCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return ButlerlyToastViewport(
                bottomInset: navigationInset,
                child: Scaffold(
                  body: Builder(
                    builder: (context) {
                      messenger = ScaffoldMessenger.of(context);
                      return const SizedBox.shrink();
                    },
                  ),
                ),
              );
            },
          ),
        ),
      );

      ButlerlyToast.warningOn(
        messenger,
        'Cleanup pending',
        duration: const Duration(seconds: 30),
        actionLabel: 'Retry',
        onAction: () => retryCount++,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).margin,
        const EdgeInsets.fromLTRB(16, 4, 16, 88),
      );
      expect(find.text('Cleanup pending'), findsOneWidget);

      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) {
            secondaryContext = context;
            return const Scaffold(body: Text('Secondary route'));
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Secondary route'), findsOneWidget);
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).margin, isNull);

      ButlerlyToast.info(secondaryContext, 'Secondary information');
      await tester.pumpAndSettle();
      expect(find.text('Secondary information'), findsOneWidget);
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).margin, isNull);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('Secondary route'), findsNothing);
      expect(find.text('Secondary information'), findsOneWidget);
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).margin,
        const EdgeInsets.fromLTRB(16, 4, 16, 88),
      );

      setHostState(() => navigationInset = 92);
      await tester.pumpAndSettle();
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).margin,
        const EdgeInsets.fromLTRB(16, 4, 16, 104),
      );

      ButlerlyToast.warningOn(
        messenger,
        'Cleanup still pending',
        actionLabel: 'Retry',
        onAction: () => retryCount++,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(retryCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('persistent actionable error has priority over all transients', (
    tester,
  ) async {
    late BuildContext toastContext;
    var detailCount = 0;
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

    ButlerlyToast.error(
      toastContext,
      'Recovery details remain available',
      closeLabel: 'Close',
      detailsLabel: 'Details',
      onDetails: () => detailCount++,
    );
    await tester.pumpAndSettle();

    ButlerlyToast.success(toastContext, 'Unrelated success');
    ButlerlyToast.info(toastContext, 'Unrelated information');
    ButlerlyToast.warning(toastContext, 'Unrelated warning');
    ButlerlyToast.transientError(toastContext, 'Unrelated transient error');
    await tester.pumpAndSettle();

    expect(find.text('Recovery details remain available'), findsOneWidget);
    expect(find.textContaining('Unrelated'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('butlerly-toast-details')));
    await tester.pump();
    expect(detailCount, 1);
    expect(find.text('Recovery details remain available'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('butlerly-toast-close')));
    await tester.pumpAndSettle();
    ButlerlyToast.success(toastContext, 'Success after resolution');
    await tester.pumpAndSettle();
    expect(find.text('Success after resolution'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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

  testWidgets('owned transient cleanup cannot dismiss a newer screen toast', (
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

    final routeWarning = ButlerlyToast.ownedTransient(
      toastContext,
      'Receipt attachment incomplete',
      status: ButlerlyToastStatus.warning,
    );
    await tester.pumpAndSettle();
    expect(find.text('Receipt attachment incomplete'), findsOneWidget);

    // Route disposal defers cleanup. Another route can publish a newer
    // notification before that callback runs; the old owner cannot clear it.
    routeWarning.dismissAfterFrame();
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
