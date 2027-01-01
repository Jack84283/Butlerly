import 'dart:async';
import 'dart:io';

import 'package:butlerly/app/session/butlerly_app_lock_gate.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/foundation/presentation/privacy_data_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart'
    show RepositoryException, RepositoryFailureCode;
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as path;
import 'package:share_plus/share_plus.dart' as share_plus;
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart'
    as share_platform;

void main() {
  setUpAll(() async {
    await Future.wait([
      initializeDateFormatting('en'),
      initializeDateFormatting('es'),
      initializeDateFormatting('zh'),
    ]);
  });

  Widget app({
    share_plus.SharePlus? shareClient,
    Locale locale = const Locale('en'),
    TargetPlatform? platform,
    AppLockSession? session,
  }) => ProviderScope(
    child: MaterialApp(
      theme: platform == null ? null : ThemeData(platform: platform),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: PrivacyDataPage(shareClient: shareClient),
      builder: session == null
          ? null
          : (context, child) => ButlerlyAppLockGate(
              session: session,
              unenrolledChild: child!,
              child: child,
            ),
    ),
  );

  testWidgets('missing attachments remain visible in a localized warning', (
    tester,
  ) async {
    await tester.pumpWidget(app(locale: const Locale('zh')));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));
    final dialog = showBackupMissingEvidenceDialog(
      context,
      missingAttachmentCount: 2,
    );
    await tester.pumpAndSettle();
    expect(find.text('备份缺少部分附件'), findsOneWidget);
    expect(find.textContaining('2 个'), findsOneWidget);
    expect(find.textContaining('无法找回'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    await dialog;
  });

  test('Backup messages distinguish phase, cause, and recovery risk', () {
    expect(
      classifyBackupFailure(const BackupPasswordTooShortException()),
      BackupFailureKind.passwordPolicy,
    );
    expect(
      classifyBackupFailure(
        const BackupCreationException(
          stage: BackupCreationStage.snapshot,
          cause: RepositoryException(
            RepositoryFailureCode.busy,
            'snapshot database',
          ),
        ),
      ),
      BackupFailureKind.databaseBusy,
    );
    expect(
      classifyBackupFailure(
        const BackupCreationException(
          stage: BackupCreationStage.packaging,
          cause: FormatException('Evidence filenames are not portable.'),
        ),
      ),
      BackupFailureKind.evidence,
    );
    expect(
      classifyBackupFailure(
        BackupCreationException(
          stage: BackupCreationStage.packaging,
          cause: StateError('Attachment changed during packaging.'),
        ),
      ),
      BackupFailureKind.evidenceChanged,
    );
    expect(
      classifyBackupFailure(
        const BackupCreationException(
          stage: BackupCreationStage.verification,
          cause: FormatException('Encrypted backup verification failed.'),
        ),
      ),
      BackupFailureKind.verification,
    );
    expect(
      classifyBackupFailure(
        const BackupCreationException(
          stage: BackupCreationStage.publication,
          cause: FileSystemException(
            'Cannot write file',
            '/private/secret/path',
            OSError('No space left on device', 28),
          ),
        ),
      ),
      BackupFailureKind.storageFull,
    );
    expect(
      classifyBackupFailure(
        const BackupCreationException(
          stage: BackupCreationStage.publication,
          cause: FileSystemException('Permission denied', '/secret/file'),
        ),
      ),
      BackupFailureKind.fileAccess,
    );
    expect(
      classifyBackupFailure(
        BackupCreationException(
          stage: BackupCreationStage.publication,
          cause: StateError('Rollback was interrupted.'),
          recoveryRequired: true,
        ),
      ),
      BackupFailureKind.publicationRecovery,
    );
    expect(
      classifyBackupFailure(
        BackupCreationException(
          stage: BackupCreationStage.sharing,
          cause: StateError('Share operation did not complete.'),
        ),
      ),
      BackupFailureKind.shareFailure,
    );
  });

  testWidgets('backup failure dialog explains stage and next step', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));
    final dialog = showBackupCreationFailureDialog(
      context,
      error: const BackupCreationException(
        stage: BackupCreationStage.verification,
        cause: FormatException('Encrypted backup verification failed.'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to create backup'), findsOneWidget);
    expect(find.text('Step that failed'), findsOneWidget);
    expect(find.text('Verify encrypted archive'), findsOneWidget);
    expect(find.text('Reason'), findsOneWidget);
    expect(find.text('What to do next'), findsOneWidget);
    expect(find.textContaining('post-creation integrity'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets('backup rollback warning does not leak private paths', (
    tester,
  ) async {
    await tester.pumpWidget(app(locale: const Locale('zh')));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));
    final dialog = showBackupCreationFailureDialog(
      context,
      error: const BackupCreationException(
        stage: BackupCreationStage.publication,
        cause: FileSystemException('Write failure', '/private/secret/path'),
        recoveryRequired: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('无法创建备份'), findsOneWidget);
    expect(find.textContaining('恢复副本'), findsOneWidget);
    expect(find.textContaining('/private/secret/path'), findsNothing);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    await dialog;
  });

  test('Restore failures identify known categories without exposing paths', () {
    expect(
      classifyRestoreFailure(const BackupPasswordOrIntegrityException()),
      RestoreFailureKind.authentication,
    );
    expect(
      classifyRestoreFailure(const BackupPasswordRequiredException()),
      RestoreFailureKind.missingPassword,
    );
    expect(
      classifyRestoreFailure(
        const FormatException('Unsupported Butlerly backup format.'),
      ),
      RestoreFailureKind.unsupportedFormat,
    );
    expect(
      classifyRestoreFailure(
        const FormatException('Backup SQLite snapshot is damaged.'),
      ),
      RestoreFailureKind.damaged,
    );
    expect(
      classifyRestoreFailure(const UnsupportedBackupSchemaException()),
      RestoreFailureKind.unsupportedSchema,
    );
    expect(
      classifyRestoreFailure(
        const FormatException('Incompatible columns for table transactions.'),
      ),
      RestoreFailureKind.mergeConflict,
    );
    expect(
      classifyRestoreFailure(
        const FileSystemException(
          'Restore staging failed',
          '/private/storage/path',
          OSError('No space left on device', 28),
        ),
      ),
      RestoreFailureKind.storage,
    );
    expect(
      classifyRestoreFailure(StateError('Restore recovery required')),
      RestoreFailureKind.recovery,
    );
    expect(
      classifyRestoreFailure(
        StateError('SQLite still has active readers; restore deferred.'),
      ),
      RestoreFailureKind.databaseBusy,
    );
    expect(
      classifyRestoreFailure(
        const RepositoryException(
          RepositoryFailureCode.migration,
          'upgrade staging schema',
        ),
      ),
      RestoreFailureKind.migration,
    );
    expect(
      classifyRestoreFailure(
        const RepositoryException(
          RepositoryFailureCode.integrity,
          'validate SQLite',
        ),
      ),
      RestoreFailureKind.damaged,
    );
    expect(
      classifyRestoreFailure(StateError('Other unclassified error')),
      RestoreFailureKind.unknown,
    );
  });

  testWidgets('authentication error explains password or encrypted damage', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));
    final dialog = showBackupRestoreFailureDialog(
      context,
      error: const BackupPasswordOrIntegrityException(),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to restore backup'), findsOneWidget);
    expect(find.text('Reason'), findsOneWidget);
    expect(find.text('What to do next'), findsOneWidget);
    expect(find.textContaining('cannot tell which occurred'), findsOneWidget);
    expect(
      find.textContaining('Check the exact backup password'),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets('corrupt archive errors have localized recovery guidance', (
    tester,
  ) async {
    await tester.pumpWidget(app(locale: const Locale('zh')));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));
    final dialog = showBackupRestoreFailureDialog(
      context,
      error: const FormatException('Backup manifest checksum mismatch.'),
    );
    await tester.pumpAndSettle();
    expect(find.text('无法恢复备份'), findsOneWidget);
    expect(find.text('失败原因'), findsOneWidget);
    expect(find.textContaining('完整性'), findsOneWidget);
    expect(find.textContaining('保留失败文件'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets(
    'Privacy and data uses Cupertino symbols for native iOS actions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app(platform: TargetPlatform.iOS));
      await tester.pumpAndSettle();

      expect(find.byIcon(CupertinoIcons.archivebox), findsOneWidget);
      expect(find.text('Back up now'), findsOneWidget);
      expect(find.textContaining('Last backup: not tracked'), findsOneWidget);
      // The additional Merge action may push later actions below the fold.
      // Scroll until each action is built instead of assuming all are visible.
      await tester.scrollUntilVisible(
        find.byIcon(CupertinoIcons.arrow_counterclockwise),
        180,
      );
      expect(
        find.byIcon(CupertinoIcons.arrow_counterclockwise),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byIcon(CupertinoIcons.arrow_down_doc),
        180,
      );
      expect(find.byIcon(CupertinoIcons.arrow_down_doc), findsOneWidget);
      await tester.scrollUntilVisible(find.byIcon(CupertinoIcons.trash), 180);
      expect(find.byIcon(CupertinoIcons.trash), findsOneWidget);
      expect(find.byIcon(Icons.backup_outlined), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets('wide Privacy & Data arranges its actions in waterfall columns', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    for (final key in const [
      'desktop-privacy-local-banner',
      'desktop-privacy-backup',
      'desktop-privacy-export',
      'desktop-privacy-management',
      'desktop-privacy-danger',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    expect(
      find.byKey(const ValueKey('desktop-privacy-restore-merge')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('desktop-privacy-restore-replace')),
      findsOneWidget,
    );
    expect(find.text('Merge backup'), findsOneWidget);
    expect(find.text('Replace from backup'), findsOneWidget);
    expect(find.text('Backup & Recovery'), findsOneWidget);
    expect(find.text('Back up now'), findsOneWidget);
    expect(find.textContaining('Last backup: not tracked'), findsOneWidget);
    expect(find.text('Data Export'), findsOneWidget);
    expect(find.text('Data Management'), findsOneWidget);
    expect(find.text('Danger Zone'), findsOneWidget);

    expect(
      find.byKey(const ValueKey('desktop-privacy-waterfall')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('desktop-privacy-left-column')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('desktop-privacy-right-column')),
      findsOneWidget,
    );
    final backup = tester.getRect(
      find.byKey(const ValueKey('desktop-privacy-backup')),
    );
    final export = tester.getRect(
      find.byKey(const ValueKey('desktop-privacy-export')),
    );
    final management = tester.getRect(
      find.byKey(const ValueKey('desktop-privacy-management')),
    );
    final danger = tester.getRect(
      find.byKey(const ValueKey('desktop-privacy-danger')),
    );
    expect(backup.left, lessThan(export.left));
    expect(backup.top, closeTo(export.top, 1));
    expect(management.left, closeTo(backup.left, 1));
    expect(danger.left, closeTo(export.left, 1));
    expect(management.width, closeTo(backup.width, 1));
    expect(danger.width, closeTo(export.width, 1));
    // Each lower card follows the previous card in its own column.
    // It must not wait for the taller card in the other column.
    expect(management.top - backup.bottom, closeTo(ButlerlySpacing.cardGap, 1));
    expect(danger.top - export.bottom, closeTo(ButlerlySpacing.cardGap, 1));
    expect(export.left - backup.right, closeTo(ButlerlySpacing.cardGap, 1));
    expect(danger.top, lessThan(backup.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact Privacy & Data preserves its original action list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('desktop-privacy-local-banner')),
      findsNothing,
    );
    expect(find.text('Local data controls'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mobile-privacy-restore-merge')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('mobile-privacy-restore-replace')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'wide export action shows the unencrypted non-importable warning',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      final warning = find.byKey(const ValueKey('privacy-export-warning'));
      expect(warning, findsOneWidget);
      expect(
        find.descendant(
          of: warning,
          matching: find.textContaining(
            'without encryption or password protection',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: warning,
          matching: find.textContaining(
            'cannot be imported back into Butlerly',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: warning,
          matching: find.textContaining('delete the exported files'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('compact export warning in ${locale.languageCode}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(app(locale: locale));
      await tester.pumpAndSettle();

      final warning = find.byKey(const ValueKey('privacy-export-warning'));
      await tester.scrollUntilVisible(warning, 150);
      expect(warning, findsOneWidget);
      final copy = AppLocalizations(locale).text('exportWarningBody');
      expect(copy, isNot('exportWarningBody'));
      expect(
        find.descendant(of: warning, matching: find.text(copy)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: warning,
          matching: find.byIcon(Icons.warning_amber_rounded),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'restore picker continues after unlock with a fresh password prompt',
    (tester) async {
      final picker = _RestorePicker();
      final originalPicker = FileSelectorPlatform.instance;
      FileSelectorPlatform.instance = picker;
      addTearDown(() => FileSelectorPlatform.instance = originalPicker);
      final root = Directory.systemTemp.createTempSync(
        'butlerly-lock-restore-',
      );
      addTearDown(() async {
        await services.reset();
        root.deleteSync(recursive: true);
      });
      final gateway = _ShareGateway(root);
      services.registerSingleton(
        WorkspaceDataService(gateway, refreshSystemData: () async {}),
      );
      final session = AppLockSession(
        readPolicy: () async => const AppLockPolicy(),
        authenticate: () =>
            AppLockChallenge(result: Future.value(true), cancel: () async {}),
        elapsedTime: () => Duration.zero,
      );
      addTearDown(session.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(app(session: session));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unlock Butlerly'));
      await tester.pumpAndSettle();

      final merge = find.text('Merge backup');
      await tester.ensureVisible(merge);
      await tester.tap(merge);
      await tester.pump();
      expect(picker.opens, 1);
      session.lock();
      await tester.pump();
      picker.result.complete(XFile('/selected.butlerly'));
      await tester.pumpAndSettle();
      expect(gateway.inspectedSelection, isNull);
      await tester.tap(find.text('Unlock Butlerly'));
      await tester.pumpAndSettle();
      expect(gateway.inspectedSelection, '/selected.butlerly');
      expect(picker.opens, 1);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        isEmpty,
      );

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets('a locked workspace drops a pending native backup share', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('butlerly-lock-share-');
    addTearDown(() async {
      await services.reset();
      root.deleteSync(recursive: true);
      debugDefaultTargetPlatformOverride = null;
    });
    final release = Completer<void>();
    final gateway = _ShareGateway(root, waitForCreation: release.future);
    final platform = _SharePlatform();
    services.registerSingleton(
      WorkspaceDataService(gateway, refreshSystemData: () async {}),
    );
    final session = AppLockSession(
      readPolicy: () async => const AppLockPolicy(),
      authenticate: () =>
          AppLockChallenge(result: Future.value(true), cancel: () async {}),
      elapsedTime: () => Duration.zero,
    );
    addTearDown(session.dispose);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      app(shareClient: share_plus.SharePlus.custom(platform), session: session),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlock Butlerly'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back up now'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'correct horse battery staple');
    await tester.enterText(fields.at(1), 'correct horse battery staple');
    await tester.tap(find.text('Create encrypted backup'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(gateway.creationStarted, isTrue);
    session.lock();
    await tester.pump();
    await tester.tap(find.text('Unlock Butlerly'));
    await tester.pump();
    release.complete();
    await tester.pumpAndSettle();
    expect(platform.params, isNull);
    expect(gateway.discardedPath, isNotNull);
    expect(File(gateway.discardedPath!).existsSync(), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('mobile backup shares and then removes its temporary file', (
    tester,
  ) async {
    final root = Directory(
      path.join(
        Directory.systemTemp.path,
        'butlerly-share-test-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    root.createSync(recursive: true);
    addTearDown(() async {
      await services.reset();
      if (root.existsSync()) root.deleteSync(recursive: true);
      debugDefaultTargetPlatformOverride = null;
    });
    final gateway = _ShareGateway(root);
    final platform = _SharePlatform();
    services.registerSingleton<WorkspaceDataService>(
      WorkspaceDataService(gateway, refreshSystemData: () async {}),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    await tester.pumpWidget(
      app(shareClient: share_plus.SharePlus.custom(platform)),
    );
    await tester.pump();
    await tester.tap(find.text('Back up now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), 'correct horse battery staple');
    await tester.enterText(fields.at(1), 'correct horse battery staple');
    await tester.tap(find.text('Create encrypted backup'));
    // Do not use pumpAndSettle: the backup progress animation can remain
    // active while the asynchronous share operation completes. Advance
    // enough frames for the sheet exit and delayed controller disposal.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(platform.params, isNotNull);
    expect(platform.sawFileDuringShare, isTrue);
    // File deletion may complete on the real I/O event loop even when the
    // widget test's fake clock has already advanced through sheet animations.
    await tester.runAsync(() async {
      for (
        var attempt = 0;
        attempt < 50 && gateway.discardedPath == null;
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    debugDefaultTargetPlatformOverride = null;
    expect(gateway.discardedPath, isNotNull);
    expect(File(gateway.discardedPath!).existsSync(), isFalse);
  });

  testWidgets('newer database prompts iPhone App Store update steps', (
    tester,
  ) async {
    await tester.pumpWidget(app(platform: TargetPlatform.iOS));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));

    final dialog = showBackupRequiresAppUpdateDialog(
      context,
      backupVersion: 20,
      supportedVersion: 19,
    );
    await tester.pumpAndSettle();
    expect(find.text('Update Butlerly before restoring'), findsOneWidget);
    expect(find.textContaining('schema 20'), findsOneWidget);
    expect(find.textContaining('supports schema 19'), findsOneWidget);
    expect(find.textContaining('App Store'), findsOneWidget);
    expect(
      find.textContaining('Nothing on this device was changed'),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets('newer database prompts Android Google Play update steps', (
    tester,
  ) async {
    await tester.pumpWidget(app(platform: TargetPlatform.android));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));
    final dialog = showBackupRequiresAppUpdateDialog(
      context,
      backupVersion: 21,
      supportedVersion: 19,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Google Play'), findsOneWidget);
    expect(find.textContaining('schema 21'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets('newer schema update guidance is translated to Chinese', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(locale: const Locale('zh', 'CN'), platform: TargetPlatform.iOS),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));
    final dialog = showBackupRequiresAppUpdateDialog(
      context,
      backupVersion: 20,
      supportedVersion: 19,
    );
    await tester.pumpAndSettle();
    expect(find.text('请先更新 “账房先生” 再恢复备份'), findsOneWidget);
    expect(find.textContaining('App Store'), findsOneWidget);
    expect(find.textContaining('版本 20'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets(
    'Replace describes full data loss and requires explicit consent',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(PrivacyDataPage));
      final confirmation = showBackupRestoreConfirmation(
        context,
        inspection: BackupInspection(
          createdAtUtc: DateTime.utc(2026, 10, 31),
          recordCount: 42,
          evidenceCount: 6,
          changes: const BackupChangeSummary(
            transactionsAdded: 0,
            transactionsChanged: 0,
            masterDataChanged: 0,
            deletedEntities: 0,
          ),
        ),
        mode: LocalRestoreMode.replace,
      );
      await tester.pumpAndSettle();

      expect(find.text('Replace all Butlerly data?'), findsOneWidget);
      expect(
        find.textContaining('ENTIRE local Butlerly database'),
        findsOneWidget,
      );
      expect(find.textContaining('Master data:'), findsOneWidget);
      expect(find.textContaining('Transactions,'), findsOneWidget);
      expect(find.textContaining('Analysis rules,'), findsOneWidget);
      expect(
        find.textContaining('in-app preferences/settings'),
        findsOneWidget,
      );
      expect(find.textContaining('Local attachments,'), findsOneWidget);
      expect(find.textContaining('cannot be undone'), findsOneWidget);
      expect(find.textContaining('42 records'), findsOneWidget);

      final button = find.descendant(
        of: find.byKey(const ValueKey('restore-replace-confirm')),
        matching: find.byType(FilledButton),
      );
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      final acknowledgement = find.byKey(
        const ValueKey('restore-replace-acknowledgement'),
      );
      await tester.ensureVisible(acknowledgement);
      await tester.tap(acknowledgement);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);

      await tester.tap(find.byKey(const ValueKey('restore-replace-confirm')));
      await tester.pumpAndSettle();
      expect(await confirmation, isTrue);

      // Every new Replace confirmation must require acknowledgement again.
      final second = showBackupRestoreConfirmation(
        context,
        inspection: BackupInspection(
          createdAtUtc: DateTime.utc(2026, 10, 31),
          recordCount: 42,
          evidenceCount: 6,
          changes: const BackupChangeSummary(
            transactionsAdded: 0,
            transactionsChanged: 0,
            masterDataChanged: 0,
            deletedEntities: 0,
          ),
        ),
        mode: LocalRestoreMode.replace,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await second, isFalse);
    },
  );

  testWidgets('Merge confirmation never shows destructive Replace consent', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PrivacyDataPage));
    final confirmation = showBackupRestoreConfirmation(
      context,
      inspection: BackupInspection(
        createdAtUtc: DateTime.utc(2026, 10, 31),
        recordCount: 2,
        evidenceCount: 1,
        missingEvidenceCount: 2,
        changes: const BackupChangeSummary(
          transactionsAdded: 0,
          transactionsChanged: 0,
          masterDataChanged: 0,
          deletedEntities: 0,
        ),
      ),
      mode: LocalRestoreMode.merge,
    );
    await tester.pumpAndSettle();

    expect(find.text('Merge Butlerly backup?'), findsOneWidget);
    expect(
      find.textContaining('2 referenced original attachments'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('restore-replace-acknowledgement')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('restore-replace-confirm')), findsNothing);
    await tester.tap(find.text('Merge'));
    await tester.pumpAndSettle();
    expect(await confirmation, isTrue);
  });

  testWidgets('restore preview formats its creation date for each locale', (
    tester,
  ) async {
    final date = DateTime(2026, 10, 31, 13, 45);
    for (final locale in const [
      Locale('en'),
      Locale('es'),
      Locale('zh', 'CN'),
    ]) {
      await tester.pumpWidget(app(locale: locale));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(PrivacyDataPage));
      final formatted = formatBackupInspectionDate(context, date);

      expect(formatted, contains('2026'));
      expect(formatted, isNot(contains('T13:45:00')));
    }
  });
}

final class _SharePlatform extends share_platform.SharePlatform {
  share_plus.ShareParams? params;
  bool sawFileDuringShare = false;

  @override
  Future<share_plus.ShareResult> share(share_plus.ShareParams value) async {
    params = value;
    final file = value.files!.single;
    sawFileDuringShare = File(file.path).existsSync();
    return const share_plus.ShareResult(
      'shared',
      share_plus.ShareResultStatus.success,
    );
  }
}

final class _RestorePicker extends FileSelectorPlatform {
  final result = Completer<XFile?>();
  var opens = 0;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) {
    opens++;
    return result.future;
  }
}

final class _ShareGateway implements LocalDataGateway {
  _ShareGateway(this.root, {this.waitForCreation});

  final Directory root;
  final Future<void>? waitForCreation;
  bool creationStarted = false;
  String? discardedPath;
  String? inspectedSelection;

  @override
  Future<bool> isEncryptedBackup(String filePath) async {
    inspectedSelection = filePath;
    return true;
  }

  @override
  Future<TemporaryBackupCreationResult> createTemporaryBackup(
    String fileName, {
    required String password,
  }) async {
    creationStarted = true;
    await waitForCreation;
    final file = File(path.join(root.path, fileName));
    file.writeAsBytesSync(const [1, 2, 3]);
    return TemporaryBackupCreationResult(
      filePath: file.path,
      backup: const BackupCreationResult(
        attachmentCount: 0,
        missingAttachmentCount: 0,
      ),
    );
  }

  @override
  Future<void> discardTemporaryBackup(String filePath) async {
    discardedPath = filePath;
    final file = File(filePath);
    if (file.existsSync()) file.deleteSync();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
