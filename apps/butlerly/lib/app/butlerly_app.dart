import 'package:butlerly/app/locale/locale_provider.dart';
import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/session/butlerly_app_lock_gate.dart';
import 'package:butlerly/app/session/butlerly_session_guard.dart';
import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/app/theme/theme_mode_provider.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/data/backup_publication_recovery_state.dart';
import 'package:butlerly/core/data/restore_recovery_state.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/evidence/evidence_deletion_recovery_state.dart';
import 'package:butlerly/design_system/components/butlerly_context_help.dart';
import 'package:butlerly/design_system/components/butlerly_responsive_body.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/features/foundation/presentation/evidence_deletion_recovery_required_page.dart';
import 'package:butlerly/features/foundation/presentation/first_use_preferences_page.dart';
import 'package:butlerly/features/foundation/presentation/portable_backup_recovery_required_page.dart';
import 'package:butlerly/features/foundation/presentation/restore_recovery_required_page.dart';
import 'package:butlerly/features/foundation/presentation/transactions_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ButlerlyApp extends ConsumerWidget {
  const ButlerlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final preference = ref.watch(userPreferenceProvider);
    final colorTheme = ButlerlyColorTheme.values.firstWhere(
      (value) => value.name == (preference.value?.colorTheme ?? 'butlerRed'),
      orElse: () => ButlerlyColorTheme.butlerRed,
    );
    final recoveryState = services.isRegistered<RestoreRecoveryState>()
        ? services<RestoreRecoveryState>()
        : null;
    final portableRecoveryState =
        services.isRegistered<BackupPublicationRecoveryState>()
        ? services<BackupPublicationRecoveryState>()
        : null;
    final evidenceDeletionRecoveryState =
        services.isRegistered<EvidenceDeletionRecoveryState>()
        ? services<EvidenceDeletionRecoveryState>()
        : null;

    final firstUse = preference.value?.firstUseCompleted == false;
    final appLock = services.isRegistered<AppLockSession>()
        ? services<AppLockSession>()
        : null;

    return MaterialApp.router(
      title: 'Butlerly',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightFor(colorTheme),
      darkTheme: appearance == ButlerlyAppearance.navy
          ? AppTheme.navyFor(colorTheme)
          : AppTheme.darkFor(colorTheme),
      themeMode: themeMode,
      locale: locale,
      routerConfig: appRouter,
      builder: (context, child) {
        if (services.isRegistered<MobileAppLock>()) {
          services<MobileAppLock>().unlockReason = AppLocalizations.of(
            context,
          ).text('appLockUnlock');
        }
        final workspace = ListenableBuilder(
          listenable: appRouter.routeInformationProvider,
          builder: (context, _) {
            // A cold launch and an inactivity reset must show the branded
            // launch surface before first-use or restore-recovery overlays.
            if (appRouter.routeInformationProvider.value.uri.path ==
                '/launch') {
              return child ?? const SizedBox.shrink();
            }

            Widget normalContent() {
              if (preference.isLoading) {
                return const Scaffold(
                  body: ButlerlyResponsiveBody(
                    contentKey: ValueKey('preference-loading-content'),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }
              if (firstUse) {
                // Keep first-use preferences and its profile-intro step under
                // a local Navigator. Contextual Help then opens a real route,
                // so system Back and desktop Escape can dismiss it safely.
                return const ButlerlyRouterlessRecoveryHost(
                  key: ValueKey('first-use-help-host'),
                  child: FirstUsePreferencesPage(),
                );
              }
              final handoffs = AppLockWorkspace.handoffsOf(
                context,
                listen: true,
              );
              final draft = handoffs?.transactionDraft;
              if (draft != null && services.isRegistered<FinanceServices>()) {
                return ButlerlyRouterlessRecoveryHost(
                  key: ValueKey(draft),
                  child: TransactionEditorPage(
                    finance: services<FinanceServices>(),
                    existing: draft.existing,
                    draft: draft.values,
                    interruptedSave: draft.save,
                    onComplete: (_) {
                      if (appRouter.state.uri.path == '/transactions/add') {
                        appRouter.go('/add');
                      }
                      handoffs!.setTransactionDraft(null);
                    },
                  ),
                );
              }
              return child ?? const SizedBox.shrink();
            }

            Widget contentWithPortableRecovery() {
              Widget contentWithEvidenceDeletionRecovery() {
                if (evidenceDeletionRecoveryState == null) {
                  return normalContent();
                }
                return ListenableBuilder(
                  listenable: evidenceDeletionRecoveryState,
                  builder: (context, _) =>
                      evidenceDeletionRecoveryState.isRecoveryRequired
                      ? ButlerlyRouterlessRecoveryHost(
                          key: const ValueKey(
                            'evidence-deletion-recovery-host',
                          ),
                          child: EvidenceDeletionRecoveryRequiredPage(
                            resetRecovery: () =>
                                services<WorkspaceDataService>().eraseAll(),
                          ),
                        )
                      : normalContent(),
                );
              }

              if (portableRecoveryState == null) {
                return contentWithEvidenceDeletionRecovery();
              }
              return ListenableBuilder(
                listenable: portableRecoveryState,
                builder: (context, _) {
                  if (portableRecoveryState.isRecoveryRequired) {
                    return const ButlerlyRouterlessRecoveryHost(
                      key: ValueKey('portable-backup-recovery-host'),
                      child: PortableBackupRecoveryRequiredPage(),
                    );
                  }
                  return contentWithEvidenceDeletionRecovery();
                },
              );
            }

            if (recoveryState == null) return contentWithPortableRecovery();
            return ListenableBuilder(
              listenable: recoveryState,
              builder: (context, _) => recoveryState.isRecoveryRequired
                  ? const ButlerlyRouterlessRecoveryHost(
                      key: ValueKey('restore-recovery-host'),
                      child: RestoreRecoveryRequiredPage(),
                    )
                  : contentWithPortableRecovery(),
            );
          },
        );
        if (appLock == null) {
          return ButlerlySessionGuard(router: appRouter, child: workspace);
        }
        return ButlerlyAppLockGate(
          autoUnlockOnColdLaunch: services.isRegistered<MobileAppLock>(),
          mobileLock: services.isRegistered<MobileAppLock>()
              ? services<MobileAppLock>()
              : null,
          key: ObjectKey(appLock),
          session: appLock,
          unenrolledChild: ButlerlySessionGuard(
            router: appRouter,
            child: workspace,
          ),
          child: workspace,
        );
      },
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
