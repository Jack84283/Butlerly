import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import '../result/application_result.dart';
import 'classification_use_cases.dart';

const merchantReviewIssuePrefix = 'merchant-review:';

String merchantEvidenceForValues({
  String? rawCounterparty,
  String? description,
}) => description?.trim().isNotEmpty == true
    ? description!.trim()
    : rawCounterparty?.trim() ?? '';

String merchantEvidenceFor(Transaction transaction) =>
    merchantEvidenceForValues(
      rawCounterparty: transaction.rawCounterparty,
      description: transaction.description,
    );

/// Keeps the persisted merchant-review issue aligned with deterministic
/// merchant evidence. This does not perform fuzzy matching or mutate a
/// transaction's merchant assignment.
Transaction synchronizeMerchantReviewIssue(
  Transaction transaction,
  DateTime at, {
  Iterable<Merchant> merchants = const [],
  bool allowScopedRegex = true,
}) {
  final issueId = ReviewIssueId(
    '$merchantReviewIssuePrefix${transaction.id.value}',
  );
  final existing = transaction.reviewIssues
      .where((issue) => issue.id == issueId)
      .firstOrNull;
  final usableEvidence = normalizeMerchantName(
    merchantEvidenceFor(transaction),
  ).isNotEmpty;
  final primaryEvidence = merchantEvidenceFor(transaction);
  final alternateEvidence = transaction.rawCounterparty?.trim() ?? '';
  bool ambiguous(String evidence) => hasAmbiguousMerchantOwnership(
    merchants,
    evidence,
    paymentSourceId: transaction.paymentSourceId,
    allowScopedRegex: allowScopedRegex,
  );
  bool resolves(String evidence) =>
      resolveMerchantFromEvidence(
        merchants,
        evidence,
        paymentSourceId: transaction.paymentSourceId,
        allowScopedRegex: allowScopedRegex,
      ) !=
      null;
  // An ambiguous authoritative descriptor must not be bypassed by a global
  // match or by the alternate counterparty text. Receipt captures preserve
  // original OCR as rawCounterparty even after the user corrects the primary
  // description, so the rejected OCR cannot clear an unresolved merchant.
  final hasDeterministicMerchant =
      !ambiguous(primaryEvidence) &&
      (resolves(primaryEvidence) ||
          (transaction.sourceType != TransactionSourceType.evidenceCapture &&
              alternateEvidence != primaryEvidence &&
              !ambiguous(alternateEvidence) &&
              resolves(alternateEvidence)));
  final needsReview =
      transaction.status == TransactionStatus.active &&
      transaction.merchantId == null &&
      usableEvidence &&
      !hasDeterministicMerchant;

  if (needsReview) {
    if (existing == null) {
      return transaction.addReviewIssue(
        ReviewIssue(
          id: issueId,
          transactionId: transaction.id,
          reason: ReviewIssueReason.merchantNeedsReview,
          detail: 'Merchant identity needs review.',
          createdAt: at,
        ),
        at,
      );
    }
    return switch (existing.status) {
      ReviewIssueStatus.active => transaction,
      // Dismissal is a user decision. Ordinary synchronization must not
      // silently turn it back into an active review item.
      ReviewIssueStatus.dismissed => transaction,
      ReviewIssueStatus.resolved => transaction.reopenReviewIssue(issueId, at),
    };
  }

  return existing?.status == ReviewIssueStatus.active
      ? transaction.resolveReviewIssue(issueId, at)
      : transaction;
}

/// Enriches a transaction with merchant-review state without making the
/// merchant catalog a prerequisite for saving the transaction.
///
/// A catalog read is secondary data enrichment. If it is unavailable, preserve
/// the transaction exactly as produced by the primary write path. An explicit
/// merchant assignment is sufficient to resolve an active merchant issue even
/// when the catalog cannot be read; an unassigned transaction must not be
/// synchronized against an empty catalog, because that would create a false
/// merchant-review issue.
Future<Transaction> synchronizeMerchantReviewIssueBestEffort(
  Transaction transaction,
  DateTime at, {
  MerchantRepository? merchantRepository,
  PaymentSourceRepository? paymentSources,
}) async {
  final repository = merchantRepository;
  // A missing optional repository means no catalog is configured, so retain
  // the existing empty-catalog synchronization semantics. A repository that
  // fails while being read is handled separately below and must not be
  // treated as an empty catalog.
  if (repository == null) {
    return synchronizeMerchantReviewIssue(transaction, at);
  }

  try {
    return synchronizeMerchantReviewIssue(
      transaction,
      at,
      merchants: await repository.listAll(),
      allowScopedRegex: await allowScopedMerchantRegex(
        paymentSources,
        transaction.paymentSourceId,
      ),
    );
  } catch (_) {
    if (transaction.merchantId != null) {
      return synchronizeMerchantReviewIssue(
        transaction,
        at,
        merchants: const [],
      );
    }
    return transaction;
  }
}

/// Reconciles merchant-review issues for transactions that predate the
/// persisted lifecycle synchronization.
///
/// This is intentionally idempotent so it can run during application startup
/// without changing already synchronized transactions.
final class SynchronizeMerchantReviewIssues {
  const SynchronizeMerchantReviewIssues(
    this.transactions,
    this.merchants,
    this.now, {
    this.paymentSources,
  });

  final TransactionRepository transactions;
  final MerchantRepository merchants;
  final DateTime Function() now;
  final PaymentSourceRepository? paymentSources;

  Future<ApplicationResult<int>> call() =>
      runApplication('synchronize merchant review issues', () async {
        final values = await transactions.listAll();
        final configuredMerchants = await merchants.listAll();
        final at = now();
        var updatedCount = 0;
        final scopeEligibility = <PaymentSourceId?, bool>{};
        for (final transaction in values) {
          final source = transaction.paymentSourceId;
          final allowScoped = scopeEligibility[source] ??=
              await allowScopedMerchantRegex(paymentSources, source);
          final synchronized = synchronizeMerchantReviewIssue(
            transaction,
            at,
            merchants: configuredMerchants,
            allowScopedRegex: allowScoped,
          );
          if (identical(synchronized, transaction)) continue;
          await transactions.save(synchronized);
          updatedCount++;
        }
        return updatedCount;
      });
}
