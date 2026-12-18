import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import '../analysis/canonical_transactions.dart';
import '../analysis/invalidation.dart';
import '../dto/transaction_dto.dart';
import '../dto/payment_settlement_dto.dart';
import '../result/application_result.dart';
import 'classification_use_cases.dart';
import 'duplicate_transaction_use_cases.dart';
import 'merchant_review_use_cases.dart';
import 'payment_settlement_use_cases.dart';
import 'reconciliation_policy.dart';
import 'reconciliation_use_cases.dart';
import 'statement_intake_policy.dart';
import 'transaction_use_cases.dart';
import 'transaction_rule_use_cases.dart';

const statementSourceFingerprintPrefix = 'statement-sha256:';

final class StatementImportSummary {
  const StatementImportSummary({
    required this.imported,
    this.linked = 0,
    required this.needsReview,
    required this.possibleDuplicates,
    required this.failed,
  });
  final int imported;
  final int linked;
  final int needsReview;
  final int possibleDuplicates;
  final int failed;
}

final class StatementReviewException {
  const StatementReviewException({
    required this.statementId,
    required this.rowId,
    required this.description,
    required this.originalText,
    required this.reason,
  });

  final String statementId;
  final String rowId;
  final String? description;
  final String originalText;
  final String? reason;
}

final class StatementImportAssessment {
  const StatementImportAssessment({
    required this.candidateCount,
    required this.aggregateAmount,
    required this.currency,
    required this.lowConfidenceCount,
    required this.possibleDuplicateCount,
    required this.duplicateCheckUnavailableCount,
    required this.invalidCount,
  });
  final int candidateCount;
  final String? aggregateAmount;
  final String? currency;
  final int lowConfidenceCount;
  final int possibleDuplicateCount;
  final int duplicateCheckUnavailableCount;
  final int invalidCount;
}

enum StatementMatchStatus { matched, notMatched, needsReview }

typedef StatementMatchAssessment = ({
  StatementMatchStatus status,
  TransactionDto? transaction,
  String? reviewReason,
});

typedef _StatementCandidateContext = ({
  CanonicalTransactionSelection selection,
  List<Transaction> suppressedReceipts,
  Map<String, Transaction> linkedPayments,
});

final class _PreparedStatementTransaction {
  const _PreparedStatementTransaction({required this.value, this.proposal});

  final Transaction value;
  final ClassificationProposal? proposal;
}

final class StatementServices {
  const StatementServices(
    this.statements,
    this.transactions,
    this.workflow,
    this.clock, {
    this.evidence,
    this.reconciliationLinks,
    this.reconciliationCandidates,
    this.applyRules,
    this.merchants,
    this.merchantAliases,
    this.merchantPatterns,
    this.invalidateAnalysis,
    this.consistencyGate,
    required this.duplicateGroups,
    required this.duplicateChecker,
    this.classifier,
    this.paymentSettlements,
    this.paymentSources,
    this.intakePolicy = const StatementIntakePolicy(),
  });
  final StatementIntakePolicy intakePolicy;
  final StatementRepository statements;
  final TransactionRepository transactions;
  final StatementWorkflowRepository workflow;
  final ApplicationClock clock;
  final EvidenceRepository? evidence;
  final ReconciliationLinkRepository? reconciliationLinks;
  final ReconciliationCandidateRepository? reconciliationCandidates;
  final ApplyTransactionRules? applyRules;
  final MerchantRepository? merchants;
  final MerchantAliasRepository? merchantAliases;
  final MerchantNormalizationPatternRepository? merchantPatterns;
  final InvalidateAnalysis? invalidateAnalysis;
  final AnalysisConsistencyGate? consistencyGate;
  final DuplicateCandidateGroupRepository duplicateGroups;
  final DuplicateTransactionChecker duplicateChecker;
  final ProposeTransactionClassification? classifier;
  final PaymentSettlementRepository? paymentSettlements;
  final PaymentSourceRepository? paymentSources;

  Future<ApplicationResult<List<PaymentSettlementDto>>> matchingSettlements(
    StatementRow row,
    String receivingCardId,
  ) => runApplication(
    'find statement payment settlements',
    () async => (await _matchingSettlements(
      row,
      receivingCardId,
    )).map(PaymentSettlementDto.fromDomain).toList(growable: false),
  );

  Future<ApplicationResult<bool>> hasOccupiedMatchingSettlement(
    StatementRow row,
    String receivingCardId,
  ) => runApplication('check occupied statement payment matches', () async {
    final matches = await _matchingSettlements(row, receivingCardId);
    if (matches.isNotEmpty) return false;
    return (await _matchingSettlements(
      row,
      receivingCardId,
      includeOccupied: true,
    )).isNotEmpty;
  });

  Future<List<PaymentSettlement>> _matchingSettlements(
    StatementRow row,
    String receivingCardId, {
    bool includeOccupied = false,
  }) async {
    final date = row.effectiveDate;
    if (date == null ||
        row.amount == null ||
        row.currency == null ||
        row.kind != StatementRowKind.payment ||
        paymentSettlements == null) {
      return [];
    }
    final money = Money(
      amount: DecimalValue.parse(row.amount!),
      currency: CurrencyCode(row.currency!),
    );
    final statement = await statements.findStatement(row.statementId);
    final sourceId = statement?.paymentSourceId;
    final source = sourceId == null || paymentSources == null
        ? null
        : await paymentSources!.findById(PaymentSourceId(sourceId));
    final expectedFunding = source?.type == PaymentSourceType.card
        ? null
        : source?.id;
    final occupiedBySource = <String, Set<String>>{};
    for (final value in await statements.listStatements(
      includeArchived: true,
    )) {
      final paymentSourceId = value.paymentSourceId;
      if (paymentSourceId == null) continue;
      final references = (await statements.listRows(value.id))
          .where(
            (candidate) =>
                candidate.id != row.id &&
                candidate.status == StatementRowStatus.settled &&
                candidate.sourceReferenceId != null,
          )
          .map((candidate) => candidate.sourceReferenceId!);
      occupiedBySource
          .putIfAbsent(paymentSourceId, () => <String>{})
          .addAll(references);
    }
    final financialDate = DateTime.utc(date.year, date.month, date.day);
    return (await paymentSettlements!.listAll())
        .where(
          (value) =>
              (includeOccupied ||
                  !(occupiedBySource[sourceId]?.contains(
                        'payment-settlement:${value.id.value}',
                      ) ??
                      false)) &&
              value.paymentSourceId.value == receivingCardId &&
              value.payment.amount.abs() == money.amount.abs() &&
              value.payment.currency == money.currency &&
              (expectedFunding == null ||
                  value.fundingPaymentSourceId == null ||
                  value.fundingPaymentSourceId == expectedFunding) &&
              DateTime.parse(
                    '${value.paymentDate}T00:00:00Z',
                  ).difference(financialDate).inDays.abs() <=
                  3,
        )
        .toList(growable: false);
  }

  /// The covered period must be confirmed separately from the capture period.
  Future<ApplicationResult<void>> settlePayment({
    required String statementId,
    required String rowId,
    required String statementSourceId,
    required String receivingCardId,
    String? fundingSourceId,
    String? existingSettlementId,
    bool confirmDistinctPayment = false,
    String? periodStart,
    String? periodEnd,
  }) => _runExclusive(
    () => runApplication('settle statement payment', () async {
      final stored = await statements.findStatement(statementId);
      final row = (await statements.listRows(
        statementId,
      )).where((value) => value.id == rowId).firstOrNull;
      final sources = paymentSources;
      final settlements = paymentSettlements;
      if (stored == null ||
          row == null ||
          sources == null ||
          settlements == null ||
          row.kind != StatementRowKind.payment ||
          row.status == StatementRowStatus.skipped ||
          stored.paymentSourceId != statementSourceId ||
          row.amount == null ||
          row.currency == null ||
          row.effectiveDate == null) {
        _invalidSettlement(
          'The statement payment requires verified payment facts.',
        );
      }
      if (row.status == StatementRowStatus.settled) return;
      final source = await sources.findById(PaymentSourceId(statementSourceId));
      final receiving = await sources.findById(
        PaymentSourceId(receivingCardId),
      );
      if (source == null ||
          receiving == null ||
          receiving.type != PaymentSourceType.card ||
          (source.type == PaymentSourceType.card &&
              source.id != receiving.id) ||
          (source.type == PaymentSourceType.account &&
              fundingSourceId != statementSourceId)) {
        _invalidSettlement('The selected sources do not match the statement.');
      }
      if (source.type != PaymentSourceType.card &&
          source.type != PaymentSourceType.account) {
        _invalidSettlement(
          'A statement payment must come from a card or bank account.',
        );
      }
      // The staged row revision identifies a retry of the same confirmation.
      // Unlinking advances the revision, leaving retained settlements intact.
      final generatedId =
          'statement-payment-${row.id}-${row.updatedAt.microsecondsSinceEpoch}';
      final matches = await _matchingSettlements(row, receivingCardId);
      final potentialMatches = matches.isEmpty
          ? await _matchingSettlements(
              row,
              receivingCardId,
              includeOccupied: true,
            )
          : matches;
      final existing = matches
          .where(
            (value) => value.id.value == (existingSettlementId ?? generatedId),
          )
          .firstOrNull;
      if ((existingSettlementId != null && existing == null) ||
          (existing == null &&
              potentialMatches.isNotEmpty &&
              !confirmDistinctPayment)) {
        _invalidSettlement(
          'Confirm the matching settlement before creating a new one.',
        );
      }
      final confirmedFunding =
          fundingSourceId ?? existing?.fundingPaymentSourceId?.value;
      final funding = confirmedFunding == null
          ? null
          : await sources.findById(PaymentSourceId(confirmedFunding));
      if (confirmedFunding == null ||
          confirmedFunding == receivingCardId ||
          funding == null ||
          funding.type != PaymentSourceType.account ||
          funding.status != PaymentSourceStatus.active) {
        _invalidSettlement(
          'Confirm an active bank account before completing this payment.',
        );
      }
      if (existing?.fundingPaymentSourceId case final funding?
          when fundingSourceId != null && funding.value != fundingSourceId) {
        _invalidSettlement(
          'The funding source conflicts with the existing settlement.',
        );
      }
      final start = existing?.periodStart ?? periodStart;
      final end = existing?.periodEnd ?? periodEnd;
      if (start == null || end == null) {
        _invalidSettlement(
          'Confirm the billing period covered by this payment.',
        );
      }
      if (existing == null &&
          await settlements.findById(PaymentSettlementId(generatedId)) !=
              null) {
        _invalidSettlement(
          'The previous settlement attempt has different payment facts.',
        );
      }
      final id = existing?.id.value ?? generatedId;
      if (existing == null || existing.fundingPaymentSourceId == null) {
        final result = await SavePaymentSettlement(settlements, sources, clock)(
          id: id,
          paymentSourceId: receivingCardId,
          fundingPaymentSourceId: confirmedFunding,
          payment:
              existing?.payment ??
              Money(
                amount: DecimalValue.parse(row.amount!),
                currency: CurrencyCode(row.currency!),
              ),
          paymentDate:
              existing?.paymentDate ??
              row.effectiveDate!.toIso8601String().substring(0, 10),
          periodStart: start,
          periodEnd: end,
          status: existing?.status ?? PaymentSettlementStatus.open,
          statementBalance: existing?.statementBalance,
          description: existing?.description ?? row.description,
          externalReference: existing?.externalReference,
        );
        if (result is! ApplicationSuccess<PaymentSettlementDto>) {
          _invalidSettlement('The settlement could not be saved.');
        }
      }
      final linkedAt = clock.now();
      await statements.updateRow(
        _copy(
          row,
          status: StatementRowStatus.settled,
          sourceReferenceId: 'payment-settlement:$id',
          clearTransactionId: true,
          updatedAt: linkedAt.isAfter(row.updatedAt) ? linkedAt : row.updatedAt,
        ),
      );
    }),
  );

  Future<ApplicationResult<void>> unlinkPayment(
    String statementId,
    String rowId,
  ) => _runExclusive(
    () => runApplication('unlink statement payment', () async {
      final row = (await statements.listRows(
        statementId,
      )).where((value) => value.id == rowId).firstOrNull;
      if (row == null || row.status != StatementRowStatus.settled) return;
      final now = clock.now();
      final nextRevision = now.isAfter(row.updatedAt)
          ? now
          : row.updatedAt.add(const Duration(microseconds: 1));
      await statements.updateRow(
        _copy(
          row,
          status: StatementRowStatus.unresolved,
          clearSourceReference: true,
          updatedAt: nextRevision,
        ),
      );
    }),
  );

  static Never _invalidSettlement(String message) =>
      throw DomainValidationException(
        code: DomainErrorCode.invalidState,
        field: 'statementPayment',
        message: message,
      );

