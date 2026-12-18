import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import '../analysis/invalidation.dart';
import '../dto/transaction_dto.dart';
import '../result/application_result.dart';
import 'merchant_review_use_cases.dart';
import 'transaction_use_cases.dart';

final class PaymentTransactionCommand {
  const PaymentTransactionCommand({
    required this.id,
    required this.provenanceId,
    required this.money,
    required this.direction,
    required this.transactionDate,
    required this.originalRepresentation,
    required this.sourceId,
    this.description,
    this.paymentSourceId,
    this.externalReference,
    this.sourceType = TransactionSourceType.manual,
    this.provenanceSourceType = ProvenanceSourceType.userEntry,
  });

  final String id;
  final String provenanceId;
  final Money money;
  final TransactionDirection direction;
  final String transactionDate;
  final String originalRepresentation;
  final String sourceId;
  final String? description;
  final String? paymentSourceId;
  final String? externalReference;
  final TransactionSourceType sourceType;
  final ProvenanceSourceType provenanceSourceType;
}

final class CreatePaymentTransaction {
  const CreatePaymentTransaction(
    this.repository,
    this.clock, {
    this.merchants,
    this.paymentSources,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final ApplicationClock clock;
  final MerchantRepository? merchants;
  final PaymentSourceRepository? paymentSources;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    PaymentTransactionCommand command,
  ) => _runExclusive(
    () => runApplication('create payment transaction', () async {
      final now = clock.now();
      final transaction = Transaction(
        id: TransactionId(command.id),
        timing: const UnknownTransactionTime(
          UnknownTransactionTimeReason.unknown,
        ),
        money: command.money,
        direction: command.direction,
        sourceType: command.sourceType,
        transactionDate: command.transactionDate,
        description: command.description,
        rawCounterparty: command.description,
        paymentSourceId: command.paymentSourceId == null
            ? null
            : PaymentSourceId(command.paymentSourceId!),
        externalReference: command.externalReference,
        provenance: [
          Provenance(
            id: ProvenanceId(command.provenanceId),
            sourceType: command.provenanceSourceType,
            capturedAt: now,
            sourceId: command.sourceId,
            originalRepresentation: command.originalRepresentation,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      final resolved = await synchronizeMerchantReviewIssueBestEffort(
        transaction,
        now,
        merchantRepository: merchants,
        paymentSources: paymentSources,
      );
      await repository.save(resolved);
      return TransactionDto.fromDomain(resolved);
    }),
  );

  Future<ApplicationResult<T>> _runExclusive<T>(
    Future<ApplicationResult<T>> Function() operation,
  ) {
    final gate = consistencyGate;
    return gate == null ? operation() : gate.runExclusive(operation);
  }
}
