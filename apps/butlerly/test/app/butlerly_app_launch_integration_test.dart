import 'package:butlerly/app/butlerly_app.dart';
import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/features/foundation/presentation/first_use_preferences_page.dart';
import 'package:butlerly/features/foundation/presentation/restore_recovery_required_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => appRouter.go('/launch'));
  tearDown(() => appRouter.go('/'));

  testWidgets('the first Home offer can be declined without prompting again', (
    tester,
  ) async {
    const channel = MethodChannel('test/app_lock_offer');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var offered = false;
    var enrollmentCalls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'readPolicy':
          return offered ? 'disabled-v2' : 'unenrolled';
        case 'enrollmentAvailability':
          return 'available';
        case 'claimEnrollmentOffer':
          if (offered) return false;
          return offered = true;
        case 'enroll':
          enrollmentCalls++;
          return false;
      }
      throw StateError('Unexpected method');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final lock = MobileAppLock(
      elapsedTime: () => Duration.zero,
      deviceTestEnrollment: true,
      channel: channel,
    );
    await lock.session.initialize();
    services.registerSingleton<MobileAppLock>(lock);
    addTearDown(() async {
      await services.unregister<MobileAppLock>();
      lock.session.dispose();
    });
    const shell = MaterialApp(
      localizationsDelegates: [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: AdaptiveShell(
        location: '/',
        child: Scaffold(body: Text('Home')),
      ),
    );

    await tester.pumpWidget(shell);
    await tester.pumpAndSettle();
    expect(find.text('Enable App Lock'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(enrollmentCalls, 0);
    expect(lock.session.status, AppLockStatus.unenrolled);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(shell);
    await tester.pumpAndSettle();
    expect(find.text('Enable App Lock'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('enrolled app root withholds deep links until unlocked', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final session = AppLockSession(
      readPolicy: () async => const AppLockPolicy(),
      authenticate: () =>
          AppLockChallenge(result: Future.value(true), cancel: () async {}),
      elapsedTime: () => Duration.zero,
    );
    services.registerSingleton<AppLockSession>(
      session,
      dispose: (value) => value.dispose(),
    );
    addTearDown(() => services.unregister<AppLockSession>());

    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();
    final launchScreen = find.byKey(const ValueKey('butlerly-launch-screen'));
    expect(launchScreen, findsNothing);
    expect(find.byType(Navigator), findsNothing);

    appRouter.go('/privacy-data?section=backup');
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/privacy-data');
    expect(find.byType(Navigator, skipOffstage: false), findsNothing);
    expect(find.text('Unlock Butlerly'), findsOneWidget);
    appRouter.go('/launch');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Unlock Butlerly'));
    await tester.pump();
    expect(launchScreen, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'production app keeps the branded cold-launch surface before Home',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
      await tester.pump();

      expect(appRouter.routeInformationProvider.value.uri.path, '/launch');
      expect(
        find.byKey(const ValueKey('butlerly-launch-screen')),
        findsOneWidget,
      );
      expect(find.byType(FirstUsePreferencesPage), findsNothing);
      expect(find.byType(RestoreRecoveryRequiredPage), findsNothing);

      await tester.pump(const Duration(seconds: 4, milliseconds: 999));
      expect(appRouter.routeInformationProvider.value.uri.path, '/launch');
      expect(
        find.byKey(const ValueKey('butlerly-launch-screen')),
        findsOneWidget,
      );
      expect(find.byType(FirstUsePreferencesPage), findsNothing);
      expect(find.byType(RestoreRecoveryRequiredPage), findsNothing);

      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();

      expect(appRouter.routeInformationProvider.value.uri.path, '/');
      expect(
        find.byKey(const ValueKey('butlerly-launch-screen')),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
