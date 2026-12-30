import 'dart:async';
import 'dart:io';

import 'package:butlerly/app/butlerly_app.dart';
import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/app/session/butlerly_session_guard.dart';
import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/core/config/app_configuration.dart';
import 'package:butlerly/core/data/local_backup_manager.dart';
import 'package:butlerly/core/data/local_data_gateway.dart';
import 'package:butlerly/core/data/local_data_manager.dart';
import 'package:butlerly/core/data/raw_restore_service.dart';
import 'package:butlerly/core/data/restore_recovery_state.dart';
import 'package:butlerly/core/database/local_database.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/evidence/evidence_deletion_recovery_state.dart';
import 'package:butlerly/core/evidence/local_evidence_store.dart';
import 'package:butlerly/core/logging/app_logger.dart';
import 'package:butlerly/design_system/components/butlerly_responsive_body.dart';
import 'package:butlerly/features/foundation/presentation/butlerly_launch_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/app_localizations_backup.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

@visibleForTesting
final class ButlerlyStorageUnavailableException implements Exception {
  const ButlerlyStorageUnavailableException([this.cause]);

  final Object? cause;
}

@visibleForTesting
final class RawRestoreStartupRecoveryRequiredException implements Exception {
  const RawRestoreStartupRecoveryRequiredException();
}

@visibleForTesting
final class ButlerlyStartupFailure implements Exception {
  const ButlerlyStartupFailure({
    required this.code,
    required this.phase,
    required this.cause,
  });

  final String code;
  final String phase;
  final Object cause;

  @override
  String toString() => 'ButlerlyStartupFailure($code, $phase)';
}

@visibleForTesting
ButlerlyStartupFailure classifyStartupFailure(String phase, Object error) {
  if (error is ButlerlyStartupFailure) return error;

  if (error is RawRestoreStartupRecoveryRequiredException) {
    return ButlerlyStartupFailure(
      code: 'RECOVERY-RAW',
      phase: phase,
      cause: error,
    );
  }

  if (error is ButlerlyStorageUnavailableException) {
    return ButlerlyStartupFailure(
      code: 'DB-UNAVAILABLE',
      phase: phase,
      cause: error,
    );
  }

  if (phase == 'database initialization') {
    if (error is RepositoryException) {
      final code = switch (error.code) {
        RepositoryFailureCode.unavailable => 'DB-UNAVAILABLE',
        RepositoryFailureCode.busy => 'DB-BUSY',
        RepositoryFailureCode.permission => 'DB-PERMISSION',
        RepositoryFailureCode.storageFull => 'DB-STORAGE-FULL',
        RepositoryFailureCode.constraint => 'DB-CONSTRAINT',
        RepositoryFailureCode.notFound => 'DB-NOT-FOUND',
        RepositoryFailureCode.migration => 'DB-MIGRATION',
        RepositoryFailureCode.integrity => 'DB-INTEGRITY',
        RepositoryFailureCode.unknown => 'DB-UNKNOWN',
      };
      return ButlerlyStartupFailure(code: code, phase: phase, cause: error);
    }
    return ButlerlyStartupFailure(code: 'DB-ERROR', phase: phase, cause: error);
  }

  final code = switch (phase) {
    'locale initialization' => 'INIT-LOCALE',
    'dependency configuration' => 'INIT-DI',
    'restore recovery initialization' => 'RECOVERY-STATE',
    'interrupted restore recovery' => 'RECOVERY-RESTORE',
    'merchant review reconciliation' => 'MERCHANT-REVIEW-RECONCILIATION',
    'private artifact cleanup' => 'MAINTENANCE-CLEANUP',
    'analysis rule installation' => 'ANALYSIS-RULES',
    _ => 'STARTUP-UNKNOWN',
  };
  return ButlerlyStartupFailure(code: code, phase: phase, cause: error);
}

@visibleForTesting
String startupDiagnosticCode(Object error) {
  if (error is ButlerlyStartupFailure) return error.code;
  if (error is ButlerlyStorageUnavailableException) return 'DB-UNAVAILABLE';
  if (error is RepositoryException) {
    return switch (error.code) {
      RepositoryFailureCode.unavailable => 'DB-UNAVAILABLE',
      RepositoryFailureCode.busy => 'DB-BUSY',
      RepositoryFailureCode.permission => 'DB-PERMISSION',
      RepositoryFailureCode.storageFull => 'DB-STORAGE-FULL',
      RepositoryFailureCode.constraint => 'DB-CONSTRAINT',
      RepositoryFailureCode.notFound => 'DB-NOT-FOUND',
      RepositoryFailureCode.migration => 'DB-MIGRATION',
      RepositoryFailureCode.integrity => 'DB-INTEGRITY',
      RepositoryFailureCode.unknown => 'DB-UNKNOWN',
    };
  }
  return 'STARTUP-UNKNOWN';
}

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  final logger = AppLogger();
  logger.initialize();
  installErrorHandlers(logger);

  runApp(
    ProviderScope(
      child: ButlerlyStartupGate(
        logger: logger,
        initialize: () => initializeButlerly(logger),
      ),
    ),
  );
}

