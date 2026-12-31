import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/audio/butlerly_sound_feedback.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/components/butlerly_brand_icon.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/budgets/presentation/budgets_page.dart';
import 'package:butlerly/features/financial_profile/presentation/financial_profile_page.dart';
import 'package:butlerly/features/foundation/presentation/privacy_data_page.dart';
import 'package:butlerly/features/foundation/presentation/settings_page.dart';
import 'package:butlerly/features/help/presentation/help_faq_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget app({Locale locale = const Locale('en')}) => ProviderScope(
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const SettingsPage(),
    ),
  );

  for (final available in [true, false]) {
    testWidgets(
      'the opted-in App Lock setting is visible while off, available=$available',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const channel = MethodChannel('test/settings-acceptance-enrollment');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        var verified = false;
        var optIn = false;
        var enrollmentRequests = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'enableAcceptanceEnrollment':
              optIn = true;
              return null;
            case 'readPolicy':
              return verified ? 'enrolled-v2:5:1' : 'unenrolled';
            case 'enrollmentAvailability':
              expect(optIn, isTrue);
              return available ? 'available' : 'deviceCredential';
            case 'enroll':
              expect(optIn, isTrue);
              enrollmentRequests++;
              return verified = true;
            default:
              throw StateError('Unexpected method: ${call.method}');
          }
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        final lock = MobileAppLock(
          elapsedTime: () => Duration.zero,
          deviceTestEnrollment: true,
          channel: channel,
        );
        await lock.registerWith(services);
        lock.session.setVisibility(AppLockVisibility.active);
        addTearDown(() async {
          await services.unregister<MobileAppLock>();
          await services.unregister<AppLockSession>();
        });
        await tester.pumpWidget(app());
        await tester.pumpAndSettle();
        expect(find.text('Off'), findsOneWidget);
        final settings = find.text('App Lock');
        await tester.ensureVisible(settings);
        await tester.tap(settings);
        await tester.pumpAndSettle();
        expect(enrollmentRequests, 0);

        if (available) {
          await tester.tap(find.text('Enable App Lock'));
          await tester.pumpAndSettle();
          expect(enrollmentRequests, 1);
          expect(lock.session.status, AppLockStatus.locked);
          expect(lock.session.canShowWorkspace, isFalse);
        } else {
          expect(
            find.textContaining('Set a passcode, PIN or pattern'),
            findsOneWidget,
          );
          expect(find.text('Enable App Lock'), findsNothing);
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          expect(lock.session.status, AppLockStatus.unenrolled);
        }
      },
    );
  }

  testWidgets(
    'App Lock explains app-switcher privacy with background lock off',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = MethodChannel('test/settings-app-switcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => switch (call.method) {
          'readPolicy' => 'enrolled-v2:5:0',
          'authenticate' => true,
          _ => throw StateError('Unexpected method'),
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final lock = MobileAppLock(
        elapsedTime: () => Duration.zero,
        channel: channel,
      );
      await lock.session.initialize();
      lock.session.setVisibility(AppLockVisibility.active);
      await lock.session.unlock();
      services.registerSingleton<MobileAppLock>(lock);
      addTearDown(() async {
        await services.unregister<MobileAppLock>();
        lock.session.dispose();
      });
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      final settings = find.text('App Lock');
      await tester.ensureVisible(settings);
      await tester.tap(settings);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'App-switcher privacy stays on when background locking is off.',
        ),
        findsOneWidget,
      );
      final background = find.widgetWithText(
        SwitchListTile,
        'Lock when leaving Butlerly',
      );
      expect(tester.widget<SwitchListTile>(background).value, isFalse);
      lock.session.lock();
    },
  );

  testWidgets(
    'More Legal card shows approved logo and version on all layouts',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final size in [
        const Size(390, 844),
        const Size(900, 1100),
        const Size(1200, 900),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(app());
        await tester.pumpAndSettle();

        final versionTile = find.byType(ButlerlyBrandVersionTile);
        for (
          var attempt = 0;
          attempt < 12 && versionTile.evaluate().isEmpty;
          attempt++
        ) {
          final scrollable = find.byType(CustomScrollView);
          if (scrollable.evaluate().isEmpty) break;
          await tester.drag(scrollable.first, const Offset(0, -350));
          await tester.pump();
        }

        expect(versionTile, findsOneWidget, reason: 'viewport $size');
        expect(
          tester.widget<ButlerlyBrandVersionTile>(versionTile).centered,
          isTrue,
          reason: 'More uses the same centered brand style at $size',
        );
        final brandColumn = find.descendant(
          of: versionTile,
          matching: find.byType(Column),
        );
        expect(brandColumn, findsOneWidget);
        final brandPadding = find
            .ancestor(of: brandColumn, matching: find.byType(Padding))
            .first;
        expect(
          tester.widget<Padding>(brandPadding).padding,
          const EdgeInsets.symmetric(vertical: ButlerlySpacing.small),
        );
        expect(
          tester.widget<Column>(brandColumn).children.first,
          isA<Center>(),
        );
        expect(
          find.descendant(
            of: versionTile,
            matching: find.byType(ButlerlyBrandIcon),
          ),
          findsOneWidget,
        );
        expect(find.text('Legal & licenses'), findsWidgets);
        expect(find.text('Optional features'), findsNothing);
        expect(find.text('Operation features'), findsNothing);
        expect(find.text('Allow external AI'), findsNothing);
        expect(find.text('External AI consent'), findsNothing);
        expect(find.text('Assistant'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets('More hides optional features and duplicate destinations', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Transactions'), findsNothing);
    expect(find.text('Add transaction'), findsNothing);
    expect(find.text('Import & export'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Legal & licenses'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Optional features'), findsNothing);
    expect(find.text('Allow external AI'), findsNothing);
    expect(find.text('Assistant'), findsNothing);
  });

  testWidgets('More display-name label uses regular font weight', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    final label = tester.widget<Text>(find.text('Display name').first);
    expect(label.style?.fontWeight, FontWeight.w400);
  });

  testWidgets(
    'More keeps a single Privacy & data destination alongside Budget Settings',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Budget Settings'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Budget Settings'), findsOneWidget);
      expect(find.text('Backup & Restore'), findsNothing);
      expect(find.text('Manage privacy & data'), findsOneWidget);
    },
  );

  testWidgets('settings destinations navigate to their pages', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appRouter.go('/settings');
    addTearDown(() => appRouter.go('/'));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: appRouter,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Budget Settings'));
    await tester.tap(
      find.ancestor(
        of: find.text('Budget Settings'),
        matching: find.byType(InkWell),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BudgetsPage), findsOneWidget);
    expect(find.byKey(const ValueKey('budgets-back')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('budgets-back')));
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/settings');

    appRouter.go('/settings');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Manage privacy & data'));
    await tester.tap(
      find.ancestor(
        of: find.text('Manage privacy & data'),
        matching: find.byType(InkWell),
      ),
    );
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/privacy-data');
    expect(find.byType(PrivacyDataPage), findsOneWidget);
    expect(
      tester.widget<PrivacyDataPage>(find.byType(PrivacyDataPage)).section,
      PrivacyDataSection.manage,
    );
    expect(
      find.byKey(const ValueKey('mobile-privacy-restore-merge')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('desktop-privacy-backup')), findsNothing);

    appRouter.go('/settings');
    await tester.pumpAndSettle();
    appRouter.go('/financial-profile');
    await tester.pumpAndSettle();
    expect(
      appRouter.routeInformationProvider.value.uri.path,
      '/financial-profile',
    );
    expect(find.byType(FinancialProfilePage), findsOneWidget);

    appRouter.go('/settings');
    await tester.pumpAndSettle();
    final helpLabel = find.text('Help & FAQ');
    await tester.ensureVisible(helpLabel);
    await tester.pumpAndSettle();
    // Tap the visible label. The wider InkWell center may be below the
    // viewport after a bottom-of-page ensureVisible scroll.
    await tester.tap(helpLabel);
    // The app shell and router can schedule an additional frame after
    // navigation. Do not wait for the Help loading spinner to settle.
    for (var attempt = 0; attempt < 10; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(HelpFaqPage).evaluate().isNotEmpty) break;
    }
    expect(appRouter.routeInformationProvider.value.uri.path, '/help');
    expect(find.byType(HelpFaqPage), findsOneWidget);
    expect(find.text('Help & FAQ'), findsWidgets);
  });

  testWidgets('compact More routes Privacy & data to the shared page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appRouter.go('/settings');
    addTearDown(() => appRouter.go('/'));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: appRouter,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 10; attempt++) {
      if (find.text('Manage privacy & data').evaluate().isNotEmpty) break;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pump();
    }
    expect(find.text('Backup & Restore'), findsNothing);
    final privacyRow = find.ancestor(
      of: find.text('Manage privacy & data'),
      matching: find.byType(InkWell),
    );
    await Scrollable.ensureVisible(
      tester.element(privacyRow.first),
      alignment: 0.3,
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();
    await tester.tap(privacyRow.first);
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/privacy-data');
    expect(find.byType(PrivacyDataPage), findsOneWidget);
    expect(
      tester.widget<PrivacyDataPage>(find.byType(PrivacyDataPage)).section,
      PrivacyDataSection.manage,
    );
    expect(
      find.byKey(const ValueKey('mobile-privacy-restore-merge')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('desktop-privacy-backup')), findsNothing);
  });

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets('privacy shortcuts isolate their actions and return at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      appRouter.go('/settings');
      addTearDown(() => appRouter.go('/'));
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: appRouter,
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final desktop = size.width >= ButlerlySize.wideBreakpoint;
      final prefix = desktop ? 'desktop' : 'mobile';
      final merge = find.byKey(ValueKey('$prefix-privacy-restore-merge'));
      final replace = find.byKey(ValueKey('$prefix-privacy-restore-replace'));
      final export = find.byKey(ValueKey('$prefix-privacy-export'));
      final backup = find.text('Back up now');
      final erase = find.text('Erase all local data');

      Future<void> openShortcut(String label, String section) async {
        final target = find.text(label);
        for (var attempt = 0; attempt < 12; attempt++) {
          if (target.evaluate().isNotEmpty) break;
          await tester.drag(
            find.byType(CustomScrollView).first,
            const Offset(0, -250),
          );
          await tester.pumpAndSettle();
        }
        expect(target, findsOneWidget);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        final uri = appRouter.routeInformationProvider.value.uri;
        expect(uri.path, '/privacy-data');
        expect(uri.queryParameters['section'], section);
      }

      Future<void> returnToSettings() async {
        final back = find.byIcon(Icons.arrow_back_rounded);
        expect(back, findsOneWidget);
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(appRouter.routeInformationProvider.value.uri.path, '/settings');
        expect(find.byType(SettingsPage), findsOneWidget);
      }

      Future<void> expectManageActions() async {
        // A compact ListView may build the reset tile only after scrolling.
        if (erase.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            erase,
            200,
            scrollable: find
                .descendant(
                  of: find.byType(PrivacyDataPage),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
        }
        expect(erase, findsOneWidget);
        expect(export, findsOneWidget);
      }

      await openShortcut('Backup & Recovery', 'backup');
      expect(
        tester.widget<PrivacyDataPage>(find.byType(PrivacyDataPage)).section,
        PrivacyDataSection.backup,
      );
      expect(backup, findsOneWidget);
      expect(merge, findsOneWidget);
      expect(replace, findsOneWidget);
      expect(export, findsNothing);
      expect(erase, findsNothing);
      await returnToSettings();

      await openShortcut('Manage privacy & data', 'manage');
      expect(
        tester.widget<PrivacyDataPage>(find.byType(PrivacyDataPage)).section,
        PrivacyDataSection.manage,
      );
      expect(backup, findsNothing);
      expect(merge, findsNothing);
      expect(replace, findsNothing);
      await expectManageActions();
      await returnToSettings();

      appRouter.go('/privacy-data');
      await tester.pumpAndSettle();
      expect(
        tester.widget<PrivacyDataPage>(find.byType(PrivacyDataPage)).section,
        PrivacyDataSection.all,
      );
      expect(backup, findsOneWidget);
      expect(merge, findsOneWidget);
      expect(replace, findsOneWidget);
      await expectManageActions();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('compact secondary settings destinations have back affordance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appRouter.go('/settings');
    addTearDown(() => appRouter.go('/'));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: appRouter,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/settings');
    expect(find.byType(SettingsPage), findsOneWidget);
    for (var attempt = 0; attempt < 10; attempt++) {
      if (find.text('Budget Settings').evaluate().isNotEmpty) break;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pump();
    }
    expect(find.text('Budget Settings'), findsOneWidget);
    // A built sliver child can still be below the visible viewport. Ensure
    // the target is actually hittable before testing its navigation.
    await tester.ensureVisible(find.text('Budget Settings'));
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .ancestor(
            of: find.text('Budget Settings'),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(BudgetsPage), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/settings');
  });

  testWidgets('financial settings entries use localized labels', (
    tester,
  ) async {
    await tester.pumpWidget(app(locale: const Locale('zh')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('预算设置'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('财务设置'), findsOneWidget);
    expect(find.text('预算设置'), findsOneWidget);
    expect(find.text('财务档案'), findsOneWidget);
    expect(find.text('管理隐私和数据'), findsOneWidget);
    expect(find.text('备份与恢复'), findsOneWidget);
  });

  testWidgets('display-name sheet saves and can reopen without crashing', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Display name').first);
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('settings-display-name-input'));
    expect(input, findsOneWidget);
    await tester.enterText(input, 'Mia');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Mia'), findsOneWidget);

    await tester.tap(find.text('Display name').first);
    await tester.pumpAndSettle();
    final reopened = tester.widget<TextFormField>(input);
    expect(reopened.initialValue, 'Mia');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('More uses Cupertino symbols for native iOS settings controls', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.byIcon(CupertinoIcons.paintbrush), findsOneWidget);
    expect(find.byIcon(Icons.palette_outlined), findsNothing);
    // Time zone now navigates to the compact/common-zone sheet and optional
    // full search, while the other four settings retain dropdown indicators.
    expect(find.byIcon(CupertinoIcons.chevron_down), findsNWidgets(4));
    final timeZoneRow = find.ancestor(
      of: find.text('Time zone'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(
        of: timeZoneRow,
        matching: find.byIcon(CupertinoIcons.chevron_right),
      ),
      findsOneWidget,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('More sound preview plays only on an enabled transition', (
    tester,
  ) async {
    final playedAssets = <String>[];
    ButlerlySoundFeedback.playbackForTesting = (assetPath) async {
      playedAssets.add(assetPath);
    };
    addTearDown(() => ButlerlySoundFeedback.playbackForTesting = null);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    final setting = find.byKey(
      const ValueKey('transaction-save-sound-setting'),
    );
    var tile = tester.widget<SwitchListTile>(setting);
    expect(tile.value, isTrue);
    tile.onChanged!(false);
    // A second tap before the first write completes must be ignored.
    // Reordered writes must never result in a stale enable chime.
    tile.onChanged!(true);
    await tester.pumpAndSettle();
    expect(playedAssets, isEmpty);

    tile = tester.widget<SwitchListTile>(setting);
    expect(tile.value, isFalse);
    tile.onChanged!(true);
    await tester.pumpAndSettle();
    expect(playedAssets, <String>[ButlerlySoundFeedback.createdSoundAssetPath]);
    expect(tester.widget<SwitchListTile>(setting).value, isTrue);
  });

  testWidgets('desktop More stacks the requested independent columns', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('desktop-more-protection')),
      findsOneWidget,
    );
    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('Privacy & data'), findsOneWidget);
    expect(find.text('Budget Settings'), findsOneWidget);
    expect(find.text('Backup & Restore'), findsNothing);
    expect(find.text('Manage privacy & data'), findsOneWidget);
    for (final label in const ['Budget Settings', 'Manage privacy & data']) {
      final row = find.ancestor(
        of: find.text(label),
        matching: find.byType(InkWell),
      );
      expect(tester.getSize(row).height, ButlerlySize.minimumTarget);
    }
    expect(find.text('Operation features'), findsNothing);
    expect(find.text('About Butlerly'), findsOneWidget);
    expect(find.text('Display name'), findsOneWidget);
    expect(find.text('Base currency'), findsOneWidget);
    expect(find.text('External AI consent'), findsNothing);
    expect(find.bySemanticsLabel('Budget Settings'), findsOneWidget);
    expect(find.bySemanticsLabel('Manage privacy & data'), findsOneWidget);

    final valueColumns = find.byKey(
      const ValueKey('desktop-more-value-column'),
    );
    expect(valueColumns, findsNWidgets(8));
    final firstRight = tester.getRect(valueColumns.at(0)).right;
    for (var index = 0; index < 8; index++) {
      expect(tester.getSize(valueColumns.at(index)).width, 140);
      final valueText = tester.widget<Text>(
        find.descendant(
          of: valueColumns.at(index),
          matching: find.byType(Text),
        ),
      );
      expect(valueText.textAlign, TextAlign.end);
      expect(
        tester.getRect(valueColumns.at(index)).right,
        closeTo(firstRight, 0.1),
      );
    }

    final preferences = tester.getRect(find.text('Preferences'));
    final privacy = tester.getRect(find.text('Privacy & data'));
    final about = tester.getRect(find.text('About Butlerly'));
    final financial = tester.getRect(find.text('Financial settings'));
    expect(preferences.left, closeTo(privacy.left, 1));
    expect(privacy.top, greaterThan(preferences.top));
    expect(about.left, greaterThan(preferences.left));
    expect(financial.left, closeTo(about.left, 1));
    expect(financial.top, greaterThan(about.top));
    final columns = find.ancestor(
      of: find.text('Preferences'),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Row &&
            widget.children.length == 3 &&
            widget.children.first is Expanded &&
            widget.children.last is Expanded &&
            widget.children[1] is SizedBox,
      ),
    );
    expect(columns, findsOneWidget);
    final gap = tester.widget<Row>(columns).children[1] as SizedBox;
    expect(gap.width, ButlerlySpacing.cardGap);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop More shows the dark protection banner palette', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData.dark(),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final banner = tester.widget<Container>(
      find.byKey(const ValueKey('desktop-more-protection')),
    );
    expect(
      (banner.decoration! as BoxDecoration).color,
      const Color(0xFF1E342B),
    );
    expect(tester.takeException(), isNull);
  });
}
