import 'dart:io';

import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/core/config/app_configuration.dart';
import 'package:butlerly/core/data/local_data_manager.dart';
import 'package:butlerly/core/database/local_database.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/evidence/local_evidence_store.dart';
import 'package:butlerly/core/evidence/platform_ocr_recognizer.dart';
import 'package:butlerly/core/logging/app_logger.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_controls.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/features/foundation/presentation/statement_capture_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  setUpAll(() async {
    await initializeDateFormatting('en');
  });
  const channel = MethodChannel('butlerly/local_ocr');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory root;
  late Directory evidenceDirectory;
  late File original;
  late LocalDatabase database;
  late FinanceServices finance;
  const originalBytes = [0, 1, 2, 3, 4, 5, 255];

  test('duplicate-only import summary opens Possible Duplicates', () {
    expect(
      statementImportReviewRoute(
        const StatementImportSummary(
          imported: 0,
          needsReview: 0,
          possibleDuplicates: 1,
          failed: 0,
        ),
      ),
      '/review?view=duplicates',
    );
  });

  setUp(() async {
    await services.reset();
    root = await Directory.systemTemp.createTemp('butlerly-statement-capture-');
    evidenceDirectory = Directory('${root.path}/evidence');
    original = File('${root.path}/statement.heic');
    await original.writeAsBytes(originalBytes);
    database = LocalDatabase(
      logger: AppLogger(),
      factory: databaseFactoryFfi,
      databaseDirectory: root.path,
    );
    await database.initialize();
    configureDependencies(
      configuration: const AppConfiguration(),
      database: database,
      logger: AppLogger(),
    );
    finance = services<FinanceServices>();
    await services.unregister<LocalEvidenceStore>();
    services.registerSingleton<LocalEvidenceStore>(
      LocalEvidenceStore(
        LocalDataManager(database, localEvidenceDirectory: evidenceDirectory),
        finance,
      ),
    );
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
    await services.reset();
    await database.close();
    await root.delete(recursive: true);
  });

  Future<void> capture(
    WidgetTester tester, {
    Size? viewport,
    double textScale = 1,
    Locale locale = const Locale('en'),
    ThemeData? theme,
    OcrRecognizer? ocrRecognizer,
    Future<void> Function()? confirmContext,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: MediaQuery(
          data: MediaQueryData(
            size:
                viewport ??
                tester.view.physicalSize / tester.view.devicePixelRatio,
            textScaler: TextScaler.linear(textScale),
          ),
          child: StatementCapturePage(
            pickImage: (_) async => XFile(original.path),
            pickFile: () async => XFile(original.path),
            ocrRecognizer: ocrRecognizer,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.photo_library_outlined));
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;

    var completed = false;
    for (var attempt = 0; attempt < 500; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      if (confirmContext != null &&
          find.text('Confirm statement details').evaluate().isNotEmpty) {
        await confirmContext();
        confirmContext = null;
      }
      // Capture results use ButlerlyCard; Material Card appears only in
      // optional recovery surfaces. Wait for the real persisted result row.
      if (find.byType(ButlerlyLoadingState).evaluate().isEmpty &&
          find.byType(ButlerlyCard).evaluate().isNotEmpty) {
        completed = true;
        break;
      }
    }
    if (!completed) {
      fail(
        'Statement capture UI did not finish reloading '
        '(loading: ${find.byType(ButlerlyLoadingState).evaluate().length}, '
        'results: ${find.byType(ButlerlyCard).evaluate().length}).',
      );
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  testWidgets('a valid currency cannot submit a malformed statement year', (
    tester,
  ) async {
    await tester.runAsync(
      () => finance.saveUserPreference(
        UserPreference(
          locale: 'en',
          baseCurrency: CurrencyCode('CAD'),
          timeZoneId: 'UTC',
        ),
      ),
    );
    const text =
        'Citi Credit Card Statement\n2026 totals year-to-date\n'
        'Sale Date Post Date Description Amount\nPurchases\n11/04 11/05 MARKET 14.82';
    messenger.setMockMethodCallHandler(channel, (_) async => {'text': text});
    await capture(
      tester,
      confirmContext: () async {
        await tester.pump(const Duration(milliseconds: 350));
        final currency = find.widgetWithText(TextField, 'Currency');
        expect(tester.widget<TextField>(currency).controller?.text, 'CAD');
        final year = find.widgetWithText(
          TextFormField,
          'Year for transaction dates',
        );
        expect(
          tester.getTopLeft(currency).dy - tester.getBottomLeft(year).dy,
          12,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Year for transaction dates'),
          '99',
        );
        await tester.enterText(currency, 'JPY');
        await tester.pump();
        final confirm = find.widgetWithText(FilledButton, 'Confirm');
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Year for transaction dates'),
          '2026',
        );
        await tester.pump();
        expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
        await tester.tap(confirm);
      },
    );
    await tester.runAsync(() async {
      final list =
          await finance.statementServices!.list()
              as ApplicationSuccess<List<FinancialStatement>>;
      final rows =
          await finance.statementServices!.rows(list.value.single.id)
              as ApplicationSuccess<List<StatementRow>>;
      expect(rows.value.single.transactionDate?.year, 2026);
      expect(rows.value.single.currency, 'JPY');
      expect(rows.value.single.originalText, isNot(contains('JPY')));
    });
  });

  testWidgets('fallback card review shows persisted reconciliation status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {
        'text':
            'Citi Credit Card Statement\nBilling Currency USD\n'
            '2026-11-17 ADJUSTMENT -\$23.20 USD',
      },
    );
    await capture(tester, viewport: const Size(700, 1000));
    await tester.tap(find.byType(ButlerlyCard).first);
    final status = find.textContaining(
      'Insufficient information to reconcile statement totals',
    );
    for (var i = 0; i < 80 && status.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(status, findsOneWidget);
  });

  for (final merchantViewport in [
    const Size(390, 1100),
    const Size(1200, 1100),
  ]) {
    testWidgets(
      'packaged merchant is authoritative in review at ${merchantViewport.width}',
      (tester) async {
        tester.view.physicalSize = merchantViewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        messenger.setMockMethodCallHandler(
          channel,
          (_) async => {
            'text': '''
Costco Anywhere Visa Card by Citi
Account number ending in: 1234
Billing period: 10/19/2026 - 11/18/2026
Page 1 of 1
CARDHOLDER SUMMARY
New Charges USD 14.82
ACCOUNT SUMMARY
Sale Date Post Date Description Amount
Purchases
11/04 11/05 7-ELEVEN 14315 14.82
''',
          },
        );

        await capture(
          tester,
          viewport: Size(merchantViewport.width, 1000),
          theme: merchantViewport.width >= 1200
              ? AppTheme.navy
              : AppTheme.light,
        );
        await tester.runAsync(() async {
          final row = (await database.database.query('statement_rows')).single;
          expect(row['merchant_descriptor'], '7-ELEVEN 14315');
          expect(row['merchant_id'], 'merchant.7_eleven');
          expect(row['original_text'], contains('7-ELEVEN 14315'));
        });

        await tester.tap(find.byType(ButlerlyCard).first);
        for (
          var attempt = 0;
          attempt < 100 && find.text('7-Eleven').evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 30));
        }
        expect(find.text('7-Eleven'), findsOneWidget);
        final edit = find.widgetWithText(ButlerlyCompactActionButton, 'Edit');
        await tester.ensureVisible(edit);
        await tester.tap(edit);
        for (
          var attempt = 0;
          attempt < 100 &&
              find.byType(ButlerlyMerchantSelector).evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 30));
        }
        expect(
          tester
              .widget<ButlerlyMerchantSelector>(
                find.byType(ButlerlyMerchantSelector),
              )
              .value,
          'merchant.7_eleven',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Amount'),
          '15.00',
        );
        final aliasesBefore = await tester.runAsync(
          () => database.database.query('merchant_aliases', orderBy: 'id'),
        );
        final transactionsBefore = await tester.runAsync(
          () => database.database.query('transactions', orderBy: 'id'),
        );
        final expectedMerchant = merchantViewport.width >= 1200
            ? 'merchant.costco'
            : 'merchant.7_eleven';
        final expectedMerchantName = merchantViewport.width >= 1200
            ? 'Costco'
            : '7-Eleven';
        expect(find.byType(CheckboxListTile), findsNothing);
        if (merchantViewport.width >= 1200) {
          tester
              .widget<ButlerlyMerchantSelector>(
                find.byType(ButlerlyMerchantSelector),
              )
              .onChanged(expectedMerchant);
          await tester.pump();
          expect(
            tester
                .widget<CheckboxListTile>(find.byType(CheckboxListTile))
                .value,
            isTrue,
          );
          tester
              .widget<CheckboxListTile>(find.byType(CheckboxListTile))
              .onChanged!(false);
          await tester.pump();
        }
        final saveCorrections = find.widgetWithText(
          FilledButton,
          'Save corrections',
        );
        await tester.ensureVisible(saveCorrections);
        await tester.pumpAndSettle();
        await tester.tap(saveCorrections);
        for (var attempt = 0; attempt < 100; attempt++) {
          final saved = await tester.runAsync(
            () => database.database.query('statement_rows'),
          );
          if (saved?.single['amount'] == '15' &&
              saved?.single['merchant_id'] == expectedMerchant) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 30));
        }
        await tester.runAsync(() async {
          final row = (await database.database.query('statement_rows')).single;
          expect(row['merchant_id'], expectedMerchant, reason: '$row');
          expect(row['amount'], '15');
          expect(
            await database.database.query('merchant_aliases', orderBy: 'id'),
            equals(aliasesBefore!),
          );
          expect(
            await database.database.query('transactions', orderBy: 'id'),
            equals(transactionsBefore!),
          );
          expect(
            row['source_context'],
            contains(
              merchantViewport.width >= 1200
                  ? 'merchantExplicitlySelected'
                  : 'merchantInferred',
            ),
          );
        });
        for (
          var attempt = 0;
          attempt < 100 &&
              find.byType(ButlerlyMerchantSelector).evaluate().isNotEmpty;
          attempt++
        ) {
          await tester.pump(const Duration(milliseconds: 30));
        }
        expect(find.byType(ButlerlyMerchantSelector), findsNothing);
        for (
          var attempt = 0;
          attempt < 100 && find.text(expectedMerchantName).evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 30));
        }
        expect(find.text(expectedMerchantName), findsAtLeastNWidgets(1));
      },
    );
  }

  testWidgets('remembered mapping reassesses five statement rows and counts', (
    tester,
  ) async {
    const viewport = Size(1200, 1100);
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final sourceId = PaymentSourceId('sample-card');
    await tester.runAsync(() async {
      await finance.savePaymentSource(
        PaymentSource(
          id: sourceId,
          name: 'Example card',
          type: PaymentSourceType.card,
          lastFour: '1234',
          issuer: 'Citi',
          currency: 'USD',
        ),
      );
      final now = DateTime.utc(2026, 11, 4);
      final repository = SqliteTransactionRepository(
        database.persistenceDatabase,
      );
      for (final (id, amount) in [
        ('existing-purchase', '11'),
        ('ambiguous-one', '15'),
        ('ambiguous-two', '15'),
      ]) {
        await repository.save(
          Transaction(
            id: TransactionId(id),
            timing: const UnknownTransactionTime(
              UnknownTransactionTimeReason.unknown,
            ),
            money: Money(
              amount: DecimalValue.parse(amount),
              currency: CurrencyCode('USD'),
            ),
            direction: TransactionDirection.expense,
            sourceType: TransactionSourceType.manual,
            transactionDate: '2026-11-04',
            description: 'Costco purchase',
            merchantId: MerchantId('merchant.costco'),
            paymentSourceId: sourceId,
            provenance: [
              Provenance(
                id: ProvenanceId('provenance-$id'),
                sourceType: ProvenanceSourceType.userEntry,
                capturedAt: now,
              ),
            ],
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
    });
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {
        'text': '''
Costco Anywhere Visa Card by Citi
Account number ending in: 1234
Billing period: 10/19/2026 - 11/18/2026
Page 1 of 1
CARDHOLDER SUMMARY
New Charges USD 266.00
ACCOUNT SUMMARY
Sale Date Post Date Description Amount
Purchases
11/04 11/05 ZQX MERCHANT 11.00
11/04 11/05 ZQX MERCHANT 40.00
11/04 11/05 ZQX MERCHANT 80.00
11/04 11/05 ZQX MERCHANT 120.00
11/04 11/05 ZQX MERCHANT 15.00
''',
      },
    );
    await capture(tester, viewport: viewport, theme: AppTheme.navy);
    final before = await tester.runAsync(() async {
      final rows = await database.database.query('statement_rows');
      expect(rows, hasLength(5));
      expect(rows.every((row) => row['merchant_id'] == null), isTrue);
      await database.database.update('statement_rows', {'confidence': .9});
      return database.database.query('transactions', orderBy: 'id');
    });
    await tester.tap(find.byType(ButlerlyCard).first);
    Future<void> waitFor(Finder finder) async {
      for (
        var attempt = 0;
        attempt < 100 && finder.evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(finder, findsOneWidget);
    }

    await waitFor(find.widgetWithText(ChoiceChip, 'All (5)'));
    expect(find.widgetWithText(ChoiceChip, 'Matched (0)'), findsOneWidget);
    final edit = find.widgetWithText(ButlerlyCompactActionButton, 'Edit').first;
    final reviewScroll = tester.state<ScrollableState>(
      find.ancestor(of: edit, matching: find.byType(Scrollable)).first,
    );
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await waitFor(find.byType(ButlerlyMerchantSelector));
    tester
        .widget<ButlerlyMerchantSelector>(find.byType(ButlerlyMerchantSelector))
        .onChanged('merchant.costco');
    await tester.pump();
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    final save = find.widgetWithText(FilledButton, 'Save corrections');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    for (var attempt = 0; attempt < 100; attempt++) {
      final rows = await tester.runAsync(
        () => database.database.query('statement_rows'),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (rows != null &&
          rows.length == 5 &&
          rows.every((row) => row['merchant_id'] == 'merchant.costco')) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
    }
    await tester.runAsync(() async {
      final rows = await database.database.query('statement_rows');
      expect(rows, hasLength(5));
      expect(
        rows.every((row) => row['merchant_id'] == 'merchant.costco'),
        isTrue,
      );
      expect(
        await database.database.query(
          'merchant_aliases',
          where: 'payment_source_id = ? AND merchant_id = ?',
          whereArgs: ['sample-card', 'merchant.costco'],
        ),
        hasLength(1),
      );
      expect(
        await database.database.query('transactions', orderBy: 'id'),
        equals(before!),
      );
    });
    // The correction sheet and ensureVisible may move the review list away
    // from its lazily built header. Scrolling is not a reassessment trigger.
    await tester.pumpAndSettle();
    reviewScroll.position.jumpTo(0);
    await tester.pump();
    await waitFor(find.widgetWithText(ChoiceChip, 'Matched (1)'));
    expect(find.widgetWithText(ChoiceChip, 'All (5)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Not Matched (3)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Needs review (1)'), findsOneWidget);
  });

  for (final viewport in [const Size(390, 1100), const Size(1200, 1100)]) {
    testWidgets(
      'statement review shows classification and settlement actions at ${viewport.width}',
      (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const text = '''
Costco Anywhere Visa Card by Citi
Account number ending in: 1234
Billing period: 10/19/2026 - 11/18/2026
Page 1 of 2
CARDHOLDER SUMMARY
New Charges USD 14.82
ACCOUNT SUMMARY
Sale Date Post Date Description Amount
Payments and Credits
    11/15 AUTOPAY -542.90
Purchases
11/04 11/05 EXAMPLE MARKET 14.82
''';
        await tester.runAsync(
          () => finance.savePaymentSource(
            PaymentSource(
              id: PaymentSourceId('sample-card'),
              name: 'Example card',
              type: PaymentSourceType.card,
              lastFour: '1234',
              issuer: 'Citi',
              currency: 'USD',
            ),
          ),
        );
        messenger.setMockMethodCallHandler(
          channel,
          (_) async => {'text': text},
        );
        await capture(
          tester,
          viewport: viewport,
          theme: viewport.width >= 1200 ? AppTheme.navy : AppTheme.light,
        );
        // This test exercises the high-confidence classification card.
        // The mocked text-only OCR path does not supply confidence scores.
        await tester.runAsync(
          () => database.database.update(
            'statement_rows',
            {'confidence': .9},
            where: 'row_kind = ?',
            whereArgs: [StatementRowKind.purchase.name],
          ),
        );
        await tester.tap(find.byType(ButlerlyCard).first);
        for (
          var i = 0;
          i < 80 &&
              find
                  .textContaining('Purchase subtotal matches New Charges')
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Purchase subtotal matches New Charges'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Full statement coverage is unverified'),
          findsOneWidget,
        );
        expect(find.textContaining('Extracted purchases'), findsOneWidget);
        final unmatchedFilter = find.widgetWithText(
          ChoiceChip,
          'Not Matched (1)',
        );
        for (
          var attempt = 0;
          attempt < 80 && unmatchedFilter.evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.widgetWithText(ChoiceChip, 'Matched (0)'), findsOneWidget);
        expect(unmatchedFilter, findsOneWidget);
        expect(
          find.widgetWithText(ChoiceChip, 'Needs review (1)'),
          findsOneWidget,
        );
        expect(find.text('Matched: 0'), findsNothing);
        expect(find.text('Not Matched: 1'), findsNothing);
        expect(find.text('Needs review: 1'), findsNothing);
        await tester.ensureVisible(unmatchedFilter);
        await tester.tap(unmatchedFilter);
        await tester.pumpAndSettle();
        expect(tester.widget<ChoiceChip>(unmatchedFilter).selected, isTrue);
        expect(find.text('AUTOPAY'), findsNothing);

        final edit = find.widgetWithText(ButlerlyCompactActionButton, 'Edit');
        await tester.ensureVisible(edit);
        await tester.tap(edit);
        for (
          var attempt = 0;
          attempt < 80 && find.text('Correct extracted row').evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.text('Correct extracted row'), findsOneWidget);
        final rowsBeforeCancel = await tester.runAsync(
          () => database.database.query('statement_rows', orderBy: 'id'),
        );
        final aliasesBeforeCancel = await tester.runAsync(
          () => database.database.query('merchant_aliases', orderBy: 'id'),
        );
        final transactionsBeforeCancel = await tester.runAsync(
          () => database.database.query('transactions', orderBy: 'id'),
        );
        tester
            .widget<ButlerlyMerchantSelector>(
              find.byType(ButlerlyMerchantSelector),
            )
            .onChanged('merchant.costco');
        await tester.pump();
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isTrue,
        );
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Cancel'),
            )
            .onPressed!();
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All (2)'))
              .selected,
          isTrue,
        );
        expect(find.text('AUTOPAY'), findsOneWidget);
        await tester.runAsync(() async {
          expect(
            await database.database.query('statement_rows', orderBy: 'id'),
            equals(rowsBeforeCancel!),
          );
          expect(
            await database.database.query('merchant_aliases', orderBy: 'id'),
            equals(aliasesBeforeCancel!),
          );
          expect(
            await database.database.query('transactions', orderBy: 'id'),
            equals(transactionsBeforeCancel!),
          );
        });

        await tester.ensureVisible(unmatchedFilter);
        await tester.tap(unmatchedFilter);
        await tester.pumpAndSettle();
        expect(find.text('AUTOPAY'), findsNothing);
        final importData = find.byKey(
          const ValueKey('statement-review-import-data'),
        );
        await tester.ensureVisible(importData);
        await tester.tap(importData);
        for (
          var attempt = 0;
          attempt < 80 &&
              find.text('Confirm Eligible Items').evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.text('Confirm Eligible Items'), findsOneWidget);
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Cancel'),
            )
            .onPressed!();
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All (2)'))
              .selected,
          isTrue,
        );
        expect(find.text('AUTOPAY'), findsOneWidget);

        final action = find.widgetWithText(
          ButlerlyCompactActionButton,
          'Payment settlement',
        );
        await tester.ensureVisible(action);
        await tester.tap(action);
        for (
          var i = 0;
          i < 80 && find.text('Funding payment source').evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
        expect(find.text('Funding payment source'), findsWidgets);
        expect(
          find.text(
            'Confirm the billing period this payment covers (YYYY-MM-DD).',
          ),
          findsOneWidget,
        );
      },
    );
  }

  for (final mode in ['link', 'creation', 'follow-up']) {
    final link = mode == 'link';
    final postCommit = mode == 'follow-up';
    testWidgets('manual statement $mode failure is visible', (tester) async {
      const viewport = Size(700, 1100);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(() async {
        final sourceId = PaymentSourceId('sample-card');
        await finance.savePaymentSource(
          PaymentSource(
            id: sourceId,
            name: 'Example card',
            type: PaymentSourceType.card,
            lastFour: '1234',
            issuer: 'Citi',
            currency: 'USD',
          ),
        );
        if (link) {
          final now = DateTime.utc(2026, 11, 4);
          await SqliteTransactionRepository(database.persistenceDatabase).save(
            Transaction(
              id: TransactionId('existing-purchase'),
              timing: const UnknownTransactionTime(
                UnknownTransactionTimeReason.unknown,
              ),
              money: Money(
                amount: DecimalValue.parse('14.82'),
                currency: CurrencyCode('USD'),
              ),
              direction: TransactionDirection.expense,
              sourceType: TransactionSourceType.manual,
              transactionDate: '2026-11-04',
              description: 'EXAMPLE MARKET',
              paymentSourceId: sourceId,
              provenance: [
                Provenance(
                  id: ProvenanceId('existing-provenance'),
                  sourceType: ProvenanceSourceType.userEntry,
                  capturedAt: now,
                ),
              ],
              createdAt: now,
              updatedAt: now,
            ),
          );
          await database.database.execute("""
            CREATE TRIGGER reject_test_statement_link BEFORE UPDATE ON statement_rows
            WHEN NEW.status = 'linked'
            BEGIN SELECT RAISE(ABORT, 'forced link failure'); END
          """);
        } else if (postCommit) {
          await database.database.execute("""
              CREATE TRIGGER reject_test_statement_attachment BEFORE INSERT ON attachment_links
              BEGIN SELECT RAISE(ABORT, 'forced attachment failure'); END
            """);
        } else {
          await database.database.execute("""
            CREATE TRIGGER reject_test_statement_save BEFORE INSERT ON transactions
            BEGIN SELECT RAISE(ABORT, 'forced save failure'); END
          """);
        }
      });
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {
          'text': """
Costco Anywhere Visa Card by Citi
Account number ending in: 1234
Billing period: 10/19/2026 - 11/18/2026
Page 1 of 2
CARDHOLDER SUMMARY
New Charges USD 14.82
ACCOUNT SUMMARY
Sale Date Post Date Description Amount
Purchases
11/04 11/05 EXAMPLE MARKET 14.82
""",
        },
      );
      Future<void> waitFor(Finder finder) async {
        for (
          var attempt = 0;
          attempt < 100 && finder.evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 30));
        }
        expect(finder, findsOneWidget);
      }

      await capture(tester, viewport: viewport);
      await tester.tap(find.byType(ButlerlyCard).first);
      final save = find.widgetWithText(ButlerlyCompactActionButton, 'Save');
      await waitFor(save);
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      if (link) {
        final useExisting = find.text('Use existing');
        await waitFor(useExisting);
        await tester.pumpAndSettle();
        await tester.tap(useExisting);
      }
      final error = find.text(
        link
            ? 'Could not link the statement item.'
            : postCommit
            ? 'The transaction was confirmed, but its statement details need to be updated.'
            : 'Could not save the statement transaction.',
      );
      await waitFor(error);
      await tester.runAsync(() async {
        final row = (await database.database.query('statement_rows')).single;
        expect(row['transaction_id'], postCommit ? isNotNull : isNull);
        expect(
          await database.database.query('transactions'),
          hasLength(link || postCommit ? 1 : 0),
        );
      });
      if (postCommit) {
        expect(find.text('Retry'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => database.database.execute(
            'DROP TRIGGER reject_test_statement_attachment',
          ),
        );
        await tester.tap(find.byType(ButlerlyCard).first);
        final retry = find.text('Retry statement details');
        await waitFor(retry);
        await tester.pumpAndSettle();
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pump();
        for (var attempt = 0; attempt < 50; attempt++) {
          final repaired = await tester.runAsync(
            () => database.database.query('attachment_links'),
          );
          if (repaired!.isNotEmpty) break;
          await tester.pump(const Duration(milliseconds: 25));
        }
        await tester.runAsync(() async {
          expect(
            await database.database.query('attachment_links'),
            hasLength(1),
          );
          expect(await database.database.query('transactions'), hasLength(1));
        });
        for (
          var attempt = 0;
          attempt < 50 && retry.evaluate().isNotEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 25));
        }
        expect(retry, findsNothing);
      }
    });
  }

  test('statement file picker uses supported platform filters', () {
    final ios = statementFileTypeGroupForPlatform(TargetPlatform.iOS);
    final android = statementFileTypeGroupForPlatform(TargetPlatform.android);

    expect(ios.uniformTypeIdentifiers, contains('com.adobe.pdf'));
    expect(ios.uniformTypeIdentifiers, contains('public.image'));
    expect(android.extensions, isNot(contains('pdf')));
    expect(android.extensions, contains('jpg'));
  });

  testWidgets('statement picker failure leaves a retryable page', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: StatementCapturePage(
          pickImage: (_) async => throw StateError('picker unavailable'),
          loadInitialData: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.photo_library_outlined));
    await tester.pump();

    expect(
      find.text('Statement capture could not be opened. Please retry.'),
      findsOneWidget,
    );
    final photoButton = find.ancestor(
      of: find.byIcon(Icons.photo_library_outlined),
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(photoButton).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'historical unavailable diagnostics expose no journal recovery actions',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: CaptureRecoveryActions(
            fileName: 'statement-historical-id',
            onRepair: () {},
            onDismiss: () {},
          ),
        ),
      );

      expect(find.text('Resolve recovery record'), findsNothing);
      expect(find.text('Dismiss record'), findsNothing);
    },
  );

  testWidgets('existing statement file uses the local OCR intake path', (
    tester,
  ) async {
    const rawText = '2026-08-12 MERCHANT -123.45 USD';
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {
        'text': rawText,
        'observations': [
          {
            'text': rawText,
            'confidence': .9,
            'left': .1,
            'top': .3,
            'width': .8,
            'height': .03,
            'pageIndex': 0,
            'order': 0,
          },
        ],
      },
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: StatementCapturePage(
          pickImage: (_) async => XFile(original.path),
          pickFile: () async => XFile(original.path),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.file_open_outlined));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    debugDefaultTargetPlatformOverride = null;
    var completed = false;
    for (var attempt = 0; attempt < 500; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      // Capture results use ButlerlyCard; Material Card appears only in
      // optional recovery surfaces. Wait for the real persisted result row.
      if (find.byType(ButlerlyLoadingState).evaluate().isEmpty &&
          find.byType(ButlerlyCard).evaluate().isNotEmpty) {
        completed = true;
        break;
      }
    }
    if (!completed) {
      fail(
        'Statement file intake UI did not finish reloading '
        '(loading: ${find.byType(ButlerlyLoadingState).evaluate().length}, '
        'results: ${find.byType(ButlerlyCard).evaluate().length}).',
      );
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    late List<FinancialStatement> statements;
    await tester.runAsync(() async {
      statements =
          (await finance.statementServices!.list()
                  as ApplicationSuccess<List<FinancialStatement>>)
              .value;
    });
    expect(statements, hasLength(1));
    expect(statements.single.originalFilename, 'statement.heic');
    expect(tester.takeException(), isNull);
  });

  test('identical statement source is idempotent after restart', () async {
    final store = services<LocalEvidenceStore>();
    final first = await store.preserve(XFile(original.path));
    final evidence = await store.storePreservedStatement(first);
    expect(evidence, isNotNull);
    final created = await finance.statementServices!.create(
      FinancialStatement(
        id: 'statement-idempotent',
        evidenceId: evidence!.id.value,
        status: StatementStatus.needsSource,
        originalFilename: 'statement.heic',
        createdAt: DateTime.utc(2026, 8, 9),
        updatedAt: DateTime.utc(2026, 8, 9),
      ),
      const [],
    );
    expect(created, isA<ApplicationSuccess<void>>());

    // Simulate an older installed database whose evidence provenance predates
    // source-fingerprint persistence.
    await database.database.update(
      'provenances',
      {'source_id': null},
      where: 'id = ?',
      whereArgs: [evidence.provenance.id.value],
    );

    final retry = await store.preserve(XFile(original.path));
    final found = await store.findStatementBySourceFingerprint(
      retry.sourceFingerprint!,
    );
    expect(found?.id, 'statement-idempotent');
    await store.discardPreserved(retry);

    await database.close();
    await database.initialize();
    await services.reset();
    configureDependencies(
      configuration: const AppConfiguration(),
      database: database,
      logger: AppLogger(),
    );
    finance = services<FinanceServices>();
    await services.unregister<LocalEvidenceStore>();
    services.registerSingleton<LocalEvidenceStore>(
      LocalEvidenceStore(
        LocalDataManager(database, localEvidenceDirectory: evidenceDirectory),
        finance,
      ),
    );
    final afterRestart = services<LocalEvidenceStore>();
    final retryAfterRestart = await afterRestart.preserve(XFile(original.path));
    final foundAfterRestart = await afterRestart
        .findStatementBySourceFingerprint(retryAfterRestart.sourceFingerprint!);
    expect(foundAfterRestart?.id, 'statement-idempotent');
    await afterRestart.discardPreserved(retryAfterRestart);
    expect(await database.database.query('financial_statements'), hasLength(1));
    expect(await database.database.query('evidence_items'), hasLength(1));
  });

  test(
    'missing historical statement evidence does not block a new import',
    () async {
      final store = services<LocalEvidenceStore>();
      final preserved = await store.preserve(XFile(original.path));
      final evidence = await store.storePreservedStatement(preserved);
      expect(evidence, isNotNull);
      final created = await finance.statementServices!.create(
        FinancialStatement(
          id: 'statement-missing-history',
          evidenceId: evidence!.id.value,
          status: StatementStatus.needsSource,
          originalFilename: 'historical.pdf',
          createdAt: DateTime.utc(2026, 8, 9),
          updatedAt: DateTime.utc(2026, 8, 9),
        ),
        const [],
      );
      expect(created, isA<ApplicationSuccess<void>>());
      final historicalFile = await store.fileFor(evidence);
      expect(historicalFile, isNotNull);
      await historicalFile!.delete();

      final retry = await store.preserve(XFile(original.path));
      expect(
        await store.findStatementBySourceFingerprint(retry.sourceFingerprint!),
        isNull,
      );
      expect(
        await store.listUnavailableStatementEvidence(),
        contains('statement-missing-history'),
      );
      await store.discardPreserved(retry);
    },
  );

  test(
    'recovers a typed statement journal in the current database session',
    () async {
      final store = services<LocalEvidenceStore>();
      final preserved = await store.preserve(XFile(original.path));
      final evidence = await store.storePreservedStatement(
        preserved,
        pendingStatementId: 'statement-current-session',
        pendingOriginalFilename: original.path,
        pendingCreatedAt: DateTime.utc(2026, 8, 9, 12),
      );
      expect(evidence, isNotNull);

      expect(await store.recoverPendingStatementCaptures(), 1);
      final statements =
          (await finance.statementServices!.list(includeArchived: true)
                  as ApplicationSuccess<List<FinancialStatement>>)
              .value;
      expect(
        statements.map((item) => item.id),
        contains('statement-current-session'),
      );
      expect(await store.recoverPendingStatementCaptures(), 0);
    },
  );

  test(
    'recovers a statement after evidence publication before statement save',
    () async {
      final store = services<LocalEvidenceStore>();
      final createdAt = DateTime.utc(2026, 8, 9, 12);
      final preserved = await store.preserve(XFile(original.path));
      final evidence = await store.storePreservedStatement(
        preserved,
        pendingStatementId: 'statement-pending-recovery',
        pendingOriginalFilename: original.path,
        pendingCreatedAt: createdAt,
      );
      expect(evidence, isNotNull);

      await database.close();
      await services.reset();
      await database.initialize();
      configureDependencies(
        configuration: const AppConfiguration(),
        database: database,
        logger: AppLogger(),
      );
      finance = services<FinanceServices>();
      await services.unregister<LocalEvidenceStore>();
      services.registerSingleton<LocalEvidenceStore>(
        LocalEvidenceStore(
          LocalDataManager(database, localEvidenceDirectory: evidenceDirectory),
          finance,
        ),
      );

      final afterRestart = services<LocalEvidenceStore>();
      expect(await afterRestart.recoverPendingStatementCaptures(), 1);
      final statements =
          (await finance.statementServices!.list(includeArchived: true)
                  as ApplicationSuccess<List<FinancialStatement>>)
              .value;
      expect(statements, hasLength(1));
      expect(statements.single.id, 'statement-pending-recovery');
      expect(statements.single.evidenceId, evidence!.id.value);
      expect(statements.single.extractionMessage, 'statementProcessingFailed');
      final published = await afterRestart.fileFor(evidence);
      expect(published, isNotNull);
      expect(await published!.exists(), isTrue);
      expect(await afterRestart.recoverPendingStatementCaptures(), 0);
    },
  );

  test(
    'published statement evidence remains retryable after save failure',
    () async {
      final store = services<LocalEvidenceStore>();
      final createdAt = DateTime.utc(2026, 8, 9, 12);
      final source = await store.preserve(XFile(original.path));
      final evidence = await store.storePreservedStatement(
        source,
        pendingStatementId: 'statement-retryable',
        pendingOriginalFilename: original.path,
        pendingCreatedAt: createdAt,
      );
      expect(evidence, isNotNull);
      final published = await store.fileFor(evidence!);
      expect(published, isNotNull);
      expect(await published!.exists(), isTrue);

      expect(
        await store.rollbackPendingStatementCaptureForRetry(
          statementId: 'statement-retryable',
          source: source,
          evidence: evidence,
        ),
        isTrue,
      );
      expect(await published.exists(), isFalse);
      expect(
        await File(
          '${evidenceDirectory.path}.pending/${source.localFileName}',
        ).exists(),
        isTrue,
      );
      final removed = await finance.getEvidence(evidence.id.value);
      expect(removed, isA<ApplicationSuccess<EvidenceItem?>>());
      expect((removed as ApplicationSuccess<EvidenceItem?>).value, isNull);

      final retryEvidence = await store.storePreservedStatement(
        source,
        pendingStatementId: 'statement-retryable',
        pendingOriginalFilename: original.path,
        pendingCreatedAt: createdAt,
        planned: evidence,
      );
      expect(retryEvidence?.id, evidence.id);
      final created = await finance.statementServices!.create(
        FinancialStatement(
          id: 'statement-retryable',
          evidenceId: evidence.id.value,
          status: StatementStatus.needsSource,
          originalFilename: original.path,
          createdAt: createdAt,
          updatedAt: createdAt,
        ),
        const [],
      );
      expect(created, isA<ApplicationSuccess<void>>());
      expect(
        await store.completePendingStatementCapture('statement-retryable'),
        isTrue,
      );
      expect(
        await database.database.query('financial_statements'),
        hasLength(1),
      );
      expect(await database.database.query('evidence_items'), hasLength(1));
    },
  );

  testWidgets('capture failures reset busy state so capture can be retried', (
    tester,
  ) async {
    await capture(tester, ocrRecognizer: const UnsupportedOcrRecognizer());
    expect(
      find.text(
        'Statement processing failed because of a technical OCR error.',
      ),
      findsOneWidget,
    );
    expect(
      find.byIcon(Icons.photo_library_outlined),
      findsOneWidget,
      reason: 'The capture action remains available after a failed attempt.',
    );
  });

  testWidgets('persisted OCR failures can be retried', (tester) async {
    final recognizer = _RetryingOcrRecognizer();
    await capture(tester, ocrRecognizer: recognizer);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    recognizer.fail = false;
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byType(ButlerlyLoadingState).evaluate().isEmpty) {
        break;
      }
    }
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    late List<FinancialStatement> statements;
    await tester.runAsync(() async {
      statements =
          (await finance.statementServices!.list()
                  as ApplicationSuccess<List<FinancialStatement>>)
              .value;
    });
    expect(statements, hasLength(1));
    expect(
      statements.single.extractionMessage,
      isNot('statementProcessingFailed'),
    );
    late List<Map<String, Object?>> evidenceItems;
    await tester.runAsync(() async {
      evidenceItems = await database.database.query('evidence_items');
    });
    expect(evidenceItems, hasLength(1));
  });

  testWidgets(
    'statement review and correction remain operable at narrow 2x text scale',
    (tester) async {
      await tester.runAsync(
        () => finance.saveUserPreference(
          UserPreference(
            locale: 'zh',
            baseCurrency: CurrencyCode('CAD'),
            timeZoneId: 'UTC',
          ),
        ),
      );
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const rawText = '2026-08-12 MERCHANT -123.45 USD';
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {
          'text': rawText,
          'observations': [
            {
              'text': rawText,
              'confidence': .9,
              'left': .1,
              'top': .3,
              'width': .8,
              'height': .03,
              'pageIndex': 0,
              'order': 0,
            },
          ],
        },
      );
      await capture(
        tester,
        viewport: const Size(320, 568),
        textScale: 2,
        locale: const Locale('zh', 'CN'),
        theme: AppTheme.darkFor(ButlerlyColorTheme.skyBlue),
      );
      await tester.runAsync(() async {
        await tester.tap(find.byType(ListTile).first);
      });
      final editButton = find.byIcon(Icons.edit_outlined);
      var reviewLoaded = false;
      for (var attempt = 0; attempt < 50; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
        if (editButton.evaluate().isNotEmpty) {
          reviewLoaded = true;
          break;
        }
      }
      expect(reviewLoaded, isTrue, reason: 'Statement review did not load.');
      await tester.scrollUntilVisible(
        editButton,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(editButton);
      for (
        var attempt = 0;
        attempt < 100 && find.text('更正提取的行').evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(find.text('更正提取的行'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (widget) => widget is TextField && widget.controller?.text == 'USD',
        ),
        findsOneWidget,
      );
      expect(find.text('保存更正'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(find.byType(Scrollable), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('保存更正'),
        240,
        scrollable: find.byType(Scrollable).last,
      );
      final saveButton = find.ancestor(
        of: find.text('保存更正'),
        matching: find.byType(FilledButton),
      );
      expect(tester.getRect(saveButton).height, greaterThanOrEqualTo(44));
      expect(tester.getRect(saveButton).bottom, lessThanOrEqualTo(568));
      expect(tester.takeException(), isNull);
    },
  );

  for (final entry in <(String, String, String)>[
    ('', 'No readable text was found in this image.', 'noText'),
    (
      'Welcome to your statement',
      'Text was recognized, but no transaction rows could be identified.',
      'textWithoutCandidates',
    ),
    (
      'technical',
      'Statement processing failed because of a technical OCR error.',
      'technicalOcrFailure',
    ),
  ]) {
    testWidgets('capture and review distinguish ${entry.$3}', (tester) async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'recognizeText');
        final localPath = (call.arguments as Map)['path'] as String;
        expect(localPath, startsWith(evidenceDirectory.path));
        expect(await File(localPath).readAsBytes(), originalBytes);
        if (entry.$1 == 'technical') {
          throw PlatformException(
            code: 'ocr_failed',
            details: {'stage': 'visionRecognition'},
          );
        }
        return {'text': entry.$1, 'observations': <Object>[]};
      });
      await capture(tester);
      expect(find.text(entry.$2), findsOneWidget);
      final diagnostics = find.byIcon(Icons.bug_report_outlined);
      if (diagnostics.evaluate().isNotEmpty) {
        await tester.tap(diagnostics);
        await tester.pumpAndSettle();
        expect(find.textContaining('Outcome: ${entry.$3}'), findsOneWidget);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.textContaining('Statement ·').last);
      var openedReview = false;
      for (var attempt = 0; attempt < 100; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
        if (find.text('Review statement import').evaluate().isNotEmpty) {
          openedReview = true;
          break;
        }
      }
      if (!openedReview) {
        fail('Statement review did not finish opening.');
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('statement-review-content')),
          matching: find.text(entry.$2),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'unreadable description remains Needs Review after capture and batch import',
    (tester) async {
      const rawText = '2026-08-12 ??? -123.45 USD';
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {
          'text': rawText,
          'observations': [
            {
              'text': rawText,
              'confidence': .9,
              'left': .1,
              'top': .3,
              'width': .8,
              'height': .03,
              'pageIndex': 0,
              'order': 0,
            },
          ],
        },
      );
      await capture(tester);
      await tester.runAsync(() async {
        expect(
          await finance.savePaymentSource(
            PaymentSource(
              id: PaymentSourceId('review-source'),
              name: 'Card',
              type: PaymentSourceType.card,
            ),
          ),
          isA<ApplicationSuccess<PaymentSource>>(),
        );
        final statement =
            (await finance.statementServices!.list()
                    as ApplicationSuccess<List<FinancialStatement>>)
                .value
                .single;
        final rows =
            (await finance.statementServices!.rows(statement.id)
                    as ApplicationSuccess<List<StatementRow>>)
                .value;
        expect(rows.single.description, isNull);
        final imported =
            (await finance.statementServices!.importBatch(
                      statement,
                      rows,
                      'review-source',
                    )
                    as ApplicationSuccess<StatementImportSummary>)
                .value;
        expect(imported.imported, 0);
        expect(imported.needsReview, 1);
        expect(rows.single.status, StatementRowStatus.unresolved);
        expect(rows.single.confidence, lessThanOrEqualTo(.5));
        await database.close();
        await database.initialize();
        await services.reset();
        configureDependencies(
          configuration: const AppConfiguration(),
          database: database,
          logger: AppLogger(),
        );
        finance = services<FinanceServices>();
        final transactionCount = await database.database.query('transactions');
        expect(transactionCount, isEmpty);
        final persistedRow = (await database.database.query(
          'statement_rows',
        )).single;
        expect(persistedRow['original_text'], rawText);
        expect(persistedRow['status'], StatementRowStatus.unresolved.name);
      });
    },
  );

  testWidgets(
    'unresolved OCR and original source survive capture and SQLite reload',
    (tester) async {
      const rawText = 'PRIVATE MERCHANT 18.25';
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {
          'text': rawText,
          'observations': [
            {
              'text': rawText,
              'confidence': .49,
              'left': .1,
              'top': .3,
              'width': .8,
              'height': .03,
              'pageIndex': 0,
              'order': 0,
            },
          ],
        },
      );
      await capture(tester);
      expect(
        find.text('Some transaction-like rows were found but need review.'),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        final statements =
            (await finance.statementServices!.list()
                    as ApplicationSuccess<List<FinancialStatement>>)
                .value;
        final statement = statements.single;
        final rows =
            (await finance.statementServices!.rows(statement.id)
                    as ApplicationSuccess<List<StatementRow>>)
                .value;
        expect(rows.single.status, StatementRowStatus.unresolved);
        expect(rows.single.transactionDate, isNull);
        expect(rows.single.amount, '18.25');
        expect(rows.single.originalText, rawText);
        expect(rows.single.currency, isNull);
        expect(rows.single.direction, isNull);
        final extraction =
            (await finance.getExtractionForEvidence(statement.evidenceId)
                    as ApplicationSuccess<Extraction?>)
                .value;
        expect(extraction?.values['rawText'], rawText);
        expect(statement.rawTextReference, statement.evidenceId);
        final preserved = await evidenceDirectory
            .list()
            .where((file) => file is File)
            .cast<File>()
            .single;
        expect(await preserved.readAsBytes(), originalBytes);
        expect(await original.readAsBytes(), originalBytes);

        await database.close();
        await database.initialize();
        final persistedRows = await database.database.query('statement_rows');
        expect(persistedRows.single['original_text'], rawText);
        expect(persistedRows.single['transaction_date'], isNull);
        expect(await database.database.query('extractions'), hasLength(1));
      });
    },
  );
}

final class _RetryingOcrRecognizer implements OcrRecognizer {
  bool fail = true;

  @override
  Future<OcrAvailability> availability() async => OcrAvailability.available;

  @override
  Future<OcrDocument> recognize(OcrRequest request) async {
    if (fail) {
      throw const OcrException(
        code: OcrFailureCode.technicalFailure,
        stage: 'test',
      );
    }
    const line = '2026-08-12 MERCHANT -123.45 USD';
    return const OcrDocument(
      pages: [
        OcrPage(
          index: 0,
          observations: [OcrObservation(text: line, confidence: .9, order: 0)],
        ),
      ],
      diagnostics: OcrDiagnostics(
        sourceKind: OcrSourceKind.image,
        sourceOpened: true,
        pageCount: 1,
        observationCount: 1,
        recognizedLineCount: 1,
        observationsWithBounds: 0,
      ),
      fullText: line,
    );
  }
}