@visibleForTesting
class ButlerlyStartupGate extends StatefulWidget {
  const ButlerlyStartupGate({
    required this.logger,
    required this.initialize,
    this.minimumLaunchDuration = ButlerlySessionConfig.launchDuration,
    this.launchElapsedNow,
    this.readyBuilder,
    this.onReady,
    super.key,
  });

  final AppLogger logger;
  final Future<void> Function() initialize;
  final Duration minimumLaunchDuration;
  final ButlerlyElapsedNow? launchElapsedNow;
  final WidgetBuilder? readyBuilder;
  final VoidCallback? onReady;

  @override
  State<ButlerlyStartupGate> createState() => _ButlerlyStartupGateState();
}

class _ButlerlyStartupGateState extends State<ButlerlyStartupGate>
    with WidgetsBindingObserver {
  Object? _failure;
  bool _ready = false;
  int _attempt = 0;

  Timer? _launchTimer;
  Stopwatch? _ownedLaunchClock;
  late ButlerlyElapsedNow _launchElapsedNow;
  Completer<void>? _launchCompleter;
  Duration _launchRemaining = Duration.zero;
  Duration? _launchStartedAt;
  late bool _foreground;

  @override
  void initState() {
    super.initState();
    _installLaunchClock(widget.launchElapsedNow);
    WidgetsBinding.instance.addObserver(this);
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _foreground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _beginAttempt();
  }

  void _installLaunchClock(ButlerlyElapsedNow? injected) {
    _ownedLaunchClock?.stop();
    _ownedLaunchClock = null;
    if (injected != null) {
      _launchElapsedNow = injected;
      return;
    }
    final stopwatch = Stopwatch()..start();
    _ownedLaunchClock = stopwatch;
    _launchElapsedNow = () => stopwatch.elapsed;
  }

  void _beginAttempt() {
    final attempt = ++_attempt;
    final launchWindow = _beginLaunchWindow();
    unawaited(_runAttempt(attempt, launchWindow));
  }

  Future<void> _runAttempt(int attempt, Future<void> launchWindow) async {
    try {
      await Future<void>.sync(widget.initialize);
      await launchWindow;
      if (!mounted || attempt != _attempt) return;
      (widget.onReady ?? _completeColdLaunch)();
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _failure = null;
        _ready = true;
      });
    } catch (error, stackTrace) {
      _cancelLaunchWindow(complete: true);
      widget.logger.severe(
        'Butlerly startup initialization failed',
        error,
        stackTrace,
      );
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _failure = error;
        _ready = false;
      });
    }
  }

  Future<void> _beginLaunchWindow() {
    _cancelLaunchWindow(complete: true);
    final completer = Completer<void>();
    _launchCompleter = completer;
    _launchRemaining = widget.minimumLaunchDuration;
    _launchStartedAt = null;
    if (_launchRemaining <= Duration.zero) {
      completer.complete();
    } else if (_foreground) {
      _startLaunchCountdown();
    }
    return completer.future;
  }

  void _startLaunchCountdown() {
    final completer = _launchCompleter;
    if (!_foreground ||
        completer == null ||
        completer.isCompleted ||
        _launchRemaining <= Duration.zero) {
      return;
    }
    _launchTimer?.cancel();
    _launchStartedAt = _launchElapsedNow();
    _launchTimer = Timer(_launchRemaining, _completeLaunchWindow);
  }

  void _pauseLaunchCountdown() {
    _launchTimer?.cancel();
    _launchTimer = null;
    final startedAt = _launchStartedAt;
    _launchStartedAt = null;
    if (startedAt == null) return;
    final rawElapsed = _launchElapsedNow() - startedAt;
    final elapsed = rawElapsed.isNegative ? Duration.zero : rawElapsed;
    if (elapsed <= Duration.zero) return;
    _launchRemaining = elapsed >= _launchRemaining
        ? Duration.zero
        : _launchRemaining - elapsed;
  }

  void _completeLaunchWindow() {
    _launchTimer?.cancel();
    _launchTimer = null;
    _launchStartedAt = null;
    _launchRemaining = Duration.zero;
    final completer = _launchCompleter;
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  void _cancelLaunchWindow({required bool complete}) {
    _launchTimer?.cancel();
    _launchTimer = null;
    _launchStartedAt = null;
    final completer = _launchCompleter;
    if (complete && completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _launchCompleter = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_foreground) return;
        _foreground = true;
        if (_launchRemaining <= Duration.zero) {
          _completeLaunchWindow();
        } else {
          _startLaunchCountdown();
        }
        return;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        if (!_foreground) return;
        _foreground = false;
        _pauseLaunchCountdown();
        return;
    }
  }

  void _completeColdLaunch() {
    if (appRouter.routeInformationProvider.value.uri.path == '/launch') {
      appRouter.go('/');
    }
  }

  void _retry() {
    setState(() {
      _failure = null;
      _ready = false;
    });
    _beginAttempt();
  }

  @override
  void dispose() {
    _attempt += 1;
    _cancelLaunchWindow(complete: true);
    _ownedLaunchClock?.stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      return widget.readyBuilder?.call(context) ?? const ButlerlyApp();
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: _failure == null
          ? const ButlerlyLaunchSurface(
              screenKey: ValueKey('butlerly-startup-screen'),
              footer: SizedBox(
                key: ValueKey('butlerly-startup-progress'),
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              ),
            )
          : _StartupFailureBody(error: _failure!, onRetry: _retry),
    );
  }
}