  Future<ApplicationResult<Map<String, StatementMatchAssessment>>>
  assessMatches(
    List<StatementRow> rows,
    String paymentSourceId, {
    bool includeDeferred = false,
  }) => _runExclusive(
    () => runApplication('assess statement matches', () async {
      final openRows = rows
          .where(
            (row) =>
                row.status == StatementRowStatus.pending ||
                row.status == StatementRowStatus.unresolved ||
                (includeDeferred && row.status == StatementRowStatus.deferred),
          )
          .toList();
      final repeatedRows = _sameBatchDuplicateRowIds(openRows);
      final consolidatedKeys = openRows.isEmpty
          ? const <String>{}
          : await _consolidatedStatementKeys();
      final candidateContext = openRows.isEmpty
          ? null
          : await _statementCandidateContext();
      final results = <String, StatementMatchAssessment>{};
      for (final row in openRows) {
        final resolved = await _resolveMerchantForAssessment(row);
        results[row.id] = await _assessMatch(
          resolved,
          paymentSourceId,
          repeatedRows.contains(row.id),
          consolidatedKeys,
          candidateContext!,
        );
      }
      final assignments = <String, int>{};
      for (final result in results.values) {
        final id = result.transaction?.id;
        if (id != null) {
          assignments.update(id, (count) => count + 1, ifAbsent: () => 1);
        }
      }
      final occupied = await _occupiedStatementTargets(
        assignments.keys.toSet(),
      );
      results.updateAll((_, result) {
        final id = result.transaction?.id;
        if ((assignments[id] ?? 0) > 1 || occupied.contains(id)) {
          return _needsMatchReview('statementDuplicateCandidate');
        }
        return result;
      });
      return Map.unmodifiable(results);
    }),
  );

  Future<Set<String>> _occupiedStatementTargets(
    Set<String> candidates, {
    String? withinStatement,
  }) async {
    if (candidates.isEmpty) return const {};
    final occupied = <String>{};
    for (final statement in await statements.listStatements(
      includeArchived: true,
    )) {
      if (withinStatement != null && statement.id != withinStatement) continue;
      for (final row in await statements.listRows(statement.id)) {
        final id = row.transactionId;
        if (id != null &&
            candidates.contains(id) &&
            (row.status == StatementRowStatus.saved ||
                row.status == StatementRowStatus.linked)) {
          occupied.add(id);
        }
      }
    }
    return occupied;
  }

  Future<ApplicationResult<List<TransactionDto>>> statementReviewCandidates(
    StatementRow row,
    List<TransactionId> canonicalCandidates,
  ) => _runExclusive(
    () => runApplication('load statement review candidates', () async {
      final source = (await statements.findStatement(
        row.statementId,
      ))?.paymentSourceId;
      final canonicalIds = (await _statementCandidateContext())
          .selection
          .transactions
          .map((value) => value.id)
          .toSet();
      final candidates = <String, TransactionDto>{};
      for (final id in canonicalCandidates) {
        if (!canonicalIds.contains(id)) continue;
        final transaction = await transactions.findById(id);
        if (transaction != null &&
            _isCompatibleStatementTarget(row, source, transaction)) {
          candidates[id.value] = TransactionDto.fromDomain(transaction);
        }
      }
      if (source != null) {
        final result = await likelyMatches(row, source);
        if (result case ApplicationSuccess<List<ReconciliationMatchCandidate>>(
          :final value,
        )) {
          for (final candidate in value) {
            candidates[candidate.transaction.id] = candidate.transaction;
          }
        }
      }
      final occupied = await _occupiedStatementTargets(
        candidates.keys.toSet(),
        withinStatement: row.statementId,
      );
      return List.unmodifiable(
        candidates.values.where((entry) => !occupied.contains(entry.id)),
      );
    }),
  );

  static bool _isCompatibleStatementTarget(
    StatementRow row,
    String? statementSource,
    Transaction transaction,
  ) {
    final source = row.paymentSourceId ?? statementSource;
    final targetSource = transaction.paymentSourceId?.value;
    return transaction.status == TransactionStatus.active &&
        (row.paymentSourceId == null ||
            statementSource == null ||
            row.paymentSourceId == statementSource) &&
        transaction.direction == _canonicalDirection(row) &&
        transaction.money.currency.value ==
            row.currency?.trim().toUpperCase() &&
        (source == null || targetSource == null || targetSource == source);
  }

  Future<StatementMatchAssessment> _assessMatch(
    StatementRow row,
    String paymentSourceId,
    bool repeated,
    Set<String> consolidatedKeys,
    _StatementCandidateContext candidateContext,
  ) async {
    if (_hasPendingMerchantMapping(row)) {
      return _needsMatchReview('statementManualDispositionFailed');
    }
    if (_isPaymentRow(row)) {
      return _needsMatchReview('statementSettlementNeedsReview');
    }
    if (row.amount == null ||
        row.currency == null ||
        row.transactionDate == null ||
        _canonicalDirection(row) == null ||
        (row.paymentSourceId != null &&
            row.paymentSourceId != paymentSourceId)) {
      return _needsMatchReview('statementInvalidRow');
    }
    if (await _hasAmbiguousMerchant(row)) {
      return _needsMatchReview('statementMerchantAmbiguous');
    }
    if (repeated) return _needsMatchReview('statementDuplicateCandidate');
    try {
      DecimalValue.parse(row.amount!);
      CurrencyCode(row.currency!);
    } on DomainValidationException {
      return _needsMatchReview('statementInvalidRow');
    }
    if (row.status == StatementRowStatus.unresolved &&
        row.reviewReason != 'statementDuplicateCandidate' &&
        row.reviewReason != 'statementMerchantAmbiguous' &&
        row.reviewReason != 'statementDuplicateCheckUnavailable') {
      return _needsMatchReview(row.reviewReason ?? 'statementInvalidRow');
    }
    final matches = _rankCanonicalStatementCandidates(
      row,
      paymentSourceId,
      candidateContext,
    );
    final duplicateCheck = await duplicates(
      row,
      excludeTransactionId: _transactionIdForRow(row),
    );
    if (duplicateCheck
        is! ApplicationSuccess<DuplicateTransactionCheckResult>) {
      return _needsMatchReview('statementDuplicateCheckUnavailable');
    }
    final candidate = matches.length == 1 ? matches.single : null;
    if (candidate != null &&
        !_needsStatementConfidenceReview(row) &&
        candidate.assessment.conflicts.isEmpty &&
        !(candidateContext.selection.issuesByTransaction[TransactionId(
                  candidate.transaction.id,
                )] ??
                const [])
            .any((issue) => issue.code == 'unresolvedDuplicate') &&
        candidate.assessment.reasons.contains('transaction date matches') &&
        (candidate.assessment.reasons.contains('merchant identity matches') ||
            candidate.assessment.reasons.contains('merchant text matches')) &&
        duplicateCheck.value.candidates.every(
          (duplicate) => duplicate.transaction.id == candidate.transaction.id,
        )) {
      return (
        status: StatementMatchStatus.matched,
        transaction: candidate.transaction,
        reviewReason: null,
      );
    }
    if (matches.isNotEmpty ||
        duplicateCheck.value.candidates.isNotEmpty ||
        consolidatedKeys.contains(_duplicateKeyForRow(row).canonical) ||
        _rankStatementCandidates(
          row,
          paymentSourceId,
          candidateContext.suppressedReceipts,
        ).isNotEmpty) {
      return _needsMatchReview('statementDuplicateCandidate');
    }
    if (_needsStatementConfidenceReview(row)) {
      return _needsMatchReview('statementLowConfidence');
    }
    if (row.status == StatementRowStatus.unresolved &&
        row.reviewReason != 'statementMerchantAmbiguous' &&
        row.reviewReason != 'statementDuplicateCheckUnavailable') {
      return _needsMatchReview('statementDuplicateCandidate');
    }
    return (
      status: StatementMatchStatus.notMatched,
      transaction: null,
      reviewReason: null,
    );
  }

  bool _needsStatementConfidenceReview(StatementRow row) =>
      row.dispositionReason != 'userCorrected' &&
      intakePolicy.needsConfidenceReview(row.confidence);

  /// Resolves and persists canonical merchant evidence before reconciliation.
  /// Unknown evidence remains unresolved rather than being silently persisted
  /// from an ambiguous similarity guess.
  Future<ApplicationResult<Map<String, String>>> recognizeMerchants(
    List<StatementRow> rows,
  ) => _runExclusive(
    () => runApplication('recognize statement merchants', () async {
      final recognized = await _recognizePersistedRows(rows);
      final matches = <String, String>{};
      for (final row in recognized) {
        if (!_merchantRecognitionEligible(row)) continue;
        if (row.merchantId case final id?) matches[row.id] = id;
      }
      return Map.unmodifiable(matches);
    }),
  );

  Future<List<StatementRow>> _resolveMerchantRows(
    List<StatementRow> rows,
  ) async {
    if (merchants == null || rows.isEmpty) return List.unmodifiable(rows);
    Future<List<Merchant>>? catalog;
    return Future.wait([
      for (final row in rows)
        _merchantRecognitionEligible(row)
            ? _resolveMerchantForAssessment(
                row,
                loadCatalog: () => catalog ??= merchants!.listAll(),
              )
            : Future.value(row),
    ]);
  }

  Future<List<StatementRow>> _recognizePersistedRows(
    List<StatementRow> rows,
  ) async {
    if (rows.isEmpty) return const [];
    final latest = await _latestPersistedRows(rows);
    final resolved = await _resolveMerchantRows(latest);
    final result = <StatementRow>[];
    for (var index = 0; index < latest.length; index++) {
      final original = latest[index];
      var recognized = resolved[index];
      if (_merchantRecognitionEligible(original) &&
          (recognized.merchantId != original.merchantId ||
              recognized.sourceContext != original.sourceContext)) {
        final repository = switch (statements) {
          final StatementMerchantRecognitionRepository value => value,
          _ => throw const RepositoryException(
            RepositoryFailureCode.unavailable,
            'persist recognized statement merchant atomically',
          ),
        };
        recognized =
            await repository.compareAndSetInferredMerchant(
              statementId: original.statementId,
              rowId: original.id,
              expectedUpdatedAt: original.updatedAt,
              merchantId: recognized.merchantId,
              sourceContext: recognized.sourceContext,
              updatedAt: _nextRowRevision(original.updatedAt),
            ) ??
            original;
      }
      result.add(recognized);
    }
    return List.unmodifiable(result);
  }

  Future<List<StatementRow>> _latestPersistedRows(
    List<StatementRow> requested,
  ) async {
    final persisted = <(String, String), StatementRow>{};
    for (final statementId in requested.map((row) => row.statementId).toSet()) {
      for (final row in await statements.listRows(statementId)) {
        persisted[(statementId, row.id)] = row;
      }
    }
    return List.unmodifiable([
      for (final row in requested) ?persisted[(row.statementId, row.id)],
    ]);
  }

  Future<bool> _hasAmbiguousMerchant(StatementRow row) async {
    if (merchants == null || _merchantExplicitlySelected(row)) return false;
    final descriptor = _merchantDescriptor(row);
    return MerchantResolutionService(
      merchants!,
      paymentSources: paymentSources,
    ).hasAmbiguousOwnership(
      descriptor.isEmpty ? row.description : descriptor,
      paymentSourceId: await _merchantPaymentSourceId(row),
    );
  }

  Future<PaymentSourceId?> _merchantPaymentSourceId(StatementRow row) async {
    final value =
        row.paymentSourceId ??
        (await statements.findStatement(row.statementId))?.paymentSourceId;
    return value == null ? null : PaymentSourceId(value);
  }

  Future<StatementRow> _resolveMerchantForAssessment(
    StatementRow row, {
    Future<List<Merchant>> Function()? loadCatalog,
  }) async {
    if (merchants == null ||
        _merchantExplicitlyCleared(row) ||
        _merchantExplicitlySelected(row)) {
      return row;
    }
    final descriptor = _merchantDescriptor(row);
    // Older rows may not have a captured descriptor. Their editable
    // description can assist recognition but must not establish an alias.
    final text = descriptor.isEmpty ? row.description ?? '' : descriptor;
    if (text.trim().isEmpty) {
      return row.merchantId == null
          ? row
          : _copyWithInferredMerchant(row, null);
    }
    final normalized = normalizeMerchantName(text);
    if (normalized.isEmpty) {
      return row.merchantId == null
          ? row
          : _copyWithInferredMerchant(row, null);
    }
    final merchant =
        await MerchantResolutionService(
          merchants!,
          paymentSources: paymentSources,
        ).resolve(
          text,
          paymentSourceId: await _merchantPaymentSourceId(row),
          loadCatalog: loadCatalog,
          allowFuzzy: true,
        );
    if (merchant == null) {
      return row.merchantId == null
          ? row
          : _copyWithInferredMerchant(row, null);
    }
    return _copyWithInferredMerchant(row, merchant.id.value);
  }

  Future<Set<String>> _consolidatedStatementKeys() async => {
    for (final group in await duplicateGroups.list())
      if (group.status == DuplicateCandidateGroupStatus.consolidated)
        group.duplicateKey.canonical,
  };

  static StatementMatchAssessment _needsMatchReview(String reason) => (
    status: StatementMatchStatus.needsReview,
    transaction: null,
    reviewReason: reason,
  );

