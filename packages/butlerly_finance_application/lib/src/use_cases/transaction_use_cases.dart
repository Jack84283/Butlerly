import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import '../analysis/invalidation.dart';
import '../analysis/period_resolver.dart';
import '../commands/transaction_commands.dart';
import '../dto/review_item_dto.dart';
import '../dto/transaction_dto.dart';
import '../result/application_result.dart';
import 'classification_use_cases.dart';
import 'merchant_review_use_cases.dart';
import 'transaction_rule_use_cases.dart';

const evidenceCleanupRecoveryPrefix = 'Evidence cleanup requires recovery:';

abstract interface class ApplicationClock {
  DateTime now();
}

final class SystemApplicationClock implements ApplicationClock {
  const SystemApplicationClock();

  @override
  DateTime now() => DateTime.now().toUtc();
}

final class CreateTransaction {
  const CreateTransaction(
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
    CreateTransactionCommand command,
  ) => _runExclusive(
    consistencyGate,
    () => runApplication('create transaction', () async {
      final now = clock.now();
      final proposal = command.categoryId == null && classifier != null
          ? await classifier!.call(
              merchantId: command.merchantId == null
                  ? null
                  : MerchantId(command.merchantId!),
              description: command.description ?? command.rawCounterparty,
              paymentSourceId: _optional(
                command.paymentSourceId,
                PaymentSourceId.new,
              ),
              excludeTransactionId: TransactionId(command.id),
            )
          : null;
      final proposed = proposal is ApplicationSuccess<ClassificationProposal>
          ? proposal.value
          : null;
      final transaction = Transaction(
        id: TransactionId(command.id),
        timing: command.timing,
        money: command.money,
        direction: command.direction,
        sourceType: TransactionSourceType.manual,
        description: command.description,
        rawCounterparty: command.rawCounterparty,
        sourceLanguage: command.sourceLanguage,
        notes: command.notes,
        externalReference: command.externalReference,
        paymentSourceId: _optional(
          command.paymentSourceId,
          PaymentSourceId.new,
        ),
        merchantId: _optional(
          command.merchantId ?? proposed?.merchantId?.value,
          MerchantId.new,
        ),
        categoryId: _optional(
          command.categoryId ?? proposed?.categoryId?.value,
          CategoryId.new,
        ),
        subcategoryId: _optional(
          command.subcategoryId ?? proposed?.subcategoryId?.value,
          CategoryId.new,
        ),
        tagIds: command.tagIds.map(TagId.new).toList(growable: false),
        provenance: [
          Provenance(
            id: ProvenanceId(command.provenanceId),
            sourceType: ProvenanceSourceType.userEntry,
            capturedAt: now,
          ),
        ],
        createdAt: now,
        updatedAt: now,
        transactionDate: command.transactionDate,
        timeZoneId: command.timeZoneId,
      );
      final classified = applyRules == null
          ? transaction
          : await applyRules!(transaction);
      final resolved = await synchronizeMerchantReviewIssueBestEffort(
        classified,
        now,
        merchantRepository: merchants,
        paymentSources: paymentSources,
      );
      await repository.save(resolved);
      return TransactionDto.fromDomain(resolved);
    }),
  );
}

