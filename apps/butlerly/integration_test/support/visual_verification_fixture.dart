import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import 'v1_integration_harness.dart';

const visualVerificationDate = '2026-01-15';
const visualVerificationPeriodStart = '2026-01-01';
const visualVerificationCurrentPeriodEnd = visualVerificationDate;
const visualVerificationPeriodEnd = '2026-01-31';
const visualVerificationExpectedSpending = '1634.17';
const visualVerificationExpectedIncome = '4200';
const visualVerificationExpectedNet = '2565.83';
const visualVerificationExpectedTransactionCount = '6';
const visualVerificationExpectedCurrentTransactionCount = '5';
const visualVerificationUncategorizedTransactionId =
    'visual.transaction.uncategorized';
const visualVerificationTransactionIds = <String>{
  'visual.transaction.payroll',
  'visual.transaction.rent',
  'visual.transaction.groceries',
  'visual.transaction.transit',
  visualVerificationUncategorizedTransactionId,
  'visual.transaction.refund',
};

Future<void> seedVisualVerificationData(V1IntegrationHarness harness) async {
  final categories = <Category>[
    Category(
      id: CategoryId('visual.category.income'),
      name: 'Synthetic income',
      origin: CategoryOrigin.user,
    ),
    Category(
      id: CategoryId('visual.category.housing'),
      name: 'Synthetic housing',
      origin: CategoryOrigin.user,
    ),
    Category(
      id: CategoryId('visual.category.food'),
      name: 'Synthetic food',
      origin: CategoryOrigin.user,
    ),
    Category(
      id: CategoryId('visual.category.transport'),
      name: 'Synthetic transportation',
      origin: CategoryOrigin.user,
    ),
  ];
  final merchants = <Merchant>[
    Merchant(
      id: MerchantId('visual.merchant.employer'),
      name: 'Synthetic Employer',
      defaultCategoryId: categories[0].id,
    ),
    Merchant(
      id: MerchantId('visual.merchant.landlord'),
      name: 'Synthetic Homes',
      defaultCategoryId: categories[1].id,
    ),
    Merchant(
      id: MerchantId('visual.merchant.market'),
      name: 'Synthetic Market',
      defaultCategoryId: categories[2].id,
    ),
    Merchant(
      id: MerchantId('visual.merchant.transit'),
      name: 'Synthetic Transit',
      defaultCategoryId: categories[3].id,
    ),
  ];
  final paymentSource = PaymentSource(
    id: PaymentSourceId('visual.payment-source.checking'),
    name: 'Synthetic checking',
    type: PaymentSourceType.account,
    displayIdentity: 'Synthetic checking • 4242',
    lastFour: '4242',
    currency: 'USD',
  );

  for (final category in categories) {
    _requireSuccess(
      await harness.finance.saveCategory(category),
      'save synthetic category ${category.id.value}',
    );
  }
  for (final merchant in merchants) {
    _requireSuccess(
      await harness.finance.saveMerchant(merchant),
      'save synthetic merchant ${merchant.id.value}',
    );
  }
  _requireSuccess(
    await harness.finance.savePaymentSource(paymentSource),
    'save synthetic payment source',
  );

  final transactions = <CreateTransactionCommand>[
    _transaction(
      id: 'visual.transaction.previous-payroll',
      date: '2025-12-03',
      description: 'Synthetic Employer previous payroll',
      amount: '4000.00',
      direction: TransactionDirection.income,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[0].id.value,
      categoryId: categories[0].id.value,
    ),
    _transaction(
      id: 'visual.transaction.previous-rent',
      date: '2025-12-05',
      description: 'Synthetic Homes previous rent',
      amount: '1400.00',
      direction: TransactionDirection.expense,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[1].id.value,
      categoryId: categories[1].id.value,
    ),
    _transaction(
      id: 'visual.transaction.previous-groceries',
      date: '2025-12-09',
      description: 'Synthetic Market previous groceries',
      amount: '100.00',
      direction: TransactionDirection.expense,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[2].id.value,
      categoryId: categories[2].id.value,
    ),
    _transaction(
      id: 'visual.transaction.previous-transit',
      date: '2025-12-12',
      description: 'Synthetic Transit previous pass',
      amount: '30.00',
      direction: TransactionDirection.expense,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[3].id.value,
      categoryId: categories[3].id.value,
    ),
    _transaction(
      id: 'visual.transaction.payroll',
      date: '2026-01-03',
      description: 'Synthetic Employer payroll',
      amount: '4200.00',
      direction: TransactionDirection.income,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[0].id.value,
      categoryId: categories[0].id.value,
    ),
    _transaction(
      id: 'visual.transaction.rent',
      date: '2026-01-05',
      description: 'Synthetic Homes monthly rent',
      amount: '1450.00',
      direction: TransactionDirection.expense,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[1].id.value,
      categoryId: categories[1].id.value,
    ),
    _transaction(
      id: 'visual.transaction.groceries',
      date: '2026-01-09',
      description: 'Synthetic Market groceries',
      amount: '128.42',
      direction: TransactionDirection.expense,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[2].id.value,
      categoryId: categories[2].id.value,
    ),
    _transaction(
      id: 'visual.transaction.transit',
      date: '2026-01-12',
      description: 'Synthetic Transit monthly pass',
      amount: '36.00',
      direction: TransactionDirection.expense,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[3].id.value,
      categoryId: categories[3].id.value,
    ),
    _transaction(
      id: 'visual.transaction.uncategorized',
      date: visualVerificationDate,
      description: 'Synthetic review purchase',
      amount: '19.75',
      direction: TransactionDirection.expense,
      paymentSourceId: paymentSource.id.value,
    ),
    _transaction(
      id: 'visual.transaction.refund',
      date: '2026-01-18',
      description: 'Synthetic Market refund',
      amount: '24.50',
      direction: TransactionDirection.refund,
      paymentSourceId: paymentSource.id.value,
      merchantId: merchants[2].id.value,
      categoryId: categories[2].id.value,
    ),
  ];

  for (final transaction in transactions) {
    _requireSuccess(
      await harness.finance.createTransaction(transaction),
      'create synthetic transaction ${transaction.id}',
    );
  }
  await harness.installBuiltInRules();
}

CreateTransactionCommand _transaction({
  required String id,
  required String date,
  required String description,
  required String amount,
  required TransactionDirection direction,
  required String paymentSourceId,
  String? merchantId,
  String? categoryId,
}) => CreateTransactionCommand(
  id: id,
  provenanceId: '$id.provenance',
  timing: const UnknownTransactionTime(UnknownTransactionTimeReason.unknown),
  money: money(amount, 'USD'),
  direction: direction,
  transactionDate: date,
  timeZoneId: 'UTC',
  description: description,
  rawCounterparty: description,
  sourceLanguage: 'en',
  paymentSourceId: paymentSourceId,
  merchantId: merchantId,
  categoryId: categoryId,
);

void _requireSuccess(ApplicationResult<Object?> result, String operation) {
  if (result is ApplicationSuccess<Object?>) return;
  throw StateError('Visual verification fixture failed to $operation.');
}