  Future<ApplicationResult<StatementImportAssessment>> assessBatch(
    FinancialStatement statement,
    List<StatementRow> rows,
    String paymentSourceId,
  ) => _runExclusive(
    () => runApplication('assess statement batch', () async {
      if (statement.paymentSourceId != null &&
          statement.paymentSourceId != paymentSourceId) {
        throw const DomainValidationException(
          code: DomainErrorCode.invalidState,
          field: 'paymentSourceId',
          message: 'The selected payment source does not match the statement.',
        );
      }
      final candidates = rows.where((row) => !_isPaymentRow(row)).toList();
      final possibleDuplicateRowIds = <String>{
        ..._sameBatchDuplicateRowIds(candidates),
      };
      var duplicateCheckUnavailableCount = 0;
      for (final row in candidates) {
        if (row.status == StatementRowStatus.unresolved &&
            row.reviewReason != 'statementDuplicateCandidate') {
          continue;
        }
        if (row.amount == null ||
            row.currency == null ||
            row.transactionDate == null ||
            _canonicalDirection(row) == null) {
          continue;
        }
        final result = await duplicates(
          row,
          excludeTransactionId: _transactionIdForRow(row),
        );
        if (result case ApplicationSuccess<DuplicateTransactionCheckResult>(
          value: final value,
        ) when value.candidates.isNotEmpty) {
          possibleDuplicateRowIds.add(row.id);
        } else if (result
            is ApplicationFailure<DuplicateTransactionCheckResult>) {
          duplicateCheckUnavailableCount++;
        }
      }
      final valid = candidates.where(
        (row) =>
            row.amount != null &&
            row.currency != null &&
            row.transactionDate != null &&
            _canonicalDirection(row) != null &&
            row.status != StatementRowStatus.unresolved,
      );
      final currencies = valid.map((row) => row.currency!).toSet();
      String? aggregate;
      String? currency;
      if (currencies.length == 1) {
        currency = currencies.single;
        aggregate = DecimalValue.sum(
          valid.map((row) => DecimalValue.parse(row.amount!)),
        ).toString();
      }
      return StatementImportAssessment(
        candidateCount: candidates.length,
        aggregateAmount: aggregate,
        currency: currency,
        lowConfidenceCount: rows.where(_needsStatementConfidenceReview).length,
        possibleDuplicateCount: possibleDuplicateRowIds.length,
        duplicateCheckUnavailableCount: duplicateCheckUnavailableCount,
        invalidCount: candidates.length - valid.length,
      );
    }),
  );

  Future<ApplicationResult<StatementImportSummary>> importBatch(
    FinancialStatement statement,
    List<StatementRow> rows,
    String paymentSourceId, {
    Map<String, StatementMatchAssessment>? reviewedMatches,
  }) => _runExclusive(
    () => runApplication('import statement batch', () async {
      final currentStatement =
          await statements.findStatement(statement.id) ?? statement;
      final assignedSource =
          currentStatement.paymentSourceId ?? statement.paymentSourceId;
      if (assignedSource != null && assignedSource != paymentSourceId) {
        throw const DomainValidationException(
          code: DomainErrorCode.invalidState,
          field: 'paymentSourceId',
          message: 'The selected payment source does not match the statement.',
        );
      }
      var imported = 0;
      var linked = 0;
      var needsReview = 0;
      var possibleDuplicates = 0;
      var failed = 0;
      final duplicateRowIds = <String>{};
      final duplicateMetadataRowIds = <String>{};
      final duplicateCandidateIdsByRow = <String, List<String>>{};
      final exceptionReasons = <String, String>{};
      final persistedRows = {
        for (final value in await statements.listRows(statement.id))
          value.id: value,
      };
      final currentRows = rows
          .map((row) => persistedRows[row.id] ?? row)
          .toList();
      Map<String, StatementMatchAssessment>? revalidated;
      if (reviewedMatches != null) {
        final result = await assessMatches(currentRows, paymentSourceId);
        if (result
            is! ApplicationSuccess<Map<String, StatementMatchAssessment>>) {
          throw const RepositoryException(
            RepositoryFailureCode.unavailable,
            'revalidate statement confirmation',
          );
        }
        revalidated = result.value;
      }
      final sameBatchDuplicateRows = _sameBatchDuplicateRowIds(
        rows.map((row) => persistedRows[row.id] ?? row),
      );
      final prepared = <StatementRowTransaction>[];
      for (final row in rows) {
        final persisted = persistedRows[row.id];
        final effectiveRow = persisted ?? row;
        if (_hasPendingMerchantMapping(effectiveRow) &&
            (effectiveRow.status == StatementRowStatus.pending ||
                effectiveRow.status == StatementRowStatus.unresolved)) {
          needsReview++;
          continue;
        }
        if (_merchantRecognitionEligible(effectiveRow) &&
            !_isPaymentRow(effectiveRow) &&
            await _hasAmbiguousMerchant(effectiveRow)) {
          needsReview++;
          exceptionReasons[row.id] = 'statementMerchantAmbiguous';
          continue;
        }
        if (reviewedMatches != null) {
          final fresh = revalidated?[row.id];
          if (fresh == null) continue;
          final reviewed = reviewedMatches[row.id];
          if (reviewed?.status != fresh.status ||
              reviewed?.transaction?.id != fresh.transaction?.id ||
              row.updatedAt != effectiveRow.updatedAt) {
            throw const RepositoryException(
              RepositoryFailureCode.constraint,
              'statement review changed before confirmation',
            );
          }
          if (fresh.status == StatementMatchStatus.matched) {
            final target = fresh.transaction!;
            final now = clock.now();
            prepared.add(
              StatementRowTransaction.link(
                row: _copy(
                  effectiveRow,
                  status: StatementRowStatus.linked,
                  transactionId: target.id,
                  dispositionReason: 'linkExisting',
                  updatedAt: now,
                ),
                evidenceLink: _statementAttachment(statement, target.id),
              ),
            );
            duplicateMetadataRowIds.add(row.id);
            linked++;
            continue;
          }
          if (fresh.status == StatementMatchStatus.needsReview &&
              fresh.reviewReason != 'statementDuplicateCandidate') {
            needsReview++;
            exceptionReasons[row.id] =
                fresh.reviewReason ?? 'statementInvalidRow';
            continue;
          }
          if (fresh.status == StatementMatchStatus.needsReview) {
            final check = await duplicates(effectiveRow);
            if (check case ApplicationSuccess<DuplicateTransactionCheckResult>(
              :final value,
            )) {
              duplicateCandidateIdsByRow[row.id] = value.candidates
                  .map((candidate) => candidate.transaction.id)
                  .toList();
            }
            final matches = await likelyMatches(effectiveRow, paymentSourceId);
            if (matches
                case ApplicationSuccess<List<ReconciliationMatchCandidate>>(
                  :final value,
                )) {
              duplicateCandidateIdsByRow
                  .putIfAbsent(row.id, () => [])
                  .addAll(value.map((candidate) => candidate.transaction.id));
            }
            duplicateRowIds.add(row.id);
            exceptionReasons[row.id] = 'statementDuplicateCandidate';
            possibleDuplicates++;
            continue;
          }
        }
        if (_isPaymentRow(effectiveRow)) {
          if (persisted?.status != StatementRowStatus.settled &&
              persisted?.status != StatementRowStatus.skipped &&
              persisted?.status != StatementRowStatus.deferred) {
            needsReview++;
            if (effectiveRow.status != StatementRowStatus.unresolved) {
              exceptionReasons[row.id] = 'statementSettlementNeedsReview';
            }
          }
          continue;
        }
        if (effectiveRow.status == StatementRowStatus.unresolved &&
            effectiveRow.reviewReason != 'statementDuplicateCandidate' &&
            effectiveRow.reviewReason != 'statementMerchantAmbiguous' &&
            !(reviewedMatches != null &&
                effectiveRow.reviewReason ==
                    'statementDuplicateCheckUnavailable')) {
          needsReview++;
          continue;
        }
        if (effectiveRow.amount == null ||
            effectiveRow.currency == null ||
            effectiveRow.transactionDate == null ||
            _canonicalDirection(effectiveRow) == null) {
          failed++;
          exceptionReasons[row.id] = 'statementInvalidRow';
          continue;
        }
        final transactionId = _transactionIdForRow(effectiveRow);
        final committed =
            persisted?.status == StatementRowStatus.saved ||
            persisted?.status == StatementRowStatus.linked ||
            effectiveRow.status == StatementRowStatus.saved ||
            effectiveRow.status == StatementRowStatus.linked;
        if (persisted?.status == StatementRowStatus.deferred ||
            persisted?.status == StatementRowStatus.skipped) {
          // A retry must not reopen an explicit review decision. The metadata
          // repair below removes the row from any pending duplicate group while
          // preserving the user's disposition and retained candidate evidence.
          duplicateMetadataRowIds.add(row.id);
          continue;
        }
        if (!committed &&
            persisted?.status == StatementRowStatus.unresolved &&
            persisted?.reviewReason == 'statementDuplicateCandidate') {
          final candidateIds = await _candidateTransactionIdsForRow(
            effectiveRow,
          );
          if (candidateIds.isNotEmpty) {
            // A pending statement duplicate may retain the existing candidate ID
            // as evidence, but it is not linked until the user explicitly chooses
            // Link, Skip/Defer, or Create New.
            possibleDuplicates++;
            duplicateRowIds.add(row.id);
            duplicateCandidateIdsByRow[row.id] = candidateIds;
            exceptionReasons[row.id] = 'statementDuplicateCandidate';
            continue;
          }
        }
        final existingTransactionId =
            (persisted?.reviewReason == 'statementDuplicateCandidate'
                ? transactionId
                : persisted?.transactionId) ??
            (committed ? row.transactionId : null) ??
            transactionId;
        final existing = await transactions.findById(
          TransactionId(existingTransactionId),
        );
        if (existing != null) {
          // A retry of a committed row is idempotent even if a newer matching
          // transaction now exists. Repair only the duplicate metadata; never
          // reopen the statement row or overwrite the user's corrections.
          duplicateMetadataRowIds.add(row.id);
          continue;
        }
        if (_needsStatementConfidenceReview(effectiveRow)) {
          needsReview++;
          exceptionReasons[row.id] = 'statementLowConfidence';
          continue;
        }
        if (sameBatchDuplicateRows.contains(row.id)) {
          possibleDuplicates++;
          duplicateRowIds.add(row.id);
          exceptionReasons[row.id] = 'statementDuplicateCandidate';
          continue;
        }
        final duplicateResult = await duplicates(
          effectiveRow,
          excludeTransactionId: transactionId,
        );
        if (duplicateResult
            case ApplicationSuccess<DuplicateTransactionCheckResult>(
              value: final duplicate,
            ) when duplicate.candidates.isNotEmpty) {
          // Batch import is exception-first. A suspected duplicate remains a
          // pending statement row until the user explicitly links it or chooses
          // to create a separate transaction from the row review flow.
          possibleDuplicates++;
          duplicateRowIds.add(row.id);
          duplicateCandidateIdsByRow[row.id] = duplicate.candidates
              .map((candidate) => candidate.transaction.id)
              .toList(growable: false);
          exceptionReasons[row.id] = 'statementDuplicateCandidate';
          continue;
        }
        if (duplicateResult
            is ApplicationFailure<DuplicateTransactionCheckResult>) {
          failed++;
          exceptionReasons[row.id] = 'statementDuplicateCheckUnavailable';
          continue;
        }
        if (reviewedMatches == null) {
          final matches = await likelyMatches(effectiveRow, paymentSourceId);
          if (matches
              is ApplicationFailure<List<ReconciliationMatchCandidate>>) {
            failed++;
            exceptionReasons[row.id] = 'statementDuplicateCheckUnavailable';
            continue;
          }
          if (matches
              case ApplicationSuccess<List<ReconciliationMatchCandidate>>(
                :final value,
              ) when value.isNotEmpty) {
            possibleDuplicates++;
            duplicateRowIds.add(row.id);
            duplicateCandidateIdsByRow[row.id] = value
                .map((candidate) => candidate.transaction.id)
                .toList();
            exceptionReasons[row.id] = 'statementDuplicateCandidate';
            continue;
          }
        }
        final transaction = await _prepareTransaction(
          effectiveRow,
          paymentSourceId,
          allowCreateNew: true,
        );
        final now = clock.now();
        prepared.add(
          StatementRowTransaction(
            row: _copy(
              effectiveRow,
              status: StatementRowStatus.saved,
              transactionId: transaction.value.id.value,
              dispositionReason: 'createNew',
              updatedAt: now,
            ),
            transaction: transaction.value,
            evidenceLink: _statementAttachment(
              statement,
              transaction.value.id.value,
            ),
          ),
        );
        imported++;
        if (effectiveRow.status == StatementRowStatus.unresolved) {
          needsReview++;
        }
      }
      if (reviewedMatches != null) {
        for (final entry in exceptionReasons.entries) {
          final row = currentRows.firstWhere((row) => row.id == entry.key);
          prepared.add(
            StatementRowTransaction.review(
              row: _statementException(row, entry.value),
            ),
          );
        }
      }
      if (prepared.isNotEmpty) await _invalidateAnalysis();
      await workflow.saveRowTransactions(prepared);
      for (final entry
          in reviewedMatches == null
              ? exceptionReasons.entries
              : const <MapEntry<String, String>>[]) {
        final row = rows.where((value) => value.id == entry.key).firstOrNull;
        if (row == null) continue;
        try {
          // Retrying a persisted unresolved row may receive the original
          // parser output again. Preserve any corrections already written to
          // SQLite and update only the review lifecycle fields.
          await _markStatementException(
            persistedRows[entry.key] ?? row,
            entry.value,
          );
        } on Object {
          // Keep the committed summary, but surface that the exception marker
          // itself could not be persisted for a later retry.
          failed++;
        }
      }
      for (final row in rows) {
        if (!duplicateRowIds.contains(row.id) &&
            !duplicateMetadataRowIds.contains(row.id)) {
          continue;
        }
        try {
          final repairRow = persistedRows[row.id] ?? row;
          final pendingRows = duplicateRowIds
              .map(
                (id) =>
                    persistedRows[id] ??
                    rows.where((value) => value.id == id).firstOrNull,
              )
              .whereType<StatementRow>()
              .where(
                (value) =>
                    value.amount != null &&
                    value.currency != null &&
                    value.transactionDate != null &&
                    _canonicalDirection(value) != null &&
                    repairRow.amount != null &&
                    repairRow.currency != null &&
                    repairRow.transactionDate != null &&
                    _canonicalDirection(repairRow) != null &&
                    _duplicateKeyForRow(value) ==
                        _duplicateKeyForRow(repairRow),
              )
              .map(
                (value) => DuplicateCandidateStatementRow(
                  statementId: value.statementId,
                  rowId: value.id,
                ),
              )
              .toList(growable: false);
          await _repairDuplicateReview(
            repairRow,
            candidateTransactionIds: duplicateCandidateIdsByRow[repairRow.id],
            pendingStatementRows: duplicateRowIds.contains(row.id)
                ? pendingRows
                : const [],
          );
        } on Object {
          // Valid rows have already been committed. Return their summary and
          // expose this metadata failure instead of hiding committed work in an
          // application failure that invites an unsafe retry.
          failed++;
        }
      }
      return StatementImportSummary(
        imported: imported,
        linked: linked,
        needsReview: needsReview,
        possibleDuplicates: possibleDuplicates,
        failed: failed,
      );
    }),
  );