class _StartupFailureBody extends StatelessWidget {
  const _StartupFailureBody({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final diagnosticCode = startupDiagnosticCode(error);
    final storageUnavailable = diagnosticCode == 'DB-UNAVAILABLE';
    final rawRecoveryRequired = diagnosticCode == 'RECOVERY-RAW';
    return Scaffold(
      key: const ValueKey('butlerly-startup-screen'),
      body: SafeArea(
        child: ButlerlyResponsiveBody(
          contentKey: const ValueKey('butlerly-startup-failure-content'),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 48),
                    const SizedBox(height: 20),
                    Text(
                      rawRecoveryRequired
                          ? context.l10n.backupText('recoveryRequiredTitle')
                          : context.l10n.text(
                              storageUnavailable
                                  ? 'localStorageUnavailable'
                                  : 'pageUnavailable',
                            ),
                      key: const ValueKey('butlerly-startup-error'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      rawRecoveryRequired
                          ? context.l10n.backupText('rawStartupRecoveryBody')
                          : context.l10n.text('dataPreserved'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Diagnostic: $diagnosticCode',
                      key: const ValueKey('butlerly-startup-diagnostic'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      key: const ValueKey('butlerly-startup-retry'),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(context.l10n.text('tryAgain')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A failed raw restore must never allow a partially activated SQLite file to
/// be opened by normal startup. Keep the journal and previous files on disk,
/// and show a dedicated recovery-only startup screen instead.
@visibleForTesting
Future<bool> recoverRawJournalBeforeDatabaseOpen({
  required File liveDatabase,
  required Directory evidenceDirectory,
}) async {
  final journal = File(
    path.join(liveDatabase.parent.path, '.raw-restore-journal.json'),
  );
  final journalPresent = await journal.exists();
  try {
    await RawRestoreService.recoverInterruptedReplace(
      liveDatabase: liveDatabase,
      evidenceDirectory: evidenceDirectory,
    );
  } catch (error, stack) {
    if (journalPresent) {
      Error.throwWithStackTrace(
        const RawRestoreStartupRecoveryRequiredException(),
        stack,
      );
    }
    rethrow;
  }
  return journalPresent && !await journal.exists();
}

@visibleForTesting
Future<void> initializeButlerly(AppLogger logger) async {
  // Only previous-process temporary shares are candidates for this launch's
  // maintenance; any share started after this point must be preserved.
  final launchEpochMicros = DateTime.now().microsecondsSinceEpoch;
  LocalDatabase? database;
  LocalBackupManager? startupBackupManager;
  var portablePublicationRecovered = false;
  var phase = 'locale initialization';

  try {
    logger.info('Startup: initializing locale data');
    await Future.wait([
      initializeDateFormatting('en'),
      initializeDateFormatting('es'),
      initializeDateFormatting('zh'),
    ]);

    phase = 'database initialization';
    logger.info('Startup: opening local database');
    // Roll back an interrupted physical Replace before opening SQLite.
    // Web builds do not have an application support directory on disk.
    var rawJournalRecovered = false;
    if (!kIsWeb) {
      final support = await getApplicationSupportDirectory();
      rawJournalRecovered = await recoverRawJournalBeforeDatabaseOpen(
        liveDatabase: File(path.join(support.path, 'butlerly.db')),
        evidenceDirectory: Directory(path.join(support.path, 'evidence')),
      );
    }
    database = LocalDatabase(logger: logger);
    await initializeLocalDatabaseForStartup(database, logger);
    logger.info('Startup: local database ready');

    phase = 'dependency configuration';
    configureDependencies(
      configuration: const AppConfiguration(),
      database: database,
      logger: logger,
    );
    logger.info('Startup: dependencies configured');

    phase = 'restore recovery initialization';
    final recoveryState = services.isRegistered<RestoreRecoveryState>()
        ? services<RestoreRecoveryState>()
        : null;
    await recoveryState?.initialize();
    // A previous runtime restore may have persisted the recovery-only gate
    // while the raw journal still existed. If startup successfully rolled
    // that journal back to the original files, release only that exact gate.
    if (rawJournalRecovered &&
        recoveryState?.incident?.reason == 'raw-restore-rollback-incomplete') {
      await recoveryState!.clear();
    }
    logger.info('Startup: restore recovery checked');

    if (database.status == DatabaseStatus.ready &&
        services.isRegistered<LocalDataManager>()) {
      phase = 'interrupted restore recovery';
      try {
        await recoverInterruptedLocalRestore(
          database,
          services<LocalDataManager>(),
          recoveryState: recoveryState,
        );
      } catch (error, stack) {
        if (!(recoveryState?.isRecoveryRequired ?? false)) rethrow;
        logger.severe(
          'Restore recovery persistence failed after the recovery gate closed',
          error,
          stack,
        );
      }

      final backupManager = services.isRegistered<LocalBackupManager>()
          ? services<LocalBackupManager>()
          : null;
      startupBackupManager = backupManager;
      phase = 'interrupted portable backup recovery';
      if (backupManager != null) {
        try {
          await backupManager.recoverInterruptedPortableBackupPublications();
          portablePublicationRecovered = true;
          logger.info('Startup: portable backup recovery checked');
        } catch (error, stackTrace) {
          logger.severe(
            'Portable backup recovery requires user action; recovery artifacts '
            'were retained',
            error,
            stackTrace,
          );
        }
      }
    }

    if (services.isRegistered<FinanceServices>() &&
        !(recoveryState?.isRecoveryRequired ?? false)) {
      phase = 'evidence deletion recovery';
      final evidenceStore = services.isRegistered<LocalEvidenceStore>()
          ? services<LocalEvidenceStore>()
          : null;
      if (evidenceStore != null) {
        var recoveryFailure = false;
        var pendingStatements = 0;
        var pendingReceipts = 0;
        var repaired = 0;
        try {
          await evidenceStore.recoverStagedEvidenceDeletions();
          services<EvidenceDeletionRecoveryState>().clear();
        } catch (error, stackTrace) {
          recoveryFailure = true;
          services<EvidenceDeletionRecoveryState>().markRequired(error);
          logger.severe(
            'Staged evidence deletion recovery failed; retaining artifacts',
            error,
            stackTrace,
          );
        }
        try {
          pendingStatements = await evidenceStore
              .recoverPendingStatementCaptures();
        } catch (error, stackTrace) {
          recoveryFailure = true;
          logger.severe(
            'Pending statement recovery failed; retaining artifacts',
            error,
            stackTrace,
          );
        }
        try {
          pendingReceipts = await evidenceStore.recoverPendingReceiptCaptures();
        } catch (error, stackTrace) {
          recoveryFailure = true;
          logger.severe(
            'Pending receipt recovery failed; retaining artifacts',
            error,
            stackTrace,
          );
        }
        try {
          await evidenceStore.recoverUnclaimedPendingCaptures();
        } catch (error, stackTrace) {
          recoveryFailure = true;
          logger.severe(
            'Unclaimed pending capture cleanup failed; retaining artifacts',
            error,
            stackTrace,
          );
        }
        if (!recoveryFailure) {
          try {
            repaired = await evidenceStore.recoverUnreferencedEvidence();
          } catch (error, stackTrace) {
            recoveryFailure = true;
            logger.severe(
              'Unreferenced evidence recovery failed; retaining artifacts',
              error,
              stackTrace,
            );
          }
        } else {
          logger.warning(
            'Startup: skipping unreferenced evidence cleanup until all '
            'recovery journals are healthy',
          );
        }
        logger.info(
          'Startup: evidence recovery checked '
          '($pendingStatements statements, $pendingReceipts receipts, '
          '$repaired evidence repaired, failure=$recoveryFailure)',
        );
      }

      phase = 'merchant review reconciliation';
      final merchantReviewSynchronization = await services<FinanceServices>()
          .synchronizeMerchantReviewIssues();
      if (merchantReviewSynchronization case ApplicationFailure<int>(
        :final failure,
      )) {
        logger.warning(
          'Merchant review reconciliation failed; continuing with retry on '
          'next startup: ${failure.operation}',
        );
      } else {
        logger.info(
          'Startup: merchant review reconciliation complete '
          '(${(merchantReviewSynchronization as ApplicationSuccess<int>).value} '
          'updated)',
        );
      }

      phase = 'analysis rule installation';
      logger.info('Startup: installing bundled analysis rules');
      try {
        final ensure = services<FinanceServices>().ensureAnalysisRules;
        if (ensure != null) await ensure();
        logger.info('Startup: bundled analysis rules ready');
      } catch (error, stackTrace) {
        logger.severe(
          'Bundled analysis rule installation failed; continuing',
          error,
          stackTrace,
        );
      }
    }

    await MobileAppLock.forCurrentPlatform()?.registerWith(services);
    logger.info('Startup: application ready');
    // Recovery gates run before the app opens. Orphan cleanup is maintenance:
    // defer potentially expensive integrity checks until the workspace is
    // usable, and serialize it with normal evidence/backup mutations.
    final maintenance = startupBackupManager;
    if (maintenance != null && !(recoveryState?.isRecoveryRequired ?? false)) {
      unawaited(
        Future<void>.delayed(Duration.zero, () async {
          try {
            await maintenance.cleanupOrphanedPrivateArtifacts();
            logger.info('Startup: private artifact cleanup complete');
          } catch (error, stackTrace) {
            logger.severe(
              'Startup maintenance cleanup failed; continuing',
              error,
              stackTrace,
            );
          }
          if (portablePublicationRecovered &&
              !maintenance.publicationRecoveryState.isRecoveryRequired) {
            try {
              await LocalWorkspaceDataGateway.cleanupAbandonedTemporaryShareBackups(
                olderThanMicros: launchEpochMicros,
              );
              logger.info('Startup: temporary sharing cleanup complete');
            } catch (error, stackTrace) {
              logger.severe(
                'Temporary backup sharing cleanup failed; continuing',
                error,
                stackTrace,
              );
            }
          }
        }),
      );
    }
  } catch (error, stackTrace) {
    final failure = classifyStartupFailure(phase, error);
    logger.severe(
      'Startup failed during $phase [${failure.code}]',
      error,
      stackTrace,
    );

    try {
      await services.reset(dispose: false);
    } catch (_) {}
    try {
      await database?.close();
    } catch (_) {}

    Error.throwWithStackTrace(failure, stackTrace);
  }
}

@visibleForTesting
Future<void> initializeLocalDatabaseForStartup(
  LocalDatabase database,
  AppLogger logger,
) async {
  try {
    await database.initialize();
    if (database.status != DatabaseStatus.ready) {
      throw const ButlerlyStorageUnavailableException();
    }
  } on RepositoryException catch (error, stackTrace) {
    switch (error.code) {
      case RepositoryFailureCode.unavailable:
      case RepositoryFailureCode.busy:
      case RepositoryFailureCode.permission:
      case RepositoryFailureCode.storageFull:
        database.status = DatabaseStatus.unavailable;
        logger.severe(
          'Local storage is unavailable during startup',
          error,
          stackTrace,
        );
        throw ButlerlyStorageUnavailableException(error);
      case RepositoryFailureCode.constraint:
      case RepositoryFailureCode.notFound:
      case RepositoryFailureCode.migration:
      case RepositoryFailureCode.integrity:
      case RepositoryFailureCode.unknown:
        rethrow;
    }
  }
}

@visibleForTesting
void installErrorHandlers(AppLogger logger) {
  FlutterError.onError = (details) {
    logger.severe(
      'Uncaught Flutter framework error',
      details.exception,
      details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    logger.severe('Uncaught platform error', error, stack);
    return true;
  };
}