final class UpdateTransaction {
  const UpdateTransaction(
    this.repository,
    this.clock, {
    this.preferences,
    this.merchants,
    this.paymentSources,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final MerchantRepository? merchants;
  final PaymentSourceRepository? paymentSources;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    UpdateTransactionCommand command,
  ) => _runExclusive(
    consistencyGate,
    () => runApplication('update transaction', () async {
      final operation = 'update transaction';
      final financialTimeZone = await configuredFinancialTimeZone(preferences);
      final current = await repository.findById(TransactionId(command.id));
      if (current == null) {
        throw RepositoryException(RepositoryFailureCode.notFound, operation);
      }
      final updatedAt = clock.now();
      final updated = await synchronizeMerchantReviewIssueBestEffort(
        Transaction(
          id: current.id,
          timing: command.timing,
          money: command.money,
          direction: command.direction,
          sourceType: current.sourceType,
          status: current.status,
          description: command.description,
          rawCounterparty: command.rawCounterparty,
          sourceLanguage: command.sourceLanguage,
          notes: command.notes,
          externalReference:
              command.externalReference ?? current.externalReference,
          paymentSourceId: !command.replacePaymentSource
              ? current.paymentSourceId
              : _optional(command.paymentSourceId, PaymentSourceId.new),
          merchantId: !command.replaceMerchant
              ? current.merchantId
              : _optional(command.merchantId, MerchantId.new),
          categoryId: !command.replaceCategory
              ? current.categoryId
              : _optional(command.categoryId, CategoryId.new),
          subcategoryId: !command.replaceCategory
              ? current.subcategoryId
              : _optional(command.subcategoryId, CategoryId.new),
          tagIds: command.replaceTags
              ? command.tagIds?.map(TagId.new).toList(growable: false) ??
                    const []
              : current.tagIds,
          provenance: current.provenance,
          reviewIssues: current.reviewIssues,
          normalizedMoney: command.money == current.money
              ? current.normalizedMoney
              : const [],
          createdAt: current.createdAt,
          updatedAt: updatedAt,
          transactionDate: command.transactionDate ?? current.transactionDate,
          timeZoneId: command.timeZoneId ?? current.timeZoneId,
        ),
        updatedAt,
        merchantRepository: merchants,
        paymentSources: paymentSources,
      );
      await repository.save(updated);
      return TransactionDto.fromDomain(
        updated,
        financialDate: _financialDateFor(updated, financialTimeZone.id),
      );
    }),
  );
}

final class ImportTransaction {
  const ImportTransaction(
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
    ImportTransactionCommand command,
  ) => _runExclusive(
    consistencyGate,
    () => runApplication('import transaction', () async {
      if (await repository.findById(TransactionId(command.id)) != null) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'import duplicate transaction',
        );
      }
      final date = DateTime.tryParse(command.transactionDate);
      if (date == null ||
          command.transactionDate.length != 10 ||
          date.toIso8601String().substring(0, 10) != command.transactionDate) {
        throw const DomainValidationException(
          code: DomainErrorCode.invalidTimestamp,
          field: 'transactionDate',
          message: 'Imported business dates must use YYYY-MM-DD.',
        );
      }
      final now = clock.now();
      final proposal = classifier == null
          ? null
          : await classifier!.call(
              description: command.description ?? command.rawCounterparty,
              paymentSourceId: _optional(
                command.paymentSourceId,
                PaymentSourceId.new,
              ),
              excludeTransactionId: TransactionId(command.id),
            );
      final proposed = proposal is ApplicationSuccess<ClassificationProposal>
          ? proposal.value
          : null;
      final transaction = Transaction(
        id: TransactionId(command.id),
        timing: command.occurredAtUtc == null
            ? const UnknownTransactionTime(UnknownTransactionTimeReason.unknown)
            : KnownTransactionTime(command.occurredAtUtc!),
        money: command.money,
        direction: command.direction,
        sourceType: TransactionSourceType.import,
        description: command.description,
        rawCounterparty: command.rawCounterparty,
        sourceLanguage: command.sourceLanguage,
        notes: command.notes,
        externalReference: command.externalReference,
        paymentSourceId: _optional(
          command.paymentSourceId,
          PaymentSourceId.new,
        ),
        merchantId: proposed?.merchantId,
        categoryId: proposed?.categoryId,
        subcategoryId: proposed?.subcategoryId,
        provenance: [
          Provenance(
            id: ProvenanceId(command.provenanceId),
            sourceType: ProvenanceSourceType.import,
            capturedAt: now,
            sourceId: command.sourceId,
            originalRepresentation: command.originalRepresentation,
            sourceLanguage: command.sourceLanguage,
          ),
        ],
        createdAt: now,
        updatedAt: now,
        transactionDate: command.transactionDate,
        timeZoneId: command.timeZoneId,
      );
      final classified = applyRules == null
          ? transaction
          : await applyRules!(transaction);
      final resolved = await synchronizeMerchantReviewIssueBestEffort(
        classified,
        now,
        merchantRepository: merchants,
        paymentSources: paymentSources,
      );
      await repository.save(resolved);
      return TransactionDto.fromDomain(resolved);
    }),
  );
}