  Future<ApplicationResult<StatementImportSummary>> importRows(
    FinancialStatement statement,
    List<StatementRow> rows,
    String paymentSourceId,
  ) => importBatch(statement, rows, paymentSourceId);

  Future<ApplicationResult<DuplicateTransactionCheckResult>> duplicates(
    StatementRow row, {
    String? excludeTransactionId,
    String? eligibleForSource,
  }) async {
    if (row.amount == null ||
        row.currency == null ||
        row.transactionDate == null ||
        _canonicalDirection(row) == null) {
      return const ApplicationSuccess(DuplicateTransactionCheckResult([]));
    }
    final result = await duplicateChecker(
      DuplicateTransactionCheckCommand(
        transactionDate: row.transactionDate!.toIso8601String().substring(
          0,
          10,
        ),
        amount: row.amount!,
        currency: row.currency!,
        direction: _directionForRow(row),
        paymentSourceId: row.paymentSourceId,
        merchantId: row.merchantId,
        excludeTransactionId: excludeTransactionId,
      ),
    );
    if (eligibleForSource == null ||
        result is! ApplicationSuccess<DuplicateTransactionCheckResult>) {
      return result;
    }
    return runApplication('filter statement duplicate link targets', () async {
      final selection = (await _statementCandidateContext()).selection;
      final eligible = {
        for (final transaction in selection.transactions)
          if (_isCompatibleStatementTarget(row, eligibleForSource, transaction))
            transaction.id.value,
      };
      final occupied = await _occupiedStatementTargets(
        eligible,
        withinStatement: row.statementId,
      );
      return DuplicateTransactionCheckResult(
        result.value.candidates
            .where(
              (candidate) =>
                  eligible.contains(candidate.transaction.id) &&
                  !occupied.contains(candidate.transaction.id),
            )
            .toList(),
      );
    });
  }

  Future<ApplicationResult<void>> create(
    FinancialStatement statement,
    List<StatementRow> rows,
  ) => _runExclusive(
    () => runApplication(
      'create statement',
      () async => statements.saveStatementWithRows(
        statement,
        await _resolveMerchantRows(rows),
      ),
    ),
  );

