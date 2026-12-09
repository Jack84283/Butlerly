import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/features/foundation/presentation/transaction_record_list.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });
  testWidgets(
    'shared transaction rows use merchant title and matching amount size',
    (tester) async {
      final now = DateTime.utc(2026, 9, 15, 12);
      final transaction = TransactionDto(
        id: 'transaction-1',
        amount: '12.34',
        currency: 'USD',
        direction: 'expense',
        status: 'active',
        reviewState: 'clear',
        transactionDate: '2026-09-15',
        createdAt: now,
        updatedAt: now,
        description: 'Groceries for dinner',
        rawCounterparty: 'WHOLE FOODS #123',
        merchantId: 'merchant-1',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: TransactionRecordList(
              transactions: [transaction],
              masterData: const TransactionMasterData(
                merchantNames: {'merchant-1': 'Whole Foods'},
              ),
              onTap: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Whole Foods'), findsOneWidget);
      expect(find.text('Groceries for dinner'), findsNothing);

      final title = tester.widget<Text>(find.text('Whole Foods'));
      final amount = tester.widget<Text>(find.text('−12.34 USD'));
      expect(amount.style?.fontSize, title.style?.fontSize);
    },
  );

  testWidgets(
    'shared transaction rows fall back when merchant is unavailable',
    (tester) async {
      final now = DateTime.utc(2026, 9, 15, 12);
      final transaction = TransactionDto(
        id: 'transaction-2',
        amount: '8.50',
        currency: 'USD',
        direction: 'expense',
        status: 'active',
        reviewState: 'clear',
        transactionDate: '2026-09-15',
        createdAt: now,
        updatedAt: now,
        description: 'Coffee with client',
        rawCounterparty: 'CAFE RAW',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: TransactionRecordList(
              transactions: [transaction],
              onTap: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Coffee with client'), findsOneWidget);
      expect(find.text('CAFE RAW'), findsNothing);
    },
  );
  testWidgets(
    'collapsible month sections open newest month and defer older rows',
    (tester) async {
      final now = DateTime.utc(2026, 9, 15, 12);
      final september = TransactionDto(
        id: 'transaction-september',
        amount: '12.00',
        currency: 'USD',
        direction: 'expense',
        status: 'active',
        reviewState: 'clear',
        transactionDate: '2026-09-15',
        createdAt: now,
        updatedAt: now,
        description: 'September purchase',
      );
      final august = TransactionDto(
        id: 'transaction-august',
        amount: '8.00',
        currency: 'USD',
        direction: 'expense',
        status: 'active',
        reviewState: 'clear',
        transactionDate: '2026-08-20',
        createdAt: now,
        updatedAt: now,
        description: 'August purchase',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: SingleChildScrollView(
              child: TransactionRecordList(
                transactions: [september, august],
                groupByFinancialDate: true,
                collapsibleMonthSections: true,
                onTap: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('September 2026'), findsOneWidget);
      expect(find.text('August 2026'), findsOneWidget);
      expect(find.text('September purchase'), findsOneWidget);
      expect(find.text('August purchase'), findsNothing);
      for (final label in [r'$12.00', r'$8.00']) {
        final total = tester.widget<Text>(find.text(label));
        expect(
          total.style?.fontFeatures,
          ButlerlyTypography.financialAmountFeatures,
        );
      }

      await tester.tap(find.text('August 2026'));
      await tester.pumpAndSettle();

      expect(find.text('August purchase'), findsOneWidget);
    },
  );

  testWidgets(
    'month grouping uses the application financial date for undated rows',
    (tester) async {
      final transaction = TransactionDto(
        id: 'transaction-financial-date',
        amount: '8.00',
        currency: 'USD',
        direction: 'expense',
        status: 'active',
        reviewState: 'clear',
        occurredAt: DateTime.utc(2026, 10, 1, 0, 30),
        financialDate: DateTime.utc(2026, 9, 30),
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
        description: 'Timezone-bound purchase',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: TransactionRecordList(
              transactions: [transaction],
              groupByFinancialDate: true,
              onTap: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('September 2026'), findsOneWidget);
      expect(find.text('October 2026'), findsNothing);
      expect(find.text('Timezone-bound purchase'), findsOneWidget);
    },
  );

  testWidgets('canonical payment source label wins over a raw page override', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 9, 15, 12);
    final transaction = TransactionDto(
      id: 'transaction-card',
      amount: '42.00',
      currency: 'USD',
      direction: 'expense',
      status: 'active',
      reviewState: 'needsReview',
      transactionDate: '2026-09-15',
      createdAt: now,
      updatedAt: now,
      description: 'Dinner',
      paymentSourceId: 'card-1',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: TransactionRecordList(
            transactions: [transaction],
            masterData: const TransactionMasterData(
              paymentSourceNames: {'card-1': 'Travel card •••• 8421'},
            ),
            paymentSourceNames: const {'card-1': 'Travel card'},
            onTap: (_) {},
          ),
        ),
      ),
    );

    expect(find.textContaining('Travel card •••• 8421'), findsOneWidget);
    expect(find.text('Travel card'), findsNothing);
  });
}
