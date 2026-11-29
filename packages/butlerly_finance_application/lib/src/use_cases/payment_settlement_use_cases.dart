import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import '../dto/payment_settlement_dto.dart';
import '../dto/transaction_dto.dart';
import '../analysis/period_resolver.dart';
import '../result/application_result.dart';
import 'transaction_use_cases.dart';

final class SavePaymentSettlement {
  const SavePaymentSettlement(
    this.settlements,
    this.paymentSources,
    this.clock,
  );

  final PaymentSettlementRepository settlements;
  final PaymentSourceRepository paymentSources;
  final ApplicationClock clock;

  Future<ApplicationResult<PaymentSettlementDto>> call({
    required String id,
    required String paymentSourceId,
    String? fundingPaymentSourceId,
    bool clearFundingPaymentSource = false,
    required Money payment,
    required String paymentDate,
    required String periodStart,
    required String periodEnd,
    PaymentSettlementStatus status = PaymentSettlementStatus.open,
    Money? statementBalance,
    String? description,
    String? externalReference,
  }) => runApplication('save payment settlement', () async {
    final source = PaymentSourceId(paymentSourceId);
    final settlementId = PaymentSettlementId(id);
    final existing = await settlements.findById(settlementId);
    if (existing == null) {
      final paymentSource = await paymentSources.findById(source);
      if (paymentSource == null) {
        throw const RepositoryException(
          RepositoryFailureCode.notFound,
          'save payment settlement payment source',
        );
      }
      if (paymentSource.type != PaymentSourceType.card ||
          paymentSource.status != PaymentSourceStatus.active) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'new settlement requires an active credit card',
        );
      }
    } else if (existing.paymentSourceId != source) {
      throw const RepositoryException(
        RepositoryFailureCode.constraint,
        'cannot change an existing settlement payment source',
      );
    }
    if (statementBalance != null &&
        statementBalance.currency != payment.currency) {
      throw const RepositoryException(
        RepositoryFailureCode.constraint,
        'save payment settlement statement balance currency',
      );
    }

    final funding = fundingPaymentSourceId != null
        ? PaymentSourceId(fundingPaymentSourceId)
        : clearFundingPaymentSource
        ? null
        : existing?.fundingPaymentSourceId;
    final fundingSource = funding == null
        ? null
        : await paymentSources.findById(funding);
    if (fundingPaymentSourceId != null && fundingSource == null) {
      throw const RepositoryException(
        RepositoryFailureCode.notFound,
        'save payment settlement funding source',
      );
    }
    if (funding != null && fundingSource?.type != PaymentSourceType.account) {
      throw const RepositoryException(
        RepositoryFailureCode.constraint,
        'payment settlement funding source must be a bank account',
      );
    }
    final paymentFactsChanged =
        existing != null &&
        (existing.payment.amount != payment.amount ||
            existing.payment.currency != payment.currency ||
            existing.paymentDate != paymentDate);
    final effectiveStatus =
        existing?.status == PaymentSettlementStatus.reconciled &&
            paymentFactsChanged
        ? PaymentSettlementStatus.needsReview
        : status;
    final now = clock.now();
    final value = PaymentSettlement(
      id: settlementId,
      paymentSourceId: source,
      fundingPaymentSourceId: funding,
      payment: payment,
      paymentDate: paymentDate,
      periodStart: periodStart,
      periodEnd: periodEnd,
      statementBalance: statementBalance,
      status: effectiveStatus,
      description: description,
      externalReference: externalReference,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    await settlements.save(value);
    return PaymentSettlementDto.fromDomain(value);
  });
}

final class ListPaymentSettlements {
  const ListPaymentSettlements(this.repository);

  final PaymentSettlementRepository repository;

  Future<ApplicationResult<List<PaymentSettlementDto>>> call() =>
      runApplication('list payment settlements', () async {
        final values = await repository.listAll();
        return List.unmodifiable(values.map(PaymentSettlementDto.fromDomain));
      });
}

final class GetPaymentSettlementDetail {
  const GetPaymentSettlementDetail(this.repository, {this.preferences});

  final PaymentSettlementRepository repository;
  final UserPreferenceRepository? preferences;

  Future<ApplicationResult<PaymentSettlementDetailDto>> call(String id) =>
      runApplication('get payment settlement detail', () async {
        final settlement = await repository.findById(PaymentSettlementId(id));
        if (settlement == null) {
          throw const RepositoryException(
            RepositoryFailureCode.notFound,
            'get payment settlement detail',
          );
        }
        final timeZone = await configuredFinancialTimeZone(preferences);
        final matchedBounds = financialInstantRangeForCalendarDates(
          from: DateTime.parse(settlement.periodStart),
          to: DateTime.parse(settlement.periodEnd),
          timeZoneId: timeZone.id,
        );
        final matched = await repository.listTransactions(
          settlement,
          occurredAtFrom: matchedBounds.start,
          occurredAtToExclusive: matchedBounds.endExclusive,
        );
        return PaymentSettlementDetailDto(
          settlement: PaymentSettlementDto.fromDomain(settlement),
          transactions: List.unmodifiable(
            matched.map(
              (transaction) => TransactionDto.fromDomain(
                transaction,
                financialDate: transactionFinancialDate(
                  transaction,
                  timeZone.id,
                ),
              ),
            ),
          ),
        );
      });
}

final class SetPaymentSettlementStatus {
  const SetPaymentSettlementStatus(this.repository, this.clock);

  final PaymentSettlementRepository repository;
  final ApplicationClock clock;

  Future<ApplicationResult<PaymentSettlementDto>> call(
    String id,
    PaymentSettlementStatus status,
  ) => runApplication('set payment settlement status', () async {
    final settlementId = PaymentSettlementId(id);
    final current = await repository.findById(settlementId);
    if (current == null) {
      throw const RepositoryException(
        RepositoryFailureCode.notFound,
        'set payment settlement status',
      );
    }
    final updated = PaymentSettlement(
      id: current.id,
      paymentSourceId: current.paymentSourceId,
      fundingPaymentSourceId: current.fundingPaymentSourceId,
      payment: current.payment,
      paymentDate: current.paymentDate,
      periodStart: current.periodStart,
      periodEnd: current.periodEnd,
      statementBalance: current.statementBalance,
      status: status,
      description: current.description,
      externalReference: current.externalReference,
      createdAt: current.createdAt,
      updatedAt: clock.now(),
    );
    await repository.save(updated);
    return PaymentSettlementDto.fromDomain(updated);
  });
}

final class DeletePaymentSettlement {
  const DeletePaymentSettlement(this.repository);

  final PaymentSettlementRepository repository;

  Future<ApplicationResult<void>> call(String id) =>
      runApplication('delete payment settlement', () async {
        final settlementId = PaymentSettlementId(id);
        if (await repository.findById(settlementId) == null) {
          throw const RepositoryException(
            RepositoryFailureCode.notFound,
            'delete payment settlement',
          );
        }
        await repository.remove(settlementId);
      });
}