  /// Replaces a technical OCR failure only when the persisted statement still
  /// has the same revision and no user-authored rows. This keeps retry from
  /// overwriting corrections made while OCR was running.
  Future<ApplicationResult<void>> retryTechnicalFailure({
    required FinancialStatement expected,
    required FinancialStatement updated,
    required List<StatementRow> rows,
    Extraction? extraction,
  }) => _runExclusive(
    () => runApplication('retry statement OCR', () async {
      final current = await statements.findStatement(expected.id);
      if (current == null || current.updatedAt != expected.updatedAt) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'retry statement OCR: statement changed',
        );
      }
      final existingRows = await statements.listRows(expected.id);
      if (existingRows.isNotEmpty) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'retry statement OCR: statement rows changed',
        );
      }
      if (extraction != null) {
        final evidenceRepository = evidence;
        if (evidenceRepository == null) {
          throw const RepositoryException(
            RepositoryFailureCode.unavailable,
            'retry statement OCR: evidence repository',
          );
        }
        await evidenceRepository.saveExtraction(extraction);
      }
      await statements.saveStatementWithRows(
        updated,
        await _resolveMerchantRows(rows),
      );
    }),
  );

  Future<ApplicationResult<List<FinancialStatement>>> list({
    bool includeArchived = false,
  }) => _runExclusive(
    () => runApplication(
      'list statements',
      () => statements.listStatements(includeArchived: includeArchived),
    ),
  );

  /// Finds a previously captured statement by immutable source bytes.
  ///
  /// The fingerprint is stored in evidence provenance, so this remains stable
  /// across process restarts without adding a schema migration.
  Future<ApplicationResult<FinancialStatement?>> findBySourceFingerprint(
    String fingerprint,
  ) => _runExclusive(
    () => runApplication('find statement source', () async {
      final sourceId = statementSourceFingerprintPrefix + fingerprint;
      for (final item in await statements.listStatements(
        includeArchived: true,
      )) {
        final evidenceItem = evidence == null
            ? null
            : await evidence!.findById(EvidenceId(item.evidenceId));
        if (evidenceItem?.provenance.sourceId == sourceId) return item;
      }
      return null;
    }),
  );

  Future<ApplicationResult<List<StatementReviewException>>>
  reviewExceptions() => _runExclusive(
    () => runApplication('list statement review exceptions', () async {
      final result = <StatementReviewException>[];
      final groups = await duplicateGroups.list();
      final duplicateReferences = {
        for (final group in groups)
          for (final reference in group.statementRows) reference.canonical,
      };
      final knownReferences = {
        for (final group in groups)
          for (final reference in group.statementRows) reference.canonical,
      };
      for (final statement in await statements.listStatements()) {
        for (final row in await statements.listRows(statement.id)) {
          final reference = '${row.statementId}:${row.id}';
          if (row.status == StatementRowStatus.unresolved &&
              row.reviewReason == 'statementDuplicateCandidate' &&
              !knownReferences.contains(reference) &&
              statement.paymentSourceId != null &&
              row.amount != null &&
              row.currency != null &&
              row.transactionDate != null &&
              _canonicalDirection(row) != null) {
            try {
              final proposed = await likelyMatches(
                row,
                statement.paymentSourceId!,
              );
              if (proposed
                  case ApplicationSuccess<List<ReconciliationMatchCandidate>>(
                    :final value,
                  )) {
                final saved = await _repairDuplicateReview(
                  row,
                  candidateTransactionIds: value.map(
                    (candidate) => candidate.transaction.id,
                  ),
                  pendingStatementRows: [
                    DuplicateCandidateStatementRow(
                      statementId: row.statementId,
                      rowId: row.id,
                    ),
                  ],
                );
                if (saved) duplicateReferences.add(reference);
              }
            } on Object {
              // Keep the row discoverable in general Review if repair fails.
            }
          }
          if ((row.status != StatementRowStatus.unresolved &&
                  row.status != StatementRowStatus.deferred) ||
              (row.status == StatementRowStatus.unresolved &&
                  row.reviewReason == 'statementDuplicateCandidate' &&
                  duplicateReferences.contains(
                    '${row.statementId}:${row.id}',
                  ))) {
            continue;
          }
          result.add(
            StatementReviewException(
              statementId: statement.id,
              rowId: row.id,
              description: row.description,
              originalText: row.originalText,
              reason: row.status == StatementRowStatus.deferred
                  ? 'statementResumeReview'
                  : row.reviewReason,
            ),
          );
        }
      }
      return List.unmodifiable(result);
    }),
  );

  Future<ApplicationResult<List<StatementRow>>> rows(String id) =>
      _runExclusive(
        () => runApplication(
          'list statement rows',
          () async => _recognizePersistedRows(await statements.listRows(id)),
        ),
      );

  Future<ApplicationResult<String?>> paymentSourceId(String statementId) =>
      _runExclusive(
        () => runApplication('read statement payment source', () async {
          final statement = await statements.findStatement(statementId);
          if (statement == null) {
            throw const RepositoryException(
              RepositoryFailureCode.notFound,
              'read statement payment source',
            );
          }
          return statement.paymentSourceId;
        }),
      );

  Future<ApplicationResult<void>> addRows(List<StatementRow> rows) =>
      _runExclusive(
        () => runApplication(
          'add statement rows',
          () async => statements.saveRows(await _resolveMerchantRows(rows)),
        ),
      );

  Future<ApplicationResult<void>> assignSource(String id, String sourceId) =>
      _runExclusive(
        () => runApplication('assign statement payment source', () async {
          final statement = await statements.findStatement(id);
          if (statement?.paymentSourceId != sourceId &&
              (await statements.listRows(id)).any(
                (row) =>
                    row.status == StatementRowStatus.saved ||
                    row.status == StatementRowStatus.linked ||
                    row.status == StatementRowStatus.settled,
              )) {
            throw const RepositoryException(
              RepositoryFailureCode.constraint,
              'change payment source after confirmed statement rows',
            );
          }
          await statements.assignPaymentSource(id, sourceId, clock.now());
        }),
      );

  Future<ApplicationResult<bool>> canDeleteStatement(String id) =>
      _runExclusive(
        () => runApplication('check statement deletion eligibility', () async {
          final statement = await statements.findStatement(id);
          if (statement == null) {
            throw const RepositoryException(
              RepositoryFailureCode.notFound,
              'check statement deletion eligibility',
            );
          }
          return statements.canDeleteStatement(id);
        }),
      );

  Future<ApplicationResult<EvidenceItem?>> deleteStatement(String id) =>
      _runExclusive(
        () => runApplication('delete unprocessed statement', () async {
          final statement = await statements.findStatement(id);
          if (statement == null) {
            throw const RepositoryException(
              RepositoryFailureCode.notFound,
              'delete statement',
            );
          }
          if (!await statements.canDeleteStatement(id)) {
            throw const DomainValidationException(
              code: DomainErrorCode.invalidState,
              field: 'statement',
              message: 'A processed statement cannot be deleted safely.',
            );
          }
          final evidenceRepository = evidence;
          final ownedEvidence = evidenceRepository == null
              ? null
              : await evidenceRepository.findById(
                  EvidenceId(statement.evidenceId),
                );
          await _invalidateAnalysis();
          await _removeStatementDuplicateReferences(id);
          await statements.removeStatement(id);
          return ownedEvidence;
        }),
      );

  // Abandonment currently reuses the relationship-safe deletion primitive;
  // keeping the operation separate at the application boundary preserves the
  // distinct pre-persistence user intent without duplicating cleanup logic.
  Future<ApplicationResult<EvidenceItem?>> abandonImport(String id) =>
      deleteStatement(id);

  @Deprecated('Use deleteStatement for stored statements.')
  Future<ApplicationResult<EvidenceItem?>> deleteUnprocessed(String id) =>
      deleteStatement(id);

  Future<ApplicationResult<void>> setDisposition(
    StatementRow row,
    StatementRowStatus status,
  ) => _runExclusive(
    () => runApplication('update statement row', () async {
      final current = (await statements.listRows(
        row.statementId,
      )).where((value) => value.id == row.id).firstOrNull;
      if (current == null ||
          current.status == StatementRowStatus.saved ||
          current.status == StatementRowStatus.linked ||
          current.status == StatementRowStatus.settled) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'change disposition of an open statement row',
        );
      }
      row = current;
      final previous =
          status == StatementRowStatus.skipped &&
              row.status != StatementRowStatus.skipped
          ? row.status
          : row.status == StatementRowStatus.skipped
          ? row.statusBeforeSkip
          : null;
      final updated = _copy(
        row,
        status: status,
        statusBeforeSkip: previous,
        clearStatusBeforeSkip:
            row.status == StatementRowStatus.skipped &&
            status != StatementRowStatus.skipped,
        clearTransactionId:
            status == StatementRowStatus.deferred ||
            status == StatementRowStatus.skipped,
        updatedAt: clock.now(),
      );
      await _invalidateAnalysis();
      await statements.updateRow(updated);
      final hasDuplicateFacts =
          updated.amount != null &&
          updated.currency != null &&
          updated.transactionDate != null &&
          _canonicalDirection(updated) != null;
      if (status == StatementRowStatus.unresolved) {
        if (hasDuplicateFacts) {
          final activeIds = await duplicateGroups
              .findActiveTransactionIdsForKey(_duplicateKeyForRow(updated));
          if (activeIds.isNotEmpty) {
            await _repairDuplicateReview(
              updated,
              pendingStatementRows: [
                DuplicateCandidateStatementRow(
                  statementId: updated.statementId,
                  rowId: updated.id,
                ),
              ],
            );
          }
        }
      } else if (hasDuplicateFacts) {
        await _repairDuplicateReview(updated);
      }
    }),
  );

  Future<ApplicationResult<void>> toggleSkipRestore(StatementRow row) {
    final target = row.status == StatementRowStatus.skipped
        ? row.statusBeforeSkip ?? StatementRowStatus.unresolved
        : StatementRowStatus.skipped;
    return setDisposition(row, target);
  }

  Future<ApplicationResult<void>> correct(StatementRow row) => _runExclusive(
    () => runApplication('correct statement row', () => _correct(row)),
  );

  /// Corrects a row and remembers an explicit merchant choice without ever
  /// replacing a mapping previously established for another merchant.
  ///
  /// The alias is deliberately based on original statement evidence, rather
  /// than the editable description, so future imports can reproduce it.
  Future<ApplicationResult<void>> correctAndRememberMerchant(
    StatementRow row, {
    required bool rememberMapping,
    DateTime? expectedUpdatedAt,
  }) => _runExclusive(
    () => runApplication('correct statement row and merchant mapping', () async {
      final previous = await _editableCorrectionRow(
        row,
        expectedUpdatedAt ?? row.updatedAt,
      );
      final revision = previous.updatedAt;
      MerchantAlias? aliasToPersist;
      MerchantNormalizationPattern? patternToPersist;
      final aliasesToArchive = <MerchantAlias>[];
      final patternsToArchive = <MerchantNormalizationPattern>[];
      final paymentSourceId = await _merchantPaymentSourceId(previous);
      final canLearnRegex =
          paymentSourceId != null &&
          (paymentSources == null ||
              (await paymentSources!.findById(paymentSourceId))?.status ==
                  PaymentSourceStatus.active);
      final expression = confirmedMerchantRegexCandidate(
        _merchantDescriptor(row),
      );
      if (rememberMapping &&
          row.merchantId != null &&
          paymentSourceId != null &&
          !canLearnRegex) {
        throw const DomainValidationException(
          code: DomainErrorCode.invalidState,
          field: 'merchantAlias',
          message: 'Select an active payment source before learning a mapping.',
        );
      }
      if (rememberMapping &&
          row.merchantId != null &&
          merchantAliases != null) {
        final descriptor = _merchantDescriptor(row);
        final normalized = normalizeMerchantName(descriptor);
        if (normalized.isNotEmpty) {
          final allMerchants = await merchants?.listAll() ?? const <Merchant>[];
          if (!allMerchants.any(
            (merchant) =>
                merchant.status == MerchantStatus.active &&
                merchant.id == MerchantId(row.merchantId!),
          )) {
            throw const DomainValidationException(
              code: DomainErrorCode.invalidState,
              field: 'merchantAlias',
              message:
                  'Select an active merchant before remembering a mapping.',
            );
          }
          final canonicalCollision = allMerchants
              .where(
                (merchant) =>
                    merchant.status == MerchantStatus.active &&
                    merchant.normalizedName == normalized &&
                    merchant.id != MerchantId(row.merchantId!),
              )
              .firstOrNull;
          if (paymentSourceId == null && canonicalCollision != null) {
            throw const DomainValidationException(
              code: DomainErrorCode.invalidState,
              field: 'merchantAlias',
              message: 'This statement description is already a merchant name.',
            );
          }
          final matchingAliases = allMerchants
              .expand((merchant) => merchant.aliases)
              .where(
                (alias) =>
                    alias.paymentSourceId == paymentSourceId &&
                    alias.normalizedAlias == normalized,
              )
              .toList();
          final existing = matchingAliases
              .where((alias) => alias.status == MerchantMatchingStatus.active)
              .toList();
          final selected = MerchantId(row.merchantId!);
          final conflicts = existing
              .where(
                (alias) =>
                    alias.provenance != MerchantAliasProvenance.inferred &&
                    alias.merchantId != selected,
              )
              .toList();
          final archivedOwners = {
            for (final merchant in allMerchants)
              if (merchant.status != MerchantStatus.active) merchant.id,
          };
          if (conflicts.any(
            (alias) => archivedOwners.contains(alias.merchantId),
          )) {
            throw const DomainValidationException(
              code: DomainErrorCode.invalidState,
              field: 'merchantAlias',
              message: 'This mapping is reserved by an archived merchant.',
            );
          }
          final canCorrect = canLearnRegex && _merchantExplicitlySelected(row);
          if (conflicts.isNotEmpty &&
              (!canCorrect ||
                  conflicts.map((alias) => alias.merchantId).toSet().length !=
                      1 ||
                  conflicts.any(
                    (alias) =>
                        alias.provenance !=
                            MerchantAliasProvenance.userConfirmed ||
                        !alias.id.value.startsWith('statement-alias.'),
                  ))) {
            throw const DomainValidationException(
              code: DomainErrorCode.invalidState,
              field: 'merchantAlias',
              message:
                  'This statement description is already mapped to another merchant.',
            );
          }
          aliasesToArchive.addAll(conflicts);
          if (merchantPatterns != null && canLearnRegex && expression != null) {
            final competing = allMerchants
                .expand((merchant) => merchant.normalizationPatterns)
                .where(
                  (rule) =>
                      rule.merchantId != selected &&
                      rule.kind == MerchantPatternKind.regex &&
                      rule.status == MerchantMatchingStatus.active &&
                      rule.provenance ==
                          MerchantAliasProvenance.userConfirmed &&
                      rule.paymentSourceId == paymentSourceId &&
                      matchesConfirmedMerchantRegex(rule.pattern, descriptor),
                )
                .toList();
            if (competing.any(
              (rule) => archivedOwners.contains(rule.merchantId),
            )) {
              throw const DomainValidationException(
                code: DomainErrorCode.invalidState,
                field: 'merchantAlias',
                message: 'This rule is reserved by an archived merchant.',
              );
            }
            if (canCorrect &&
                competing.isNotEmpty &&
                competing.map((rule) => rule.merchantId).toSet().length == 1 &&
                conflicts.every(
                  (alias) => alias.merchantId == competing.first.merchantId,
                ) &&
                competing.every(
                  (rule) =>
                      rule.id.value.startsWith('learned-regex.') &&
                      rule.pattern.toLowerCase() == expression.toLowerCase(),
                )) {
              patternsToArchive.addAll(competing);
            }
            patternToPersist = _learnMerchantPattern(
              allMerchants,
              selected,
              paymentSourceId,
              expression,
              descriptor,
              ignoredAliases: aliasesToArchive.map((value) => value.id).toSet(),
              ignoredPatterns: patternsToArchive
                  .map((value) => value.id)
                  .toSet(),
            );
          }
          final owned = existing
              .where((alias) => alias.merchantId == MerchantId(row.merchantId!))
              .firstOrNull;
          if (owned == null) {
            final now = clock.now();
            final archived = matchingAliases
                .where(
                  (alias) =>
                      alias.merchantId == selected &&
                      alias.status == MerchantMatchingStatus.archived &&
                      alias.provenance ==
                          MerchantAliasProvenance.userConfirmed &&
                      alias.id.value.startsWith('statement-alias.'),
                )
                .firstOrNull;
            // Reuse legacy learned identities when returning to an old owner.
            // A new identity belongs to the mapping, not the statement row.
            final aliasKey = [
              selected.value,
              normalized,
              if (paymentSourceId != null) paymentSourceId.value,
            ].map(Uri.encodeComponent).join('|');
            aliasToPersist = MerchantAlias(
              id:
                  archived?.id ??
                  MerchantAliasId('statement-alias.mapping.$aliasKey'),
              merchantId: selected,
              alias: archived?.alias ?? descriptor,
              normalizedAlias: archived?.normalizedAlias,
              provenance: MerchantAliasProvenance.userConfirmed,
              paymentSourceId: paymentSourceId,
              createdAt: archived?.createdAt ?? now,
              updatedAt: now,
            );
          } else {
            final alias = owned;
            if (alias.provenance != MerchantAliasProvenance.userConfirmed &&
                alias.provenance != MerchantAliasProvenance.manual) {
              aliasToPersist = MerchantAlias(
                id: alias.id,
                merchantId: alias.merchantId,
                alias: alias.alias,
                normalizedAlias: alias.normalizedAlias,
                paymentSourceId: alias.paymentSourceId,
                provenance: MerchantAliasProvenance.userConfirmed,
                status: alias.status,
                createdAt: alias.createdAt,
                updatedAt: clock.now(),
              );
            }
          }
        }
      }
      final normalized = normalizeMerchantName(_merchantDescriptor(row));
      final context = _withoutMerchantMappingPending(row.sourceContext);
      if (!rememberMapping || row.merchantId == null || normalized.isEmpty) {
        await _correct(
          _copy(
            row,
            status: row.status,
            sourceContext: context,
            clearSourceContext: context == null,
            updatedAt: _nextRowRevision(revision),
          ),
          expectedUpdatedAt: revision,
        );
        return;
      }
      if (merchantAliases == null) {
        throw const RepositoryException(
          RepositoryFailureCode.unavailable,
          'remember statement merchant mapping',
        );
      }
      final learningRepository = merchantAliases;
      if (learningRepository is! AtomicMerchantLearningRepository &&
          (aliasesToArchive.isNotEmpty ||
              patternsToArchive.isNotEmpty ||
              patternToPersist != null)) {
        throw const RepositoryException(
          RepositoryFailureCode.unavailable,
          'persist learned merchant ownership atomically',
        );
      }
      // Persist the correction and retry intent together before any alias or
      // repeated-row writes. Keep the intent until every step succeeds.
      final pending = _copy(
        row,
        status: row.status,
        sourceContext:
            '${context ?? 'Local extraction'}; merchantMappingPending',
        updatedAt: _nextRowRevision(revision),
      );
      await _correct(pending, expectedUpdatedAt: revision);
      // Keep the pending row as durable retry evidence, but commit all
      // merchant ownership changes as one transaction.
      if (learningRepository is AtomicMerchantLearningRepository) {
        await (learningRepository as AtomicMerchantLearningRepository)
            .commitConfirmedMapping(
              merchantId: MerchantId(row.merchantId!),
              paymentSourceId: paymentSourceId,
              descriptor: _merchantDescriptor(row),
              retiredAliases: aliasesToArchive,
              retiredPatterns: patternsToArchive,
              alias: aliasToPersist,
              pattern: patternToPersist,
              at: clock.now(),
            );
      } else if (aliasToPersist != null) {
        // A single alias write is already atomic in the legacy contract.
        await merchantAliases!.save(aliasToPersist);
      }
      final rows = List<StatementRow>.of(
        await statements.listRows(row.statementId),
      );
      for (final candidate in rows) {
        if (candidate.id == row.id ||
            (candidate.status != StatementRowStatus.pending &&
                candidate.status != StatementRowStatus.unresolved) ||
            candidate.dispositionReason == 'userCorrected' ||
            _merchantExplicitlySelected(candidate) ||
            _merchantExplicitlyCleared(candidate) ||
            _hasPendingMerchantMapping(candidate) ||
            normalizeMerchantName(_merchantDescriptor(candidate)) !=
                normalized) {
          continue;
        }
        if (await _merchantPaymentSourceId(candidate) != paymentSourceId) {
          continue;
        }
        final repository = switch (statements) {
          final StatementMerchantRecognitionRepository value => value,
          _ => throw const RepositoryException(
            RepositoryFailureCode.unavailable,
            'propagate statement merchant atomically',
          ),
        };
        final inferredContext = _withMerchantContextFlag(
          candidate.sourceContext,
          'merchantInferred',
          remove: const [
            'merchantExplicitlySelected',
            'merchantExplicitlyCleared',
          ],
        );
        if (candidate.merchantId == row.merchantId &&
            candidate.sourceContext == inferredContext) {
          continue;
        }
        // Merchant identity is not part of the duplicate key. Update only
        // merchant fields, preserving concurrent edits and duplicate state.
        await repository.compareAndSetInferredMerchant(
          statementId: candidate.statementId,
          rowId: candidate.id,
          expectedUpdatedAt: candidate.updatedAt,
          merchantId: row.merchantId,
          sourceContext: inferredContext,
          updatedAt: _nextRowRevision(candidate.updatedAt),
        );
      }
      if (merchantPatterns != null && canLearnRegex && expression != null) {
        // Reload persisted knowledge; the resolver owns precedence and conflict
        // checks. Do not touch explicit, pending-learning or finalized rows.
        await _recognizePersistedRows([
          for (final candidate in await statements.listRows(row.statementId))
            if (candidate.id != row.id &&
                _merchantRecognitionEligible(candidate) &&
                candidate.dispositionReason != 'userCorrected' &&
                !_merchantExplicitlySelected(candidate) &&
                !_merchantExplicitlyCleared(candidate) &&
                !_hasPendingMerchantMapping(candidate) &&
                matchesConfirmedMerchantRegex(
                  expression,
                  _merchantDescriptor(candidate),
                ) &&
                await _merchantPaymentSourceId(candidate) == paymentSourceId)
              candidate,
        ]);
      }
      await _persistCorrection(
        _copy(
          pending,
          status: pending.status,
          sourceContext: context,
          clearSourceContext: context == null,
          updatedAt: _nextRowRevision(pending.updatedAt),
        ),
        pending.updatedAt,
      );
    }),
  );

  MerchantNormalizationPattern? _learnMerchantPattern(
    List<Merchant> catalog,
    MerchantId selected,
    PaymentSourceId source,
    String expression,
    String descriptor, {
    required Set<MerchantAliasId> ignoredAliases,
    required Set<MerchantNormalizationPatternId> ignoredPatterns,
  }) {
    final pattern = compileConfirmedMerchantRegex(expression);
    if (pattern == null) return null;
    for (final merchant in catalog) {
      if (merchant.id == selected) continue;
      if (pattern.hasMatch(merchant.name) ||
          merchant.aliases.any(
            (alias) =>
                !ignoredAliases.contains(alias.id) &&
                alias.status == MerchantMatchingStatus.active &&
                alias.provenance != MerchantAliasProvenance.inferred &&
                (alias.paymentSourceId == null ||
                    alias.paymentSourceId == source) &&
                pattern.hasMatch(alias.alias),
          ) ||
          merchant.normalizationPatterns.any(
            (rule) =>
                !ignoredPatterns.contains(rule.id) &&
                rule.kind == MerchantPatternKind.regex &&
                rule.status == MerchantMatchingStatus.active &&
                rule.provenance == MerchantAliasProvenance.userConfirmed &&
                (rule.paymentSourceId == null ||
                    rule.paymentSourceId == source) &&
                matchesConfirmedMerchantRegex(rule.pattern, descriptor),
          )) {
        return null;
      }
    }
    final owner = catalog.singleWhere((value) => value.id == selected);
    final previous = owner.normalizationPatterns
        .where(
          (rule) =>
              rule.kind == MerchantPatternKind.regex &&
              rule.paymentSourceId == source &&
              rule.pattern.toLowerCase() == expression.toLowerCase(),
        )
        .firstOrNull;
    if (previous != null &&
        (previous.status == MerchantMatchingStatus.active ||
            !previous.id.value.startsWith('learned-regex.'))) {
      return null;
    }
    final now = clock.now();
    // Stable identity across retries; encoded components are unambiguous.
    final key = [
      selected.value,
      source.value,
      expression,
    ].map(Uri.encodeComponent).join('|');
    return MerchantNormalizationPattern(
      id: previous?.id ?? MerchantNormalizationPatternId('learned-regex.$key'),
      merchantId: selected,
      pattern: expression,
      kind: MerchantPatternKind.regex,
      paymentSourceId: source,
      provenance: MerchantAliasProvenance.userConfirmed,
      createdAt: previous?.createdAt ?? now,
      updatedAt: now,
    );
  }

  static bool _isEditableCorrectionStatus(StatementRowStatus status) =>
      status == StatementRowStatus.pending ||
      status == StatementRowStatus.unresolved ||
      status == StatementRowStatus.deferred ||
      status == StatementRowStatus.skipped;

  Future<StatementRow> _editableCorrectionRow(
    StatementRow row,
    DateTime expectedUpdatedAt,
  ) async {
    final current = (await statements.listRows(
      row.statementId,
    )).where((value) => value.id == row.id).firstOrNull;
    if (current == null ||
        !_isEditableCorrectionStatus(current.status) ||
        !_isEditableCorrectionStatus(row.status) ||
        current.updatedAt != expectedUpdatedAt) {
      throw const DomainValidationException(
        code: DomainErrorCode.invalidState,
        field: 'statementRow',
        message: 'The statement row has changed. Refresh before editing.',
      );
    }
    return current;
  }

  Future<void> _persistCorrection(
    StatementRow row,
    DateTime expectedUpdatedAt,
  ) async {
    final repository = statements;
    if (repository is StatementCorrectionRepository) {
      if (await (repository as StatementCorrectionRepository)
          .compareAndSetCorrection(
            row: row,
            expectedUpdatedAt: expectedUpdatedAt,
          )) {
        return;
      }
      throw const DomainValidationException(
        code: DomainErrorCode.invalidState,
        field: 'statementRow',
        message: 'The statement row has changed. Refresh before editing.',
      );
    }
    throw const RepositoryException(
      RepositoryFailureCode.unavailable,
      'persist statement correction atomically',
    );
  }

  Future<void> _correct(StatementRow row, {DateTime? expectedUpdatedAt}) async {
    final previous = (await statements.listRows(
      row.statementId,
    )).where((value) => value.id == row.id).firstOrNull;
    await _invalidateAnalysis();
    if (expectedUpdatedAt == null) {
      await statements.updateRow(row);
    } else {
      await _persistCorrection(row, expectedUpdatedAt);
    }
    if (previous == null) {
      return;
    }
    final previousHasDuplicateFacts =
        previous.amount != null &&
        previous.currency != null &&
        previous.transactionDate != null &&
        _canonicalDirection(previous) != null;
    final currentHasDuplicateFacts =
        row.amount != null &&
        row.currency != null &&
        row.transactionDate != null &&
        _canonicalDirection(row) != null;
    final previousKey = previousHasDuplicateFacts
        ? _duplicateKeyForRow(previous)
        : null;
    final currentKey = currentHasDuplicateFacts
        ? _duplicateKeyForRow(row)
        : null;
    // The persisted group is durable recovery evidence even when a prior
    // attempt already wrote the corrected row before duplicate repair failed.
    for (final group in await duplicateGroups.list()) {
      if (group.duplicateKey == currentKey ||
          !group.statementRows.any(
            (value) =>
                value.statementId == row.statementId && value.rowId == row.id,
          )) {
        continue;
      }
      final remaining = group.statementRows
          .where(
            (value) =>
                value.statementId != row.statementId || value.rowId != row.id,
          )
          .toList();
      if (remaining.isEmpty &&
          group.transactionIds.length < 2 &&
          group.isUnresolved) {
        await duplicateGroups.remove(group.id);
      } else {
        await duplicateGroups.save(
          DuplicateCandidateGroup(
            id: group.id,
            transactionIds: group.transactionIds,
            duplicateKey: group.duplicateKey,
            status: group.status,
            selectedTransactionId: group.selectedTransactionId,
            statementRows: remaining,
            integrityIssue: group.integrityIssue,
            createdAt: group.createdAt,
            updatedAt: clock.now(),
          ),
        );
      }
    }
    if (previousKey != null && previousKey != currentKey) {
      await _repairDuplicateReview(previous, removeStatementReference: true);
    }
    if (currentKey != null && row.status == StatementRowStatus.unresolved) {
      final activeIds = await duplicateGroups.findActiveTransactionIdsForKey(
        currentKey,
      );
      if (activeIds.isNotEmpty) {
        await _repairDuplicateReview(
          row,
          pendingStatementRows: [
            DuplicateCandidateStatementRow(
              statementId: row.statementId,
              rowId: row.id,
            ),
          ],
        );
      }
    }
  }

  Future<ApplicationResult<List<ReconciliationMatchCandidate>>> likelyMatches(
    StatementRow row,
    String paymentSourceId, {
    bool linkableOnly = false,
  }) => _runExclusive(
    () => runApplication('cross-check statement row', () async {
      if (row.amount == null ||
          row.currency == null ||
          row.transactionDate == null ||
          _canonicalDirection(row) == null) {
        return const [];
      }
      final resolved = await _resolveMerchantForAssessment(row);
      final matches = _rankCanonicalStatementCandidates(
        resolved,
        paymentSourceId,
        await _statementCandidateContext(),
      );
      if (!linkableOnly) return matches;
      final occupied = await _occupiedStatementTargets(
        matches.map((candidate) => candidate.transaction.id).toSet(),
        withinStatement: row.statementId,
      );
      return List.unmodifiable(
        matches.where(
          (candidate) => !occupied.contains(candidate.transaction.id),
        ),
      );
    }),
  );

  List<ReconciliationMatchCandidate> _rankCanonicalStatementCandidates(
    StatementRow row,
    String paymentSourceId,
    _StatementCandidateContext context,
  ) {
    final matches = {
      for (final match in _rankStatementCandidates(
        row,
        paymentSourceId,
        context.selection.transactions,
      ))
        match.transaction.id: match,
    };
    if (context.linkedPayments.isEmpty) {
      return List.unmodifiable(matches.values);
    }
    for (final receipt in _rankStatementCandidates(
      row,
      paymentSourceId,
      context.suppressedReceipts,
    )) {
      final payment = context.linkedPayments[receipt.transaction.id];
      if (payment == null ||
          !_isCompatibleStatementTarget(row, paymentSourceId, payment) ||
          payment.paymentSourceId?.value !=
              (row.paymentSourceId ?? paymentSourceId)) {
        continue;
      }
      matches.putIfAbsent(
        payment.id.value,
        () => ReconciliationMatchCandidate(
          transaction: TransactionDto.fromDomain(payment),
          assessment: ReconciliationAssessment(
            score: receipt.assessment.score,
            reasons: const [],
            conflicts: const ['transaction date differs'],
          ),
        ),
      );
    }
    return List.unmodifiable(matches.values);
  }

  List<ReconciliationMatchCandidate> _rankStatementCandidates(
    StatementRow row,
    String paymentSourceId,
    List<Transaction> candidates,
  ) {
    if (candidates.isEmpty) return const [];
    final source = row.paymentSourceId ?? paymentSourceId;
    final amount = Money(
      amount: DecimalValue.parse(row.amount!),
      currency: CurrencyCode(row.currency!),
    );
    final purchaseDate = row.transactionDate!.toIso8601String().substring(
      0,
      10,
    );
    final postingDate = row.postingDate?.toIso8601String().substring(0, 10);
    Transaction evidenceAt(String date) => Transaction(
      id: TransactionId('__statement_match__'),
      timing: const UnknownTransactionTime(
        UnknownTransactionTimeReason.unknown,
      ),
      money: amount,
      direction: _directionForRow(row),
      sourceType: TransactionSourceType.import,
      transactionDate: date,
      rawCounterparty:
          row.merchantDescriptor ?? row.description ?? row.originalText,
      merchantId: row.merchantId == null ? null : MerchantId(row.merchantId!),
      paymentSourceId: PaymentSourceId(source),
      provenance: [
        Provenance(
          id: ProvenanceId('__statement_match_provenance__'),
          sourceType: ProvenanceSourceType.import,
          capturedAt: row.createdAt,
          originalRepresentation: 'statement match input',
        ),
      ],
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
    final purchase = evidenceAt(purchaseDate);
    final posting = postingDate == null || postingDate == purchaseDate
        ? null
        : evidenceAt(postingDate);
    final matches = <ReconciliationMatchCandidate>[];
    for (final transaction in candidates) {
      if (!_isCompatibleStatementTarget(row, source, transaction) ||
          transaction.transactionDate == null ||
          (transaction.paymentSourceId == null &&
              transaction.sourceType !=
                  TransactionSourceType.evidenceCapture)) {
        continue;
      }
      var assessment = ReconciliationMatcher.assess(purchase, transaction);
      if (assessment.conflicts.contains('transaction date differs') &&
          posting != null) {
        final postingAssessment = ReconciliationMatcher.assess(
          posting,
          transaction,
        );
        if (!postingAssessment.conflicts.contains('transaction date differs')) {
          assessment = ReconciliationAssessment(
            score: postingAssessment.score,
            reasons: postingAssessment.reasons,
            conflicts: [
              ...postingAssessment.conflicts,
              'transaction date differs',
            ],
          );
        } else {
          continue;
        }
      } else if (assessment.conflicts.contains('transaction date differs')) {
        continue;
      }
      if (assessment.score < ReconciliationPolicy.candidateMinimumScore ||
          (transaction.money != amount &&
              (!assessment.reasons.contains(
                    'amount is within 10% (possible tip or adjustment)',
                  ) ||
                  assessment.conflicts.contains('merchant text differs')))) {
        continue;
      }
      if (transaction.paymentSourceId == null) {
        assessment = ReconciliationAssessment(
          score: assessment.score,
          reasons: assessment.reasons,
          conflicts: [...assessment.conflicts, 'payment source differs'],
        );
      }
      matches.add(
        ReconciliationMatchCandidate(
          transaction: TransactionDto.fromDomain(transaction),
          assessment: assessment,
        ),
      );
    }
    matches.sort((a, b) {
      final byScore = b.assessment.score.compareTo(a.assessment.score);
      return byScore == 0
          ? a.transaction.id.compareTo(b.transaction.id)
          : byScore;
    });
    return List.unmodifiable(matches);
  }

  Future<_StatementCandidateContext> _statementCandidateContext() async {
    final source = await transactions.listAll();
    final links = await reconciliationLinks?.listAll() ?? const [];
    final receiptCandidates = await reconciliationCandidates?.listAll();
    final selection = selectCanonicalTransactions(
      source: source,
      links: links,
      reconciliationCandidates: receiptCandidates,
      duplicateGroups: await duplicateGroups.list(),
    );
    final canonicalIds = selection.transactions
        .map((value) => value.id)
        .toSet();
    final linkedReceiptIds = selection.validReconciliationLinks
        .map((value) => value.receiptTransactionId)
        .toSet();
    final canonical = {
      for (final value in selection.transactions) value.id: value,
    };
    final linkedPayments = <String, Transaction>{};
    for (final link in selection.validReconciliationLinks) {
      final payment = canonical[link.paymentTransactionId];
      if (payment != null &&
          !canonicalIds.contains(link.receiptTransactionId)) {
        linkedPayments[link.receiptTransactionId.value] = payment;
      }
    }
    return (
      selection: selection,
      linkedPayments: linkedPayments,
      suppressedReceipts: source
          .where(
            (value) =>
                linkedReceiptIds.contains(value.id) &&
                !canonicalIds.contains(value.id),
          )
          .toList(),
    );
  }

  Future<ApplicationResult<void>> link(
    StatementRow row,
    String transactionId,
  ) => _runExclusive(
    () => runApplication('link statement row', () async {
      final statement = await statements.findStatement(row.statementId);
      if (statement == null) {
        throw const RepositoryException(
          RepositoryFailureCode.notFound,
          'link statement row: statement',
        );
      }
      final persisted = (await statements.listRows(
        row.statementId,
      )).where((value) => value.id == row.id).firstOrNull;
      final resolvedRow = await _resolveMerchantForAssessment(persisted ?? row);
      if (_hasPendingMerchantMapping(resolvedRow)) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'complete merchant mapping before confirming statement row',
        );
      }
      if (_isPaymentRow(resolvedRow)) {
        _invalidSettlement('A card payment must link to a payment settlement.');
      }
      final alreadyLinked =
          persisted?.status == StatementRowStatus.linked &&
          persisted?.transactionId == transactionId;
      if (!alreadyLinked) {
        final target = await transactions.findById(
          TransactionId(transactionId),
        );
        if (target == null ||
            !(await _statementCandidateContext()).selection.transactions.any(
              (value) => value.id == target.id,
            ) ||
            !_isCompatibleStatementTarget(
              resolvedRow,
              statement.paymentSourceId,
              target,
            )) {
          throw const RepositoryException(
            RepositoryFailureCode.constraint,
            'incompatible statement transaction',
          );
        }
      }
      if (persisted?.status == StatementRowStatus.linked && !alreadyLinked) {
        throw const DomainValidationException(
          code: DomainErrorCode.invalidState,
          field: 'transactionId',
          message:
              'The statement row is already linked to another transaction.',
        );
      }
      if (!alreadyLinked &&
          (await _occupiedStatementTargets({
            transactionId,
          }, withinStatement: row.statementId)).isNotEmpty) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'statement transaction already linked',
        );
      }
      final linked = alreadyLinked
          ? persisted!
          : _copy(
              row,
              status: StatementRowStatus.linked,
              transactionId: transactionId,
              dispositionReason: 'linkExisting$_pendingFollowup',
              updatedAt: clock.now(),
            );
      await _invalidateAnalysis();
      if (!alreadyLinked) await workflow.linkRow(linked);
      await _completeConfirmedRow(statement, linked);
    }),
  );

  Future<ApplicationResult<TransactionDto>> save(
    StatementRow row,
    String paymentSourceId, {
    bool allowCreateNew = false,
  }) => _runExclusive(
    () => runApplication('save statement row', () async {
      final statement = await statements.findStatement(row.statementId);
      if (statement == null) {
        throw const RepositoryException(
          RepositoryFailureCode.notFound,
          'save statement row: statement',
        );
      }
      if ((statement.paymentSourceId != null &&
              statement.paymentSourceId != paymentSourceId) ||
          (row.paymentSourceId != null &&
              row.paymentSourceId != paymentSourceId)) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'save transaction for the assigned statement payment source',
        );
      }
      if ((row.status == StatementRowStatus.saved ||
              row.status == StatementRowStatus.linked) &&
          row.transactionId != null) {
        final existing = await transactions.findById(
          TransactionId(row.transactionId!),
        );
        if (existing != null) {
          await _invalidateAnalysis();
          await _completeConfirmedRow(statement, row);
          return TransactionDto.fromDomain(existing);
        }
      }
      var distinctFromConsolidation = false;
      if (row.amount != null &&
          row.currency != null &&
          row.transactionDate != null &&
          _canonicalDirection(row) != null) {
        final key = _duplicateKeyForRow(row).canonical;
        distinctFromConsolidation = (await _consolidatedStatementKeys())
            .contains(key);
        if (distinctFromConsolidation && !allowCreateNew) {
          throw const RepositoryException(
            RepositoryFailureCode.constraint,
            'confirm a separate purchase before changing statement reconciliation',
          );
        }
      }
      final prepared = await _prepareTransaction(
        row,
        paymentSourceId,
        allowCreateNew: allowCreateNew,
      );
      final transaction = prepared.value;
      final now = transaction.updatedAt;
      final transactionId = transaction.id.value;
      final savedRow = _copy(
        row,
        status: StatementRowStatus.saved,
        transactionId: transactionId,
        dispositionReason: distinctFromConsolidation
            ? '${DuplicateTransactionKey.fromTransactionFacts(transaction)!.distinctStatementDisposition}$_pendingFollowup'
            : 'createNew${allowCreateNew ? _pendingKeepBoth : _pendingFollowup}',
        updatedAt: now,
      );
      await _invalidateAnalysis();
      await workflow.saveRowTransaction(savedRow, transaction);
      await _completeConfirmedRow(statement, savedRow);
      final dto = TransactionDto.fromDomain(transaction);
      return TransactionDto(
        id: dto.id,
        amount: dto.amount,
        currency: dto.currency,
        direction: dto.direction,
        status: dto.status,
        reviewState: dto.reviewState,
        createdAt: dto.createdAt,
        updatedAt: dto.updatedAt,
        occurredAt: dto.occurredAt,
        transactionDate: dto.transactionDate,
        timeZoneId: dto.timeZoneId,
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
        classificationProposal: prepared.proposal,
      );
    }),
  );

  AttachmentLink? _statementAttachment(
    FinancialStatement statement,
    String transactionId,
  ) => evidence == null
      ? null
      : AttachmentLink(
          id: AttachmentLinkId(
            'statement-attachment-${statement.id}-$transactionId',
          ),
          transactionId: TransactionId(transactionId),
          evidenceId: EvidenceId(statement.evidenceId),
          createdAt: clock.now(),
        );

  Future<void> _linkStatementEvidence(
    FinancialStatement statement,
    String transactionId,
  ) async {
    final attachment = _statementAttachment(statement, transactionId);
    if (attachment != null) await evidence!.link(attachment);
  }

  static const _pendingFollowup = '|pendingStatementFollowup';
  static const _pendingKeepBoth = '|pendingStatementKeepBoth';

  static String? _pendingRowSuffix(StatementRow row) {
    final disposition = row.dispositionReason;
    if (disposition?.endsWith(_pendingKeepBoth) ?? false) {
      return _pendingKeepBoth;
    }
    if (disposition?.endsWith(_pendingFollowup) ?? false) {
      return _pendingFollowup;
    }
    return null;
  }

  Future<void> _completeConfirmedRow(
    FinancialStatement statement,
    StatementRow row,
  ) async {
    final suffix = _pendingRowSuffix(row);
    await _linkStatementEvidence(statement, row.transactionId!);
    await _repairDuplicateReview(
      row,
      resolvedStatus: suffix == _pendingKeepBoth
          ? DuplicateCandidateGroupStatus.keepBoth
          : null,
    );
    if (suffix != null) {
      final disposition = row.dispositionReason!;
      await statements.updateRow(
        _copy(
          row,
          status: row.status,
          dispositionReason: disposition.substring(
            0,
            disposition.length - suffix.length,
          ),
          updatedAt: clock.now(),
        ),
      );
    }
  }

  Future<ApplicationResult<Set<String>>> missingStatementEvidence(
    FinancialStatement statement,
    List<StatementRow> rows,
  ) => _runExclusive(
    () => runApplication('check confirmed statement evidence', () async {
      final repository = evidence;
      final missing = <String>{};
      for (final row in rows) {
        final transactionId = row.transactionId;
        if (transactionId == null ||
            (row.status != StatementRowStatus.saved &&
                row.status != StatementRowStatus.linked)) {
          continue;
        }
        if (_pendingRowSuffix(row) != null) {
          missing.add(row.id);
          continue;
        }
        if (repository == null) continue;
        final attachments = await repository.listForTransaction(
          TransactionId(transactionId),
        );
        if (!attachments.any((item) => item.id.value == statement.evidenceId)) {
          missing.add(row.id);
        }
      }
      return Set.unmodifiable(missing);
    }),
  );

  Future<ApplicationResult<void>> repairConfirmedStatementRow(
    String statementId,
    String rowId,
  ) => _runExclusive(
    () => runApplication('repair confirmed statement evidence', () async {
      final statement = await statements.findStatement(statementId);
      final row = (await statements.listRows(
        statementId,
      )).where((value) => value.id == rowId).firstOrNull;
      final transactionId = row?.transactionId;
      if (statement == null ||
          row == null ||
          transactionId == null ||
          (row.status != StatementRowStatus.saved &&
              row.status != StatementRowStatus.linked)) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'repair evidence for a confirmed statement row',
        );
      }
      await _completeConfirmedRow(statement, row);
    }),
  );

  Future<_PreparedStatementTransaction> _prepareTransaction(
    StatementRow row,
    String paymentSourceId, {
    required bool allowCreateNew,
  }) async {
    // Import Data and individual Save use the same persisted alias resolution
    // as review assessment. This enriches only the transaction being created;
    // it never mutates prior canonical transactions.
    row = await _resolveMerchantForAssessment(row);
    if (_hasPendingMerchantMapping(row) || await _hasAmbiguousMerchant(row)) {
      throw const RepositoryException(
        RepositoryFailureCode.constraint,
        'complete merchant mapping before confirming statement row',
      );
    }
    if (row.amount == null ||
        row.currency == null ||
        row.transactionDate == null ||
        _canonicalDirection(row) == null) {
      throw const DomainValidationException(
        code: DomainErrorCode.invalidState,
        field: 'statementRow',
        message: 'A date, amount, currency, and direction are required.',
      );
    }
    if (!allowCreateNew) {
      final strict = await duplicates(
        row,
        excludeTransactionId: _transactionIdForRow(row),
      );
      if (strict is! ApplicationSuccess<DuplicateTransactionCheckResult> ||
          strict.value.candidates.isNotEmpty) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'verify statement duplicates before saving a separate purchase',
        );
      }
      final matches = await likelyMatches(row, paymentSourceId);
      if (matches is ApplicationFailure<List<ReconciliationMatchCandidate>>) {
        throw const RepositoryException(
          RepositoryFailureCode.unavailable,
          'verify statement row candidates before import',
        );
      }
      if (matches case ApplicationSuccess<List<ReconciliationMatchCandidate>>(
        value: final values,
      ) when values.isNotEmpty) {
        throw const DomainValidationException(
          code: DomainErrorCode.invalidState,
          field: 'statementRow',
          message:
              'A likely existing transaction requires an explicit decision.',
        );
      }
    }
    final now = clock.now();
    final transactionId = _transactionIdForRow(row);
    final proposalResult = classifier == null || _merchantExplicitlyCleared(row)
        ? null
        : await classifier!.call(
            merchantId: row.merchantId == null
                ? null
                : MerchantId(row.merchantId!),
            description: row.description ?? row.originalText,
            excludeTransactionId: TransactionId(transactionId),
          );
    final proposal =
        proposalResult is ApplicationSuccess<ClassificationProposal>
        ? proposalResult.value
        : null;
    final authoritativeMerchantId = row.merchantId == null
        ? null
        : MerchantId(row.merchantId!);
    final transaction = Transaction(
      id: TransactionId(transactionId),
      timing: const UnknownTransactionTime(
        UnknownTransactionTimeReason.unknown,
      ),
      money: Money(
        amount: DecimalValue.parse(row.amount!),
        currency: CurrencyCode(row.currency!),
      ),
      direction: _directionForRow(row),
      sourceType: TransactionSourceType.import,
      transactionDate: row.transactionDate!.toIso8601String().substring(0, 10),
      description: row.description,
      rawCounterparty: row.originalText,
      paymentSourceId: PaymentSourceId(row.paymentSourceId ?? paymentSourceId),
      merchantId: authoritativeMerchantId,
      categoryId: row.categoryId == null
          ? proposal?.categoryId
          : CategoryId(row.categoryId!),
      subcategoryId: row.subcategoryId == null && row.categoryId == null
          ? proposal?.subcategoryId
          : row.subcategoryId == null
          ? null
          : CategoryId(row.subcategoryId!),
      tagIds: row.tagIds.map(TagId.new).toList(growable: false),
      externalReference: 'statement-row:${row.id}',
      provenance: [
        Provenance(
          id: ProvenanceId('statement-provenance-${row.id}'),
          sourceType: ProvenanceSourceType.import,
          capturedAt: now,
          sourceId: row.statementId,
          originalRepresentation: row.originalText,
        ),
      ],
      reviewIssues: [
        if (_needsStatementConfidenceReview(row))
          ReviewIssue(
            id: ReviewIssueId('statement-confidence-${row.id}'),
            transactionId: TransactionId(transactionId),
            reason: ReviewIssueReason.uncertain,
            detail: 'We were not confident reading this statement row.',
            createdAt: now,
          )
        else if (row.status == StatementRowStatus.unresolved)
          ReviewIssue(
            id: ReviewIssueId('statement-unresolved-${row.id}'),
            transactionId: TransactionId(transactionId),
            reason: ReviewIssueReason.uncertain,
            detail: row.reviewReason?.trim().isNotEmpty == true
                ? row.reviewReason!
                : 'This statement row still needs review.',
            createdAt: now,
          ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    final ruleClassified = applyRules == null
        ? transaction
        : await applyRules!(transaction);
    final classified = ruleClassified.merchantId == authoritativeMerchantId
        ? ruleClassified
        : ruleClassified.assignMerchant(authoritativeMerchantId, now);
    final resolved = await synchronizeMerchantReviewIssueBestEffort(
      classified,
      now,
      merchantRepository: merchants,
      paymentSources: paymentSources,
    );
    return _PreparedStatementTransaction(value: resolved, proposal: proposal);
  }

  Future<bool> _repairDuplicateReview(
    StatementRow row, {
    Iterable<String>? candidateTransactionIds,
    Iterable<DuplicateCandidateStatementRow> pendingStatementRows = const [],
    DuplicateCandidateGroupStatus? resolvedStatus,
    bool removeStatementReference = false,
  }) async {
    final key = _duplicateKeyForRow(row);
    final id = 'duplicate:${key.canonical}';
    final existing = (await duplicateGroups.list())
        .where((group) => group.id == id)
        .firstOrNull;
    final activeTransactionIds = await duplicateGroups
        .findActiveTransactionIdsForKey(key);
    final transactionIds = <TransactionId>{
      ...?existing?.transactionIds,
      ...activeTransactionIds.where(
        (id) =>
            id.value != row.transactionId ||
            (row.dispositionReason != key.distinctStatementDisposition &&
                row.dispositionReason !=
                    '${key.distinctStatementDisposition}$_pendingFollowup'),
      ),
    }.toList()..sort((left, right) => left.value.compareTo(right.value));
    final persistedStatementRows = existing?.statementRows ?? const [];
    final statementRowsById = <String, DuplicateCandidateStatementRow>{};
    for (final value in [...persistedStatementRows, ...pendingStatementRows]) {
      if (value.statementId == row.statementId && value.rowId == row.id) {
        final keep =
            !removeStatementReference &&
            (row.status == StatementRowStatus.unresolved ||
                pendingStatementRows.isNotEmpty);
        if (!keep) continue;
      }
      final previous = statementRowsById[value.canonical];
      statementRowsById[value.canonical] = DuplicateCandidateStatementRow(
        statementId: value.statementId,
        rowId: value.rowId,
        candidateTransactionIds: {
          ...?previous?.candidateTransactionIds,
          ...value.candidateTransactionIds,
          if (value.statementId == row.statementId && value.rowId == row.id)
            ...?candidateTransactionIds?.map(TransactionId.new),
        }.toList(),
      );
    }
    final statementRows = statementRowsById.values.toList(growable: false);
    if (transactionIds.length < 2 && statementRows.isEmpty) {
      if (existing?.isUnresolved ?? false) await duplicateGroups.remove(id);
      return false;
    }
    final transactionMembershipUnchanged =
        existing != null &&
        _sameTransactionIds(existing.transactionIds, transactionIds);
    final decision =
        resolvedStatus != null &&
            existing?.status != DuplicateCandidateGroupStatus.consolidated &&
            statementRows.isEmpty
        ? resolvedStatus
        : null;
    final status =
        decision ??
        (transactionMembershipUnchanged
            ? existing.status
            : DuplicateCandidateGroupStatus.unresolved);
    final now = clock.now();
    await duplicateGroups.save(
      DuplicateCandidateGroup(
        id: id,
        transactionIds: transactionIds,
        duplicateKey: key,
        status: status,
        selectedTransactionId:
            transactionMembershipUnchanged && decision == null
            ? existing.selectedTransactionId
            : null,
        statementRows: statementRows,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
      ),
    );
    return statementRows.isNotEmpty;
  }

  Future<List<String>> _candidateTransactionIdsForRow(StatementRow row) async {
    final reference = '${row.statementId}:${row.id}';
    for (final group in await duplicateGroups.list()) {
      if (group.statementRows.any((value) => value.canonical == reference)) {
        return group.transactionIds.map((value) => value.value).toList();
      }
    }
    return const [];
  }

  Future<ApplicationResult<T>> _runExclusive<T>(
    Future<ApplicationResult<T>> Function() operation,
  ) {
    final gate = consistencyGate;
    return gate == null ? operation() : gate.runExclusive(operation);
  }

  Future<void> _invalidateAnalysis() async {
    final invalidation = invalidateAnalysis;
    if (invalidation == null) return;
    final result = await invalidation(
      AnalysisInvalidationReason.duplicateDecisionChanged,
      clock.now(),
    );
    if (result is ApplicationFailure<void>) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'invalidate analysis after statement duplicate decision',
      );
    }
  }

  Future<void> _removeStatementDuplicateReferences(String statementId) async {
    for (final group in await duplicateGroups.list()) {
      final remaining = group.statementRows
          .where((row) => row.statementId != statementId)
          .toList(growable: false);
      if (remaining.length == group.statementRows.length) continue;
      if (remaining.isEmpty && group.transactionIds.length < 2) {
        await duplicateGroups.remove(group.id);
        continue;
      }
      await duplicateGroups.save(
        DuplicateCandidateGroup(
          id: group.id,
          transactionIds: group.transactionIds,
          duplicateKey: group.duplicateKey,
          status: group.status,
          selectedTransactionId: group.selectedTransactionId,
          statementRows: remaining,
          integrityIssue: group.integrityIssue,
          createdAt: group.createdAt,
          updatedAt: clock.now(),
        ),
      );
    }
  }

  static bool _sameTransactionIds(
    List<TransactionId> left,
    List<TransactionId> right,
  ) {
    if (left.length != right.length) return false;
    final a = left.map((value) => value.value).toList()..sort();
    final b = right.map((value) => value.value).toList()..sort();
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  Future<void> _markStatementException(StatementRow row, String reason) =>
      statements.updateRow(_statementException(row, reason));

  StatementRow _statementException(StatementRow row, String reason) => _copy(
    row,
    status: StatementRowStatus.unresolved,
    reviewReason: reason,
    dispositionReason: row.dispositionReason == 'userCorrected'
        ? row.dispositionReason
        : 'needsReview',
    updatedAt: clock.now(),
  );

  static String _transactionIdForRow(StatementRow row) =>
      'statement-${row.statementId}-${row.id}';

  static DuplicateTransactionKey _duplicateKeyForRow(StatementRow row) =>
      DuplicateTransactionKey(
        transactionDate: row.transactionDate!.toIso8601String().substring(
          0,
          10,
        ),
        amount: DecimalValue.parse(row.amount!),
        currency: row.currency!.trim().toUpperCase(),
        direction: _directionForRow(row).name,
      );

  static Set<String> _sameBatchDuplicateRowIds(Iterable<StatementRow> rows) {
    final rowsByDuplicateKey = <String, List<String>>{};
    for (final row in rows) {
      if (row.status == StatementRowStatus.unresolved &&
          row.reviewReason != 'statementDuplicateCandidate') {
        continue;
      }
      if (row.amount == null ||
          row.currency == null ||
          row.transactionDate == null ||
          _canonicalDirection(row) == null) {
        continue;
      }
      final key = _duplicateKeyForRow(row);
      rowsByDuplicateKey.putIfAbsent(key.canonical, () => []).add(row.id);
    }
    return rowsByDuplicateKey.values
        .where((ids) => ids.length > 1)
        .expand((ids) => ids)
        .toSet();
  }

  static StatementRow _copy(
    StatementRow row, {
    required StatementRowStatus status,
    String? transactionId,
    String? sourceContext,
    String? sourceReferenceId,
    String? reviewReason,
    String? dispositionReason,
    StatementRowStatus? statusBeforeSkip,
    bool clearStatusBeforeSkip = false,
    bool clearTransactionId = false,
    bool clearSourceReference = false,
    bool clearSourceContext = false,
    required DateTime updatedAt,
  }) => StatementRow(
    id: row.id,
    statementId: row.statementId,
    position: row.position,
    originalText: row.originalText,
    transactionDate: row.transactionDate,
    postingDate: row.postingDate,
    description: row.description,
    merchantDescriptor: row.merchantDescriptor,
    amount: row.amount,
    currency: row.currency,
    direction: row.direction,
    kind: row.kind,
    confidence: row.confidence,
    sourceContext: clearSourceContext
        ? null
        : sourceContext ?? row.sourceContext,
    status: status,
    transactionId: clearTransactionId
        ? null
        : transactionId ?? row.transactionId,
    merchantId: row.merchantId,
    categoryId: row.categoryId,
    subcategoryId: row.subcategoryId,
    tagIds: row.tagIds,
    paymentSourceId: row.paymentSourceId,
    sourceReferenceId: clearSourceReference
        ? null
        : sourceReferenceId ?? row.sourceReferenceId,
    reviewReason: reviewReason ?? row.reviewReason,
    dispositionReason: dispositionReason ?? row.dispositionReason,
    statusBeforeSkip: clearStatusBeforeSkip
        ? null
        : statusBeforeSkip ?? row.statusBeforeSkip,
    createdAt: row.createdAt,
    updatedAt: updatedAt,
  );

  static StatementRow _copyWithInferredMerchant(
    StatementRow row,
    String? merchantId, {
    DateTime? updatedAt,
  }) => StatementRow(
    id: row.id,
    statementId: row.statementId,
    position: row.position,
    originalText: row.originalText,
    transactionDate: row.transactionDate,
    postingDate: row.postingDate,
    description: row.description,
    merchantDescriptor: row.merchantDescriptor,
    amount: row.amount,
    currency: row.currency,
    direction: row.direction,
    kind: row.kind,
    confidence: row.confidence,
    sourceContext: _withMerchantContextFlag(
      row.sourceContext,
      'merchantInferred',
      remove: const ['merchantExplicitlySelected', 'merchantExplicitlyCleared'],
    ),
    status: row.status,
    transactionId: row.transactionId,
    merchantId: merchantId,
    categoryId: row.categoryId,
    subcategoryId: row.subcategoryId,
    tagIds: row.tagIds,
    paymentSourceId: row.paymentSourceId,
    sourceReferenceId: row.sourceReferenceId,
    reviewReason: row.reviewReason,
    dispositionReason: row.dispositionReason,
    statusBeforeSkip: row.statusBeforeSkip,
    createdAt: row.createdAt,
    updatedAt: updatedAt ?? row.updatedAt,
  );

  DateTime _nextRowRevision(DateTime current) {
    final now = clock.now();
    return now.isAfter(current)
        ? now
        : current.add(const Duration(microseconds: 1));
  }

  static bool _merchantRecognitionEligible(StatementRow row) =>
      row.status == StatementRowStatus.pending ||
      row.status == StatementRowStatus.unresolved;

  /// The descriptor is independent from editable description and full source
  /// text. Historic rows without captured descriptors do not establish aliases.
  static String _merchantDescriptor(StatementRow row) =>
      row.merchantDescriptor?.trim().isNotEmpty == true
      ? row.merchantDescriptor!.trim()
      : '';

  static bool _merchantExplicitlyCleared(StatementRow row) =>
      row.merchantId == null &&
      _hasMerchantContextFlag(row.sourceContext, 'merchantExplicitlyCleared');

  static bool _merchantExplicitlySelected(StatementRow row) =>
      row.merchantId != null &&
      (_hasMerchantContextFlag(
            row.sourceContext,
            'merchantExplicitlySelected',
          ) ||
          (row.dispositionReason == 'userCorrected' &&
              !_hasMerchantContextFlag(row.sourceContext, 'merchantInferred')));

  static bool _hasPendingMerchantMapping(StatementRow row) =>
      _hasMerchantContextFlag(row.sourceContext, 'merchantMappingPending');

  static String? _withoutMerchantMappingPending(String? sourceContext) {
    final parts = _merchantContextParts(sourceContext)
      ..remove('merchantMappingPending');
    return parts.isEmpty ? null : parts.join('; ');
  }

  static bool _hasMerchantContextFlag(String? sourceContext, String flag) =>
      _merchantContextParts(sourceContext).contains(flag);

  static Set<String> _merchantContextParts(String? sourceContext) => {
    for (final part in sourceContext?.split(';') ?? const <String>[])
      if (part.trim().isNotEmpty) part.trim(),
  };

  static String _withMerchantContextFlag(
    String? sourceContext,
    String flag, {
    Iterable<String> remove = const [],
  }) {
    final parts = _merchantContextParts(sourceContext)..removeAll(remove);
    parts.add(flag);
    return parts.join('; ');
  }

  static bool _isPaymentRow(StatementRow row) =>
      row.kind == StatementRowKind.payment ||
      row.direction == TransactionDirection.transfer.name;

  static TransactionDirection? _canonicalDirection(StatementRow row) {
    if (_isPaymentRow(row)) return null;
    return switch (row.direction) {
      'income' => TransactionDirection.income,
      'refund' => TransactionDirection.refund,
      'expense' => TransactionDirection.expense,
      _ => null,
    };
  }

  static TransactionDirection _directionForRow(StatementRow row) =>
      _canonicalDirection(row) ??
      (throw const DomainValidationException(
        code: DomainErrorCode.invalidState,
        field: 'direction',
        message:
            'This statement row requires a supported transaction direction.',
      ));
}
