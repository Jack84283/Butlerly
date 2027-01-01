import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:butlerly/app/butlerly_app.dart';
import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/session/butlerly_app_lock_gate.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/config/app_configuration.dart';
import 'package:butlerly/core/database/local_database.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/import/butlerly_csv_template.dart';
import 'package:butlerly/core/logging/app_logger.dart';
import 'package:butlerly/features/foundation/presentation/add_page.dart';
import 'package:butlerly/features/foundation/presentation/transactions_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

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
    await services<FinanceServices>().saveUserPreference(
      UserPreference(
        locale: 'en',
        timeZoneId: 'UTC',
        baseCurrency: CurrencyCode('USD'),
        firstUseCompleted: true,
        transactionSaveSoundEnabled: false,
      ),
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

  for (final beforeUnlock in [true, false]) {
    testWidgets(
      'locked CSV selection can be reviewed once when returned ${beforeUnlock ? 'before' : 'after'} unlock',
      (tester) async {
        await _openPicker(tester, lockOnBackground: true);
        _background(tester);
        await tester.pumpAndSettle();
        final file = _SelectedCsv(valid: true);
        if (beforeUnlock) await _returnSelection(tester, picker, file);
        await tester.pumpAndSettle();
        expect(file.reads, 0);
        expect(find.text('sample.csv'), findsNothing);
        await _resumeAndUnlock(tester);
        if (!beforeUnlock) await _returnSelection(tester, picker, file);
        await _pumpUntil(tester, find.text('Resume file import'));
        expect(file.reads, 0);
        expect(find.byType(AddPage), findsOneWidget);
        expect(
          AppLockWorkspace.handoffsOf(
            tester.element(find.byType(AddPage)),
          )?.hasCsvSelection,
          isTrue,
        );
        await _tap(tester, find.text('Resume file import'));
        expect(find.text('sample.csv'), findsOneWidget);
        expect(file.reads, 0);
        await _tap(tester, find.text('Review selected file'));
        await _pumpUntil(tester, find.text('Review transaction CSV'));
        await tester.pumpAndSettle();
        expect(await tester.runAsync(() => _transactionCount(database)), 0);
        await _tap(tester, find.text('Import valid rows'));
        await _pumpUntil(tester, find.text('Import summary'));
        await tester.pumpAndSettle();
        expect(await tester.runAsync(() => _transactionCount(database)), 1);
        expect(file.reads, 1);
        await _tap(tester, find.text('Done'));
        expect(find.text('Resume file import'), findsNothing);
        expect(picker.opens, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('expired CSV picker result cannot be resumed', (tester) async {
    await _openPicker(tester, lockOnBackground: true);
    _background(tester);
    await tester.pump(const Duration(minutes: 5));
    final file = _SelectedCsv(valid: true);
    await _returnSelection(tester, picker, file);
    await _resumeAndUnlock(tester);
    expect(find.text('Resume file import'), findsNothing);
    expect(file.reads, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('user can discard the selected file after unlocking', (
    tester,
  ) async {
    await _openPicker(tester, lockOnBackground: true);
    _background(tester);
    await tester.pumpAndSettle();
    final file = _SelectedCsv(valid: true);
    await _returnSelection(tester, picker, file);
    await _resumeAndUnlock(tester);
    await _pumpUntil(tester, find.text('Resume file import'));
    await _tap(tester, find.text('Resume file import'));
    await _tap(tester, find.text('Cancel'));
    expect(find.text('Resume file import'), findsNothing);
    expect(file.reads, 0);
    expect(await tester.runAsync(() => _transactionCount(database)), 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final succeeds in [false, true]) {
    for (final revised in [false, true]) {
      testWidgets(
        'a pending save ${succeeds ? 'succeeds' : 'fails'} after unlock with ${revised ? 'new edits' : 'an unchanged form'}',
        (tester) async {
          final db = database.persistenceDatabase;
          final writes = _DelayedFirstSave(SqliteTransactionRepository(db));
          await services.unregister<FinanceServices>();
          services.registerSingleton(
            FinanceServices(
              writes,
              SqlitePaymentSourceRepository(db),
              SqliteMerchantRepository(db),
              SqliteCategoryRepository(db),
              SqliteTagRepository(db),
              SqliteEvidenceRepository(db),
              SqliteUserPreferenceRepository(db),
            ),
          );
          final session = _session(tester, lockOnBackground: true);
          services.registerSingleton(
            session,
            dispose: (value) => value.dispose(),
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          appRouter.go('/transactions/add');
          await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
          await tester.pumpAndSettle();
          await _tap(tester, find.text('Unlock Butlerly'));
          final amount = find.byKey(const ValueKey('transaction-amount-field'));
          final save = find.byKey(const ValueKey('transaction-save-locally'));
          await _pumpUntil(tester, amount);
          await tester.enterText(amount, '73.42');
          await _tap(tester, save);
          for (
            var attempt = 0;
            attempt < 200 && writes.attempts == 0;
            attempt++
          ) {
            await tester.pump();
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
          }
          expect(writes.attempts, 1);

          _background(tester);
          await tester.pumpAndSettle();
          expect(
            find.byType(TransactionEditorPage, skipOffstage: false),
            findsNothing,
          );
          await _resumeAndUnlock(tester);
          await _pumpUntil(tester, amount);
          expect(
            tester.widget<TextFormField>(amount).controller!.text,
            '73.42',
          );
          expect(tester.widget<FilledButton>(save).onPressed, isNull);
          expect(await tester.runAsync(() => _transactionCount(database)), 0);
          if (revised) await tester.enterText(amount, '84.36');
          expect(tester.widget<FilledButton>(save).onPressed, isNull);
          writes.outcome.complete(succeeds);

          if (succeeds && !revised) {
            await _pumpUntil(tester, find.byType(AddPage));
            expect(writes.attempts, 1);
          } else {
            await _pumpUntil(
              tester,
              find.widgetWithText(FilledButton, 'Save locally'),
            );
            expect(
              tester.widget<TextFormField>(amount).controller!.text,
              revised ? '84.36' : '73.42',
            );
            expect(
              await tester.runAsync(() => _transactionCount(database)),
              succeeds ? 1 : 0,
            );
            expect(writes.attempts, 1);
            await _tap(tester, save);
            await _pumpUntil(tester, find.byType(AddPage));
            expect(writes.attempts, 2);
          }
          final stored = await tester.runAsync(writes.listAll);
          expect(
            stored!.single.money.amount.toString(),
            revised ? '84.36' : '73.42',
          );
          await tester.pumpWidget(const SizedBox.shrink());
          appRouter.go('/');
        },
      );
    }
  }

  for (final background in [false, true]) {
    testWidgets(
      'production ${background ? 'edit' : 'new transaction'} draft survives ${background ? 'default background' : 'idle'} lock',
      (tester) async {
        final session = _session(tester, lockOnBackground: true);
        services.registerSingleton(
          session,
          dispose: (value) => value.dispose(),
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        appRouter.go(background ? '/add' : '/transactions/add');
        await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
        await tester.pumpAndSettle();
        await _tap(tester, find.text('Unlock Butlerly'));
        if (background) {
          final finance = services<FinanceServices>();
          final stored = await tester.runAsync(
            () => finance.createTransaction(
              CreateTransactionCommand(
                id: 'edit-draft-original',
                provenanceId: 'edit-draft-original-provenance',
                timing: KnownTransactionTime(DateTime.utc(2026, 8, 9, 12)),
                money: Money(
                  amount: DecimalValue.parse('19.00'),
                  currency: CurrencyCode('USD'),
                ),
                direction: TransactionDirection.expense,
                transactionDate: '2026-08-09',
              ),
            ),
          );
          final existing =
              (stored! as ApplicationSuccess<TransactionDto>).value;
          await _pumpUntil(tester, find.byType(AddPage));
          unawaited(
            Navigator.of(tester.element(find.byType(AddPage))).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    TransactionEditorPage(finance: finance, existing: existing),
              ),
            ),
          );
        }
        final amount = find.byKey(const ValueKey('transaction-amount-field'));
        final notes = find.byKey(const ValueKey('transaction-notes-field'));
        await _pumpUntil(tester, amount);
        await tester.enterText(amount, '73.42');
        await _scrollToNotes(tester, notes);
        await tester.enterText(notes, 'Unsaved test note');
        await tester.pumpAndSettle();

        if (background) {
          _background(tester);
          await tester.pumpAndSettle();
        } else {
          await tester.pump(const Duration(minutes: 5));
        }
        expect(
          find.byType(TransactionEditorPage, skipOffstage: false),
          findsNothing,
        );
        expect(
          await tester.runAsync(() => _transactionCount(database)),
          background ? 1 : 0,
        );
        if (background) {
          await _resumeAndUnlock(tester);
        } else {
          await _tap(tester, find.text('Unlock Butlerly'));
        }
        await _pumpUntil(tester, amount);
        expect(tester.widget<TextFormField>(amount).controller!.text, '73.42');
        await _scrollToNotes(tester, notes);
        expect(
          tester.widget<TextFormField>(notes).controller!.text,
          'Unsaved test note',
        );
        expect(
          await tester.runAsync(() => _transactionCount(database)),
          background ? 1 : 0,
        );
        await _tap(
          tester,
          find.byKey(const ValueKey('transaction-save-locally')),
        );
        await _pumpUntil(tester, find.byType(AddPage));
        expect(await tester.runAsync(() => _transactionCount(database)), 1);
        if (background) {
          final saved = await tester.runAsync(
            () => services<FinanceServices>().getTransaction(
              'edit-draft-original',
            ),
          );
          expect(
            (saved! as ApplicationSuccess<TransactionDto>).value.notes,
            'Unsaved test note',
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
        appRouter.go('/');
      },
    );
  }
}

Future<void> _openPicker(
  WidgetTester tester, {
  required bool lockOnBackground,
}) async {
  final session = _session(tester, lockOnBackground: lockOnBackground);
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

AppLockSession _session(WidgetTester tester, {required bool lockOnBackground}) {
  final clock = tester.binding.clock;
  final start = clock.now();
  return AppLockSession(
    readPolicy: () async => AppLockPolicy(lockOnBackground: lockOnBackground),
    authenticate: () =>
        AppLockChallenge(result: Future.value(true), cancel: () async {}),
    elapsedTime: () => clock.now().difference(start),
  );
}

void _background(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
}

Future<void> _resumeAndUnlock(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Unlock Butlerly'));
}

Future<void> _pumpUntil(WidgetTester tester, Finder target) async {
  for (var attempt = 0; attempt < 200 && target.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  expect(
    target,
    findsOneWidget,
    reason: tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data)
        .whereType<String>()
        .join(' | '),
  );
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _scrollToNotes(WidgetTester tester, Finder notes) =>
    tester.scrollUntilVisible(
      notes,
      350,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('transaction-editor-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );

Future<void> _returnSelection(
  WidgetTester tester,
  _CsvPicker picker,
  XFile file,
) async {
  await tester.runAsync(() async {
    picker.result.complete(file);
    await Future<void>.delayed(Duration.zero);
  });
  await tester.pump();
}

Future<int> _transactionCount(LocalDatabase database) async =>
    (await database.database.rawQuery(
          'SELECT COUNT(*) AS count FROM transactions',
        )).single['count']!
        as int;

class _DelayedFirstSave implements TransactionRepository {
  _DelayedFirstSave(this.delegate);

  final TransactionRepository delegate;
  final outcome = Completer<bool>();
  int attempts = 0;

  @override
  Future<void> save(Transaction transaction) async {
    if (++attempts == 1) {
      if (!await outcome.future) {
        throw const RepositoryException(
          RepositoryFailureCode.storageFull,
          'save transaction',
        );
      }
    }
    await delegate.save(transaction);
  }

  @override
  Future<Transaction?> findById(TransactionId id) => delegate.findById(id);

  @override
  Future<List<Transaction>> listAll() => delegate.listAll();

  @override
  Future<List<Transaction>> query(TransactionRepositoryQuery query) =>
      delegate.query(query);

  @override
  Future<void> removePermanently(TransactionId id) =>
      delegate.removePermanently(id);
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
  _SelectedCsv({this.valid = false}) : super('sample.csv');

  final bool valid;
  int reads = 0;

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async {
    reads++;
    return valid
        ? '${ButlerlyCsvTemplate.content(ButlerlyCsvKind.transactions)}2026-08-09,Sample shop,12.50,USD,Expense,,,,\r\n'
        : 'invalid CSV header';
  }
}