final class GetTransaction {
  const GetTransaction(
    this.repository, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    String id, {
    String? timeZoneId,
  }) => _runExclusive(
    () => runApplication('get transaction', () async {
      final financialTimeZone = timeZoneId == null
          ? await configuredFinancialTimeZone(preferences)
          : resolveFinancialTimeZone(timeZoneId);
      final value = await repository.findById(TransactionId(id));
      if (value == null) {
        throw RepositoryException(
          RepositoryFailureCode.notFound,
          'get transaction',
        );
      }
      return TransactionDto.fromDomain(
        value,
        financialDate: _financialDateFor(value, financialTimeZone.id),
      );
    }),
  );

  Future<ApplicationResult<T>> _runExclusive<T>(
    Future<ApplicationResult<T>> Function() operation,
  ) {
    final gate = consistencyGate;
    return gate == null ? operation() : gate.runExclusive(operation);
  }
}

final class ListTransactions {
  const ListTransactions(
    this.repository, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<List<TransactionDto>>> call(
    ListTransactionsQuery query,
  ) => _runExclusive(
    () => runApplication('list transactions', () async {
      if (query.from != null &&
          query.to != null &&
          query.from!.isAfter(query.to!)) {
        throw const DomainValidationException(
          code: DomainErrorCode.invalidRange,
          field: 'dateRange',
          message: 'The start of a date range cannot follow its end.',
        );
      }
      final financialTimeZone = query.timeZoneId == null
          ? await configuredFinancialTimeZone(preferences)
          : resolveFinancialTimeZone(query.timeZoneId!);
      final occurredAtBounds = financialInstantRangeForCalendarDates(
        from: query.from,
        to: query.to,
        timeZoneId: financialTimeZone.id,
      );
      final values = await repository.query(
        TransactionRepositoryQuery(
          text: query.text,
          transactionIds: query.transactionIds?.map(TransactionId.new).toList(),
          from: query.from,
          to: query.to,
          occurredAtFrom: occurredAtBounds.start,
          occurredAtToExclusive: occurredAtBounds.endExclusive,
          categoryId: _optional(query.categoryId, CategoryId.new),
          paymentSourceId: _optional(
            query.paymentSourceId,
            PaymentSourceId.new,
          ),
          currency: query.currency,
          direction: query.direction,
          status: query.status,
          needsReview: query.needsReview,
          uncategorized: query.uncategorized,
          includeUndated: query.includeUndated,
        ),
      );
      return List.unmodifiable(
        values.map(
          (value) => TransactionDto.fromDomain(
            value,
            financialDate: _financialDateFor(value, financialTimeZone.id),
          ),
        ),
      );
    }),
  );

  Future<ApplicationResult<T>> _runExclusive<T>(
    Future<ApplicationResult<T>> Function() operation,
  ) {
    final gate = consistencyGate;
    return gate == null ? operation() : gate.runExclusive(operation);
  }
}

DateTime? _financialDateFor(Transaction value, String timeZoneId) =>
    transactionFinancialDate(value, timeZoneId);

final class ArchiveTransaction {
  const ArchiveTransaction(
    this.repository,
    this.clock, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(String id) => _mutate(
    repository,
    id,
    'archive transaction',
    (value) => value.archive(clock.now()),
    preferences: preferences,
    consistencyGate: consistencyGate,
  );
}

final class RestoreTransaction {
  const RestoreTransaction(
    this.repository,
    this.clock, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(String id) => _mutate(
    repository,
    id,
    'restore transaction',
    (value) => value.restore(clock.now()),
    preferences: preferences,
    consistencyGate: consistencyGate,
  );
}

final class DeleteTransactionPermanently {
  const DeleteTransactionPermanently(
    this.repository, {
    this.evidence,
    this.deleteEvidenceFile,
    this.finalizeDeletedEvidenceFile,
    this.withEvidenceMutationLock,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final EvidenceRepository? evidence;
  final Future<void> Function(EvidenceItem evidence)? deleteEvidenceFile;
  final Future<void> Function(EvidenceItem evidence)?
  finalizeDeletedEvidenceFile;
  final Future<T> Function<T>(Future<T> Function() action)?
  withEvidenceMutationLock;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<void>> call(String id) =>
      _runExclusive(consistencyGate, () {
        final lock = withEvidenceMutationLock;
        return lock == null ? _delete(id) : lock(() => _delete(id));
      });

  /// Deletes a transaction when the caller already owns both the analysis
  /// consistency gate and the evidence mutation lock.
  ///
  /// Receipt capture uses this for rollback after creating a transaction and
  /// before publishing its evidence. Re-entering either lock here would wait
  /// on the current operation forever.
  Future<ApplicationResult<void>> callWithinEvidenceMutation(String id) =>
      _delete(id);

  Future<ApplicationResult<void>> _delete(String id) async {
    final operation = 'delete transaction permanently';
    final existing = await _find(repository, id, operation);
    if (existing is ApplicationFailure<Transaction>) {
      return ApplicationFailure(existing.failure);
    }
    var attachedItems = const <EvidenceItem>[];
    if (evidence != null) {
      final listed = await runApplication<List<EvidenceItem>>(
        operation,
        () => evidence!.listForTransaction(TransactionId(id)),
      );
      if (listed is ApplicationFailure<List<EvidenceItem>>) {
        return ApplicationFailure(listed.failure);
      }
      attachedItems = (listed as ApplicationSuccess<List<EvidenceItem>>).value;
    }
    final result = await runApplication(
      operation,
      () => repository.removePermanently(TransactionId(id)),
    );
    if (result is ApplicationFailure<void>) return result;
    if (evidence case final ReferenceAwareEvidenceRepository referenceAware) {
      final cleanupResult = await runApplication<void>(operation, () async {
        final cleanupFailureIds = <String>[];
        for (final item in attachedItems) {
          try {
            final removed = await referenceAware.removeIfUnreferenced(
              item.id,
              beforeRemove: deleteEvidenceFile == null
                  ? null
                  : () async {
                      try {
                        await deleteEvidenceFile!(item);
                        return true;
                      } on Object {
                        // Keep the metadata when the binary cannot be
                        // removed so a later recovery pass still has an
                        // ownership record.
                        return false;
                      }
                    },
            );
            if (removed) {
              try {
                await finalizeDeletedEvidenceFile?.call(item);
              } on Object {
                cleanupFailureIds.add(item.id.value);
              }
            } else if (!await referenceAware.hasReferences(item.id)) {
              cleanupFailureIds.add(item.id.value);
            }
          } on Object {
            // The transaction row is already committed. Normalize every
            // later evidence failure into the recoverable cleanup result so
            // the UI closes the deleted view and exposes retry/recovery.
            cleanupFailureIds.add(item.id.value);
          }
        }
        if (cleanupFailureIds.isNotEmpty) {
          throw RepositoryException(
            RepositoryFailureCode.unavailable,
            operation,
            detail:
                '$evidenceCleanupRecoveryPrefix${cleanupFailureIds.join(',')}',
          );
        }
      });
      if (cleanupResult is ApplicationFailure<void>) return cleanupResult;
    }
    return result;
  }
}

final class AssignMerchant {
  const AssignMerchant(
    this.repository,
    this.merchants,
    this.clock, {
    this.preferences,
    this.paymentSources,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final MerchantRepository merchants;
  final PaymentSourceRepository? paymentSources;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    String transactionId,
    String? merchantId,
  ) async {
    return _runExclusive(
      consistencyGate,
      () => runApplication('assign merchant', () async {
        if (merchantId != null &&
            await merchants.findById(MerchantId(merchantId)) == null) {
          throw const RepositoryException(
            RepositoryFailureCode.notFound,
            'assign merchant',
          );
        }
        final financialTimeZone = await configuredFinancialTimeZone(
          preferences,
        );
        final existing = await repository.findById(
          TransactionId(transactionId),
        );
        if (existing == null) {
          throw const RepositoryException(
            RepositoryFailureCode.notFound,
            'assign merchant',
          );
        }
        final now = clock.now();
        final updated = await synchronizeMerchantReviewIssueBestEffort(
          existing.assignMerchant(
            merchantId == null ? null : MerchantId(merchantId),
            now,
          ),
          now,
          merchantRepository: merchants,
          paymentSources: paymentSources,
        );
        await repository.save(updated);
        return TransactionDto.fromDomain(
          updated,
          financialDate: _financialDateFor(updated, financialTimeZone.id),
        );
      }),
    );
  }
}

final class AssignCategory {
  const AssignCategory(
    this.repository,
    this.categories,
    this.clock, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final CategoryRepository categories;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    String transactionId,
    String? categoryId,
  ) => _runExclusive(consistencyGate, () async {
    if (categoryId != null &&
        await categories.findById(CategoryId(categoryId)) == null) {
      return notFound('assign category');
    }
    return _mutate(
      repository,
      transactionId,
      'assign category',
      (value) => value.assignCategory(
        categoryId == null ? null : CategoryId(categoryId),
        clock.now(),
      ),
      preferences: preferences,
      consistencyGate: consistencyGate,
    );
  });
}

final class AssignPaymentSource {
  const AssignPaymentSource(
    this.repository,
    this.sources,
    this.clock, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final PaymentSourceRepository sources;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    String transactionId,
    String? paymentSourceId,
  ) => _runExclusive(consistencyGate, () async {
    if (paymentSourceId != null &&
        await sources.findById(PaymentSourceId(paymentSourceId)) == null) {
      return notFound('assign payment source');
    }
    return _mutate(
      repository,
      transactionId,
      'assign payment source',
      (value) => value.assignPaymentSource(
        paymentSourceId == null ? null : PaymentSourceId(paymentSourceId),
        clock.now(),
      ),
      preferences: preferences,
      consistencyGate: consistencyGate,
    );
  });
}

final class AddTag {
  const AddTag(
    this.repository,
    this.tags,
    this.clock, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final TagRepository tags;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    String transactionId,
    String tagId,
  ) => _runExclusive(consistencyGate, () async {
    if (await tags.findById(TagId(tagId)) == null) {
      return notFound('add tag');
    }
    return _mutate(
      repository,
      transactionId,
      'add tag',
      (value) => value.addTag(TagId(tagId), clock.now()),
      preferences: preferences,
      consistencyGate: consistencyGate,
    );
  });
}

final class RemoveTag {
  const RemoveTag(
    this.repository,
    this.clock, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    String transactionId,
    String tagId,
  ) => _mutate(
    repository,
    transactionId,
    'remove tag',
    (value) => value.removeTag(TagId(tagId), clock.now()),
    preferences: preferences,
    consistencyGate: consistencyGate,
  );
}

final class ListReviewItems {
  const ListReviewItems(this.repository, {this.consistencyGate});

  final TransactionRepository repository;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<List<ReviewItemDto>>> call([
    ListReviewItemsQuery query = const ListReviewItemsQuery(),
  ]) => _runExclusive(
    () => runApplication('list review items', () async {
      final scope = query.scope;
      if (scope.isInvalid || (scope.isScoped && scope.period == null)) {
        throw const DomainValidationException(
          code: DomainErrorCode.invalidState,
          field: 'period',
          message: 'Review period is invalid.',
        );
      }
      final period = scope.period;
      final List<Transaction> transactions;
      if (period == null && repository is ReviewTransactionRepository) {
        transactions = await (repository as ReviewTransactionRepository)
            .queryTransactionsForReview();
      } else {
        final from = period == null
            ? null
            : parseFinancialDateOnly(period.startDate);
        final to = period == null
            ? null
            : parseFinancialDateOnly(period.endDate);
        if (from != null && to != null && from.isAfter(to)) {
          throw const DomainValidationException(
            code: DomainErrorCode.invalidRange,
            field: 'period',
            message: 'Review period start cannot follow its end.',
          );
        }
        final occurredAtBounds = period == null
            ? const FinancialInstantRange()
            : financialInstantRangeForCalendarDates(
                from: from,
                to: to,
                timeZoneId: period.timeZoneId,
              );
        transactions = await repository.query(
          TransactionRepositoryQuery(
            from: from,
            to: to,
            occurredAtFrom: occurredAtBounds.start,
            occurredAtToExclusive: occurredAtBounds.endExclusive,
            needsReview: true,
            status: TransactionStatus.active,
          ),
        );
      }
      return List.unmodifiable(
        transactions.expand(
          (transaction) => transaction.reviewIssues
              .where(
                (issue) =>
                    issue.status == ReviewIssueStatus.active &&
                    (query.reason == null || issue.reason == query.reason),
              )
              .map((issue) => ReviewItemDto.fromDomain(transaction, issue)),
        ),
      );
    }),
  );

  Future<ApplicationResult<T>> _runExclusive<T>(
    Future<ApplicationResult<T>> Function() operation,
  ) {
    final gate = consistencyGate;
    return gate == null ? operation() : gate.runExclusive(operation);
  }
}

final class ResolveReviewIssue {
  const ResolveReviewIssue(
    this.repository,
    this.clock, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    String transactionId,
    String issueId,
  ) => _mutate(
    repository,
    transactionId,
    'resolve review issue',
    (value) => value.resolveReviewIssue(ReviewIssueId(issueId), clock.now()),
    preferences: preferences,
    consistencyGate: consistencyGate,
  );
}

final class DismissReviewIssue {
  const DismissReviewIssue(
    this.repository,
    this.clock, {
    this.preferences,
    this.consistencyGate,
  });

  final TransactionRepository repository;
  final ApplicationClock clock;
  final UserPreferenceRepository? preferences;
  final AnalysisConsistencyGate? consistencyGate;

  Future<ApplicationResult<TransactionDto>> call(
    String transactionId,
    String issueId,
  ) => _mutate(
    repository,
    transactionId,
    'dismiss review issue',
    (value) => value.dismissReviewIssue(ReviewIssueId(issueId), clock.now()),
    preferences: preferences,
    consistencyGate: consistencyGate,
  );
}

final class AttachEvidence {
  const AttachEvidence(this.transactions, this.evidence);

  final TransactionRepository transactions;
  final EvidenceRepository evidence;

  Future<ApplicationResult<void>> call({
    required String linkId,
    required String transactionId,
    required String evidenceId,
    required DateTime createdAt,
  }) async {
    const operation = 'attach evidence';
    if (await transactions.findById(TransactionId(transactionId)) == null ||
        await evidence.findById(EvidenceId(evidenceId)) == null) {
      return notFound(operation);
    }
    return runApplication(
      operation,
      () => evidence.link(
        AttachmentLink(
          id: AttachmentLinkId(linkId),
          transactionId: TransactionId(transactionId),
          evidenceId: EvidenceId(evidenceId),
          createdAt: createdAt,
        ),
      ),
    );
  }
}

final class ListEvidenceForTransaction {
  const ListEvidenceForTransaction(this.evidence);

  final EvidenceRepository evidence;

  Future<ApplicationResult<List<EvidenceItem>>> call(String transactionId) =>
      runApplication('list transaction evidence', () async {
        return List.unmodifiable(
          await evidence.listForTransaction(TransactionId(transactionId)),
        );
      });
}

Future<ApplicationResult<TransactionDto>> _mutate(
  TransactionRepository repository,
  String id,
  String operation,
  Transaction Function(Transaction) change, {
  UserPreferenceRepository? preferences,
  AnalysisConsistencyGate? consistencyGate,
}) => _runExclusive(
  consistencyGate,
  () => runApplication(operation, () async {
    final financialTimeZone = await configuredFinancialTimeZone(preferences);
    final existing = await repository.findById(TransactionId(id));
    if (existing == null) {
      throw RepositoryException(RepositoryFailureCode.notFound, operation);
    }
    final updated = change(existing);
    await repository.save(updated);
    return TransactionDto.fromDomain(
      updated,
      financialDate: _financialDateFor(updated, financialTimeZone.id),
    );
  }),
);

Future<ApplicationResult<T>> _runExclusive<T>(
  AnalysisConsistencyGate? consistencyGate,
  Future<ApplicationResult<T>> Function() operation,
) {
  final gate = consistencyGate;
  return gate == null ? operation() : gate.runExclusive(operation);
}

Future<ApplicationResult<Transaction>> _find(
  TransactionRepository repository,
  String id,
  String operation,
) => runApplication(operation, () async {
  final value = await repository.findById(TransactionId(id));
  if (value == null) {
    throw RepositoryException(RepositoryFailureCode.notFound, operation);
  }
  return value;
});

T? _optional<T>(String? value, T Function(String) create) {
  if (value == null) return null;
  return create(value);
}
