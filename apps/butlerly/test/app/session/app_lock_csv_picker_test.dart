import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:butlerly/app/session/butlerly_app_lock_gate.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/config/app_configuration.dart';
import 'package:butlerly/core/database/local_database.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/logging/app_logger.dart';
import 'package:butlerly/features/foundation/presentation/add_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late _CsvPicker picker;
  late LocalDatabase database;
  late Directory directory;

  setUp(() async {
    final originalPicker = FileSelectorPlatform.instance;
    picker = _CsvPicker();
    FileSelectorPlatform.instance = picker;
    addTearDown(() => FileSelectorPlatform.instance = originalPicker);
    directory = await Directory.systemTemp.createTemp('butlerly-lock-csv-');
    database = LocalDatabase(
      logger: AppLogger(),
      factory: databaseFactoryFfi,
      databaseDirectory: directory.path,
    );
    await database.initialize();
    configureDependencies(
      configuration: const AppConfiguration(),
      database: database,
      logger: AppLogger(),
    );
  });

  tearDown(() async {
    await services.reset();
    await database.close();
    await directory.delete(recursive: true);
  });

  testWidgets('CSV picker waits while covered and previews once on resume', (
    tester,
  ) async {
    await _openPicker(tester, lockOnBackground: false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    final file = _SelectedCsv();
    picker.result.complete(file);
    await tester.pumpAndSettle();
    expect(file.reads, 0);
    expect(find.text('Import validation'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final validation = find.text('Import validation');
    for (
      var attempt = 0;
      attempt < 100 && validation.evaluate().isEmpty;
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 40));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    expect(validation, findsOneWidget);
    expect(file.reads, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('background lock discards an obsolete CSV picker result', (
    tester,
  ) async {
    await _openPicker(tester, lockOnBackground: true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlock Butlerly'));
    await tester.pumpAndSettle();

    final file = _SelectedCsv();
    picker.result.complete(file);
    await tester.pumpAndSettle();
    expect(file.reads, 0);
    expect(find.text('Import validation'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _openPicker(
  WidgetTester tester, {
  required bool lockOnBackground,
}) async {
  final session = AppLockSession(
    readPolicy: () async => AppLockPolicy(lockOnBackground: lockOnBackground),
    authenticate: () =>
        AppLockChallenge(result: Future.value(true), cancel: () async {}),
    elapsedTime: () => Duration.zero,
  );
  addTearDown(session.dispose);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [AppLocalizations.delegate],
      home: const AddPage(),
      builder: (_, child) => ButlerlyAppLockGate(
        session: session,
        unenrolledChild: const SizedBox.shrink(),
        child: child!,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Unlock Butlerly'));
  await tester.pumpAndSettle();
  final importFile = find.textContaining(
    RegExp(r'^Import (file|from local file)$'),
  );
  await tester.ensureVisible(importFile);
  await tester.tap(importFile);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Transactions'));
  await tester.pumpAndSettle();
  expect((FileSelectorPlatform.instance as _CsvPicker).opens, 1);
}

class _CsvPicker extends FileSelectorPlatform {
  final result = Completer<XFile?>();
  int opens = 0;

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

class _SelectedCsv extends XFile {
  _SelectedCsv() : super('sample.csv');

  int reads = 0;

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async {
    reads++;
    return 'invalid CSV header';
  }
}
