import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import '../analysis/invalidation.dart';
import '../dto/transaction_dto.dart';
import '../result/application_result.dart';
import 'transaction_use_cases.dart';
import 'classification_use_cases.dart';
import 'merchant_review_use_cases.dart';
import 'transaction_rule_use_cases.dart';

final class ReceiptTransactionCommand {
  const ReceiptTransactionCommand({
    required this.id,
    required this.provenanceId,
    required this.money,
    required this.transactionDate,
    required this.originalRepresentation,
    this.rawCounterparty,
    this.description,
    this.notes,
    this.merchantId,
    this.merchantExplicitlyCleared = false,
    this.merchantInferred = false,
    this.classificationInferred = false,
    this.categoryId,
    this.subcategoryId,
    this.paymentSourceId,
    this.tagIds = const [],
  });

  final String id;
  final String provenanceId;
  final Money money;
  final String transactionDate;
  final String originalRepresentation;
  final String? rawCounterparty;
  final String? description;
  final String? notes;
  final String? merchantId;
  final bool merchantExplicitlyCleared;
  final bool merchantInferred;
  final bool classificationInferred;
  final String? categoryId;
  final String? subcategoryId;
  final String? paymentSourceId;
  final List<String> tagIds;
}

final class CreateReceiptTransaction {
  const CreateReceiptTransaction(
    this.repository,
    this.clock, {
    this.classifier,
    this.applyRules,
    this.merchants,
    this.paymentSources,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final ApplicationClock clock;
  final ProposeTransactionClassification? classifier;
  final ApplyTransactionRules? applyRules;
  final MerchantRepository? merchants;
  final PaymentSourceRepository? paymentSources;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    ReceiptTransactionCommand command,
  ) {
    return _runExclusive(
      () => runApplication('create receipt transaction', () async {
        final existing = await repository.findById(TransactionId(command.id));
        if (existing != null) return TransactionDto.fromDomain(existing);
        final now = clock.now();
        final explicitMerchant =
            command.merchantExplicitlyCleared ||
            (!command.merchantInferred && command.merchantId != null);
        final initialMerchant =
            !command.merchantExplicitlyCleared && explicitMerchant
            ? MerchantId(command.merchantId!)
            : null;
        final inferCategory =
            command.classificationInferred || command.categoryId == null;
        Future<ClassificationProposal?> classify(
          MerchantId? merchantId,
          PaymentSourceId? source,
        ) async {
          if (classifier == null || command.merchantExplicitlyCleared) {
            return null;
          }
          final result = await classifier!.call(
            merchantId: merchantId,
            description: command.description ?? command.rawCounterparty,
            paymentSourceId: source,
            excludeTransactionId: TransactionId(command.id),
          );
          return result is ApplicationSuccess<ClassificationProposal>
              ? result.value
              : null;
        }

        final source = command.paymentSourceId == null
            ? null
            : PaymentSourceId(command.paymentSourceId!);
        var proposal = await classify(initialMerchant, source);
        final resolvedMerchantId = explicitMerchant
            ? initialMerchant
            : proposal?.merchantId;
        final transaction = Transaction(
          id: TransactionId(command.id),
          timing: const UnknownTransactionTime(
            UnknownTransactionTimeReason.unknown,
          ),
          money: command.money,
          direction: TransactionDirection.expense,
          sourceType: TransactionSourceType.evidenceCapture,
          transactionDate: command.transactionDate,
          rawCounterparty: command.rawCounterparty,
          description: command.description,
          notes: command.notes,
          merchantId: resolvedMerchantId,
          categoryId: inferCategory
              ? proposal?.categoryId
              : CategoryId(command.categoryId!),
          subcategoryId:
              !command.classificationInferred && command.subcategoryId != null
              ? CategoryId(command.subcategoryId!)
              : inferCategory
              ? proposal?.subcategoryId
              : null,
          paymentSourceId: source,
          tagIds: command.tagIds.map(TagId.new).toList(growable: false),
          provenance: [
            Provenance(
              id: ProvenanceId(command.provenanceId),
              sourceType: ProvenanceSourceType.scan,
              capturedAt: now,
              originalRepresentation: command.originalRepresentation,
            ),
          ],
          createdAt: now,
          updatedAt: now,
        );
        // Keep explicit receipt decisions above automatic rules. For inferred
        // choices a source-changing rule must re-resolve the merchant before
        // subsequent rules inspect it. Rule-assigned merchants and categories
        // are intentional assignments, not stale inference.
        var ruleMerchantAssigned = false;
        var ruleCategoryAssigned = false;
        final classified = applyRules == null
            ? transaction
            : await applyRules!(
                transaction,
                preserveMerchant: explicitMerchant,
                afterRule: (before, after, rule) async {
                  if (!explicitMerchant && rule.assignMerchantId != null) {
                    ruleMerchantAssigned = true;
                  }
                  if (rule.assignCategoryId != null ||
                      rule.assignSubcategoryId != null) {
                    ruleCategoryAssigned = true;
                  }
                  if (before.paymentSourceId == after.paymentSourceId &&
                      before.merchantId == after.merchantId) {
                    return after;
                  }
                  final fixedMerchant =
                      explicitMerchant || ruleMerchantAssigned;
                  proposal = await classify(
                    fixedMerchant ? after.merchantId : null,
                    after.paymentSourceId,
                  );
                  var updated = after;
                  if (!fixedMerchant) {
                    updated = updated.assignMerchant(proposal?.merchantId, now);
                  }
                  if (inferCategory && !ruleCategoryAssigned) {
                    updated = updated
                        .assignCategory(proposal?.categoryId, now)
                        .assignSubcategory(proposal?.subcategoryId, now);
                  }
                  return updated;
                },
              );
        final resolved = await synchronizeMerchantReviewIssueBestEffort(
          classified,
          now,
          merchantRepository: merchants,
          paymentSources: paymentSources,
        );
        await repository.save(resolved);
        final dto = TransactionDto.fromDomain(resolved);
        return TransactionDto(
          id: dto.id,
          amount: dto.amount,
          currency: dto.currency,
          direction: dto.direction,
          status: dto.status,
          reviewState: dto.reviewState,
          occurredAt: dto.occurredAt,
          transactionDate: dto.transactionDate,
          timeZoneId: dto.timeZoneId,
          createdAt: dto.createdAt,
          updatedAt: dto.updatedAt,
          description: dto.description,
          rawCounterparty: dto.rawCounterparty,
          sourceLanguage: dto.sourceLanguage,
          notes: dto.notes,
          externalReference: dto.externalReference,
          paymentSourceId: dto.paymentSourceId,
          merchantId: dto.merchantId,
          categoryId: dto.categoryId,
          subcategoryId: dto.subcategoryId,
          tagIds: dto.tagIds,
          provenance: dto.provenance,
          normalizedMoney: dto.normalizedMoney,
          classificationProposal: proposal,
        );
      }),
    );
  }

  Future<ApplicationResult<T>> _runExclusive<T>(
    Future<ApplicationResult<T>> Function() operation,
  ) {
    final gate = consistencyGate;
    return gate == null ? operation() : gate.runExclusive(operation);
  }
}
