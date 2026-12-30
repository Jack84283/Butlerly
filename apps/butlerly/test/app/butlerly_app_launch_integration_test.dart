import 'package:butlerly/app/butlerly_app.dart';
import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/features/foundation/presentation/first_use_preferences_page.dart';
import 'package:butlerly/features/foundation/presentation/restore_recovery_required_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => appRouter.go('/launch'));
  tearDown(() => appRouter.go('/'));

  testWidgets('enrolled app root withholds router pages until unlocked', (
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
