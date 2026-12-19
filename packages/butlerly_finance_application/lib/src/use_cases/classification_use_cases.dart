import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import '../result/application_result.dart';

enum ClassificationSource { history, merchantDefault, unresolved }

final class ClassificationProposal {
  const ClassificationProposal({
    this.merchantId,
    required this.categoryId,
    required this.subcategoryId,
    required this.source,
    this.confidence,
    this.reason,
  });

  final MerchantId? merchantId;
  final CategoryId? categoryId;
  final CategoryId? subcategoryId;
  final ClassificationSource source;
  final double? confidence;
  final String? reason;
}

/// Resolves a deterministic proposal without mutating the transaction.
final class ProposeTransactionClassification {
  const ProposeTransactionClassification(
    this.transactions,
    this.merchants, {
    this.historical,
    this.paymentSources,
  });

  final TransactionRepository transactions;
  final MerchantRepository merchants;
  final HistoricalClassificationRepository? historical;
  final PaymentSourceRepository? paymentSources;

  Future<ApplicationResult<ClassificationProposal>> call({
    MerchantId? merchantId,
    String? description,
    PaymentSourceId? paymentSourceId,
    TransactionId? excludeTransactionId,
  }) => runApplication('propose transaction classification', () async {
    final merchant = merchantId == null
        ? await MerchantResolutionService(
            merchants,
            paymentSources: paymentSources,
          ).resolve(description, paymentSourceId: paymentSourceId)
        : await merchants.findById(merchantId);
    if (merchantId == null &&
        merchant == null &&
        await MerchantResolutionService(
          merchants,
          paymentSources: paymentSources,
        ).hasAmbiguousOwnership(
          description,
          paymentSourceId: paymentSourceId,
        )) {
      return ClassificationProposal(
        merchantId: null,
        categoryId: null,
        subcategoryId: null,
        source: ClassificationSource.unresolved,
        reason: 'ambiguous merchant ownership',
      );
    }
    final normalizedDescription = normalizeMerchantName(description ?? '');
    final candidates = historical == null
        ? (await transactions.listAll())
              .where((value) {
                if (value.id == excludeTransactionId ||
                    value.status != TransactionStatus.active ||
                    value.categoryId == null ||
                    value.reviewState != TransactionReviewState.clear) {
                  return false;
                }
                if (merchant != null && value.merchantId == merchant.id) {
                  return true;
                }
                return normalizedDescription.isNotEmpty &&
                    normalizeMerchantName(
                          value.description ?? value.rawCounterparty ?? '',
                        ) ==
                        normalizedDescription;
              })
              .toList(growable: false)
        : await historical!.findClassificationCandidates(
            merchantId: merchant?.id,
            normalizedDescription: normalizedDescription.isEmpty
                ? null
                : normalizedDescription,
            excludeTransactionId: excludeTransactionId,
          );
    final applicableCandidates = candidates
        .where((value) {
          if (merchant != null && value.merchantId != null) {
            return value.merchantId == merchant.id;
          }
          return paymentSourceId == null ||
              value.paymentSourceId == paymentSourceId;
        })
        .toList(growable: false);
    final classification = consistentClassification(applicableCandidates);
    if (classification != null) {
      return ClassificationProposal(
        merchantId: merchant?.id,
        categoryId: classification.$1,
        subcategoryId: classification.$2,
        source: ClassificationSource.history,
        confidence: applicableCandidates.length >= 3 ? 1 : .75,
        reason:
            'matched ${applicableCandidates.length} confirmed transaction(s)',
      );
    }
    if (merchant?.defaultCategoryId != null) {
      return ClassificationProposal(
        merchantId: merchant?.id,
        categoryId: merchant!.defaultCategoryId,
        subcategoryId: merchant.defaultSubcategoryId,
        source: ClassificationSource.merchantDefault,
        confidence: .5,
        reason: 'built-in merchant default',
      );
    }
    return ClassificationProposal(
      merchantId: merchant?.id,
      categoryId: null,
      subcategoryId: null,
      source: ClassificationSource.unresolved,
      reason: 'no confirmed history or merchant default matched',
    );
  });
}

/// Shared payment-source eligibility for deterministic regex consumers.
Future<bool> allowScopedMerchantRegex(
  PaymentSourceRepository? sources,
  PaymentSourceId? id,
) async =>
    id == null ||
    sources == null ||
    (await sources.findById(id))?.status == PaymentSourceStatus.active;

/// Read-only recognition shared by classification and statement intake.
/// Fuzzy matching remains opt-in to preserve channel-specific behavior.
final class MerchantResolutionService {
  const MerchantResolutionService(this.repository, {this.paymentSources});

  final MerchantRepository repository;
  final PaymentSourceRepository? paymentSources;

  Future<bool> _allowScopedRegex(PaymentSourceId? id) =>
      allowScopedMerchantRegex(paymentSources, id);

  Future<Merchant?> resolve(
    String? text, {
    PaymentSourceId? paymentSourceId,
    Future<List<Merchant>> Function()? loadCatalog,
    bool allowFuzzy = false,
  }) async {
    final normalized = normalizeMerchantName(text ?? '');
    if (normalized.isEmpty) return null;
    final owners = await _exactOwners(normalized, paymentSourceId);
    if (owners != null && owners.isNotEmpty) {
      return owners.length == 1 && owners.single.status == MerchantStatus.active
          ? owners.single
          : null;
    }
    final values = await (loadCatalog?.call() ?? repository.listAll());
    return resolveMerchantFromEvidence(
      values,
      text,
      paymentSourceId: paymentSourceId,
      allowScopedRegex: await _allowScopedRegex(paymentSourceId),
      fallback: allowFuzzy
          ? () => _fuzzyMerchantMatch(values, normalized)
          : null,
    );
  }

  Future<bool> hasAmbiguousOwnership(
    String? text, {
    PaymentSourceId? paymentSourceId,
  }) async {
    final normalized = normalizeMerchantName(text ?? '');
    if (normalized.isEmpty) return false;
    final owners = await _exactOwners(normalized, paymentSourceId);
    if (owners != null && owners.isNotEmpty) {
      return owners.length > 1 || owners.single.status != MerchantStatus.active;
    }
    return hasAmbiguousMerchantOwnership(
      await repository.listAll(),
      text,
      paymentSourceId: paymentSourceId,
      allowScopedRegex: await _allowScopedRegex(paymentSourceId),
    );
  }

  Future<List<Merchant>?> _exactOwners(
    String normalized,
    PaymentSourceId? paymentSourceId,
  ) async {
    final source = repository;
    if (source is! IndexedMerchantDescriptorRepository) return null;
    return (source as IndexedMerchantDescriptorRepository)
        .findExactDescriptorOwners(
          normalized,
          paymentSourceId: paymentSourceId,
        );
  }

  // Recognize spacing variations without guessing a different business.
  static List<Merchant> _compactMerchantMatches(
    List<Merchant> values,
    String normalized,
  ) {
    final compact = normalized.replaceAll(' ', '');
    if (compact.length < 5) return const [];
    final matches = values.where((merchant) {
      if (merchant.status != MerchantStatus.active) return false;
      return merchant.normalizedName.replaceAll(' ', '') == compact ||
          merchant.aliases.any(
            (alias) =>
                alias.status == MerchantMatchingStatus.active &&
                alias.provenance != MerchantAliasProvenance.inferred &&
                alias.paymentSourceId == null &&
                alias.normalizedAlias.replaceAll(' ', '') == compact,
          );
    }).toList();
    return matches;
  }

  static Merchant? _fuzzyMerchantMatch(
    List<Merchant> values,
    String normalized,
  ) {
    final compact = _compactMerchantMatches(values, normalized);
    if (compact.isNotEmpty) {
      return compact.length == 1 ? compact.single : null;
    }
    return _spellingMerchantMatch(values, normalized);
  }

  // Only one edit in a long token, with every other token unchanged.
  static Merchant? _spellingMerchantMatch(
    List<Merchant> values,
    String normalized,
  ) {
    final tokens = normalized.split(' ');
    final matches = values.where((merchant) {
      if (merchant.status != MerchantStatus.active) return false;
      final names = [
        merchant.normalizedName,
        ...merchant.aliases
            .where((alias) => alias.status == MerchantMatchingStatus.active)
            .where(
              (alias) => alias.provenance != MerchantAliasProvenance.inferred,
            )
            .where((alias) => alias.paymentSourceId == null)
            .map((alias) => alias.normalizedAlias),
      ];
      return names.any((name) {
        final other = name.split(' ');
        if (tokens.length != other.length) return false;
        var differences = 0;
        for (var i = 0; i < tokens.length; i++) {
          if (tokens[i] == other[i]) continue;
          if (++differences > 1 ||
              tokens[i].length < 6 ||
              other[i].length < 6 ||
              !_oneMerchantEdit(tokens[i], other[i])) {
            return false;
          }
        }
        return differences == 1;
      });
    }).toList();
    return matches.length == 1 ? matches.single : null;
  }

  static bool _oneMerchantEdit(String a, String b) {
    if ((a.length - b.length).abs() > 1) return false;
    if (a.length > b.length) return _oneMerchantEdit(b, a);
    var i = 0;
    var j = 0;
    var edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
      } else {
        if (++edits > 1) return false;
        if (a.length == b.length) i++;
        j++;
      }
    }
    return edits + b.length - j == 1;
  }
}

/// Exact ownership conflicts must not fall through to text reconciliation.
bool hasAmbiguousMerchantOwnership(
  Iterable<Merchant> values,
  String? text, {
  PaymentSourceId? paymentSourceId,
  bool allowScopedRegex = true,
}) {
  final normalized = normalizeMerchantName(text ?? '');
  if (normalized.isEmpty) return false;
  final scopedOwners = paymentSourceId == null
      ? const <MerchantId>{}
      : <MerchantId>{
          for (final merchant in values)
            if (merchant.aliases.any(
              (alias) =>
                  alias.status == MerchantMatchingStatus.active &&
                  alias.provenance != MerchantAliasProvenance.inferred &&
                  alias.paymentSourceId == paymentSourceId &&
                  alias.normalizedAlias == normalized,
            ))
              merchant.id,
        };
  if (scopedOwners.isNotEmpty) {
    return scopedOwners.length > 1 ||
        !values.any(
          (merchant) =>
              merchant.id == scopedOwners.single &&
              merchant.status == MerchantStatus.active,
        );
  }
  final exactOwners = <MerchantId>{
    for (final merchant in values)
      if ((merchant.status == MerchantStatus.active &&
              merchant.normalizedName == normalized) ||
          merchant.aliases.any(
            (alias) =>
                alias.status == MerchantMatchingStatus.active &&
                alias.provenance != MerchantAliasProvenance.inferred &&
                alias.paymentSourceId == null &&
                alias.normalizedAlias == normalized,
          ))
        merchant.id,
  };
  if (exactOwners.isNotEmpty) {
    return exactOwners.length > 1 ||
        !values.any(
          (merchant) =>
              merchant.id == exactOwners.single &&
              merchant.status == MerchantStatus.active,
        );
  }
  final owners = _regexOwners(
    values,
    text ?? '',
    allowScopedRegex ? paymentSourceId : null,
  );
  return owners.length > 1 ||
      (owners.length == 1 && owners.single.status != MerchantStatus.active);
}

List<Merchant> _regexOwners(
  Iterable<Merchant> values,
  String text,
  PaymentSourceId? paymentSourceId,
) {
  List<Merchant> inScope(PaymentSourceId? scope) => values
      .where(
        (merchant) => merchant.normalizationPatterns.any(
          (pattern) =>
              pattern.kind == MerchantPatternKind.regex &&
              pattern.status == MerchantMatchingStatus.active &&
              pattern.provenance == MerchantAliasProvenance.userConfirmed &&
              pattern.paymentSourceId == scope &&
              matchesConfirmedMerchantRegex(pattern.pattern, text),
        ),
      )
      .toList(growable: false);
  if (paymentSourceId != null) {
    final scoped = inScope(paymentSourceId);
    if (scoped.isNotEmpty) return scoped;
  }
  return inScope(null);
}

/// Resolves a merchant only through Butlerly's deterministic canonical,
/// alias, and normalization-pattern matching rules.
Merchant? resolveMerchantFromEvidence(
  Iterable<Merchant> values,
  String? text, {
  PaymentSourceId? paymentSourceId,
  Merchant? Function()? fallback,
  bool allowScopedRegex = true,
}) {
  final normalized = normalizeMerchantName(text ?? '');
  if (normalized.isEmpty) return null;
  final scopedMatches = paymentSourceId == null
      ? const <Merchant>[]
      : values
            .where(
              (merchant) => merchant.aliases.any(
                (alias) =>
                    alias.status == MerchantMatchingStatus.active &&
                    alias.provenance != MerchantAliasProvenance.inferred &&
                    alias.paymentSourceId == paymentSourceId &&
                    alias.normalizedAlias == normalized,
              ),
            )
            .toList(growable: false);
  if (scopedMatches.isNotEmpty) {
    return scopedMatches.length == 1 &&
            scopedMatches.single.status == MerchantStatus.active
        ? scopedMatches.single
        : null;
  }
  final exact = values
      .where(
        (merchant) =>
            (merchant.status == MerchantStatus.active &&
                merchant.normalizedName == normalized) ||
            merchant.aliases.any(
              (alias) =>
                  alias.status == MerchantMatchingStatus.active &&
                  alias.provenance != MerchantAliasProvenance.inferred &&
                  alias.paymentSourceId == null &&
                  alias.normalizedAlias == normalized,
            ),
      )
      .toList(growable: false);
  if (exact.isNotEmpty) {
    return exact.length == 1 && exact.single.status == MerchantStatus.active
        ? exact.single
        : null;
  }
  final regexOwners = _regexOwners(
    values,
    text ?? '',
    allowScopedRegex ? paymentSourceId : null,
  );
  if (regexOwners.isNotEmpty) {
    return regexOwners.length == 1 &&
            regexOwners.single.status == MerchantStatus.active
        ? regexOwners.single
        : null;
  }
  final matches = <_MerchantMatch>[];
  for (final merchant in values.where(
    (value) => value.status == MerchantStatus.active,
  )) {
    final evidence = <_MerchantMatch>[];
    if (normalized == merchant.normalizedName) {
      evidence.add(
        _MerchantMatch(
          merchant: merchant,
          evidenceLength: merchant.normalizedName.length,
          kind: _MerchantMatchKind.exactCanonical,
        ),
      );
    } else if (normalized.startsWith('${merchant.normalizedName} ')) {
      evidence.add(
        _MerchantMatch(
          merchant: merchant,
          evidenceLength: merchant.normalizedName.length,
          kind: _MerchantMatchKind.canonicalPrefix,
        ),
      );
    }
    for (final alias in merchant.aliases.where(
      (value) =>
          value.status == MerchantMatchingStatus.active &&
          value.provenance != MerchantAliasProvenance.inferred &&
          value.paymentSourceId == null,
    )) {
      if (normalized == alias.normalizedAlias) {
        evidence.add(
          _MerchantMatch(
            merchant: merchant,
            evidenceLength: alias.normalizedAlias.length,
            kind: _MerchantMatchKind.exactAlias,
          ),
        );
      } else if (normalized.startsWith('${alias.normalizedAlias} ')) {
        evidence.add(
          _MerchantMatch(
            merchant: merchant,
            evidenceLength: alias.normalizedAlias.length,
            kind: _MerchantMatchKind.aliasPrefix,
          ),
        );
      }
    }
    for (final pattern in merchant.normalizationPatterns.where(
      (value) =>
          value.kind == MerchantPatternKind.substring &&
          value.paymentSourceId == null &&
          value.status == MerchantMatchingStatus.active,
    )) {
      if (normalized.contains(pattern.normalizedPattern)) {
        evidence.add(
          _MerchantMatch(
            merchant: merchant,
            evidenceLength: pattern.normalizedPattern.length,
            kind: _MerchantMatchKind.normalizationPattern,
          ),
        );
      }
    }
    if (evidence.isNotEmpty) {
      evidence.sort(_MerchantMatch.compare);
      matches.add(evidence.first);
    }
  }
  if (matches.isEmpty) return fallback?.call();
  matches.sort(_MerchantMatch.compare);
  if (matches.length > 1 &&
      matches[0].evidenceLength == matches[1].evidenceLength &&
      matches[0].kind == matches[1].kind) {
    return null;
  }
  return matches.first.merchant;
}

(CategoryId, CategoryId?)? consistentClassification(List<Transaction> values) {
  if (values.isEmpty) return null;
  final counts = <String, int>{};
  for (final value in values) {
    final key =
        '${value.categoryId!.value}\u0000${value.subcategoryId?.value ?? ''}';
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final sorted = counts.entries.toList()
    ..sort(
      (a, b) => b.value == a.value
          ? a.key.compareTo(b.key)
          : b.value.compareTo(a.value),
    );
  final winner = sorted.first;
  if (sorted.length > 1 && winner.value == sorted[1].value) return null;
  final parts = winner.key.split('\u0000');
  return (
    CategoryId(parts.first),
    parts.length == 1 || parts[1].isEmpty ? null : CategoryId(parts[1]),
  );
}

/// A match is ranked by the evidence that matched the source text, not by the
/// merchant's canonical name. Longer evidence is more specific; the kind rank
/// only resolves equal-length matches. Equal evidence remains ambiguous.
enum _MerchantMatchKind {
  exactAlias(6),
  exactCanonical(5),
  aliasPrefix(4),
  canonicalPrefix(3),
  normalizationPattern(2);

  const _MerchantMatchKind(this.rank);
  final int rank;
}

final class _MerchantMatch {
  const _MerchantMatch({
    required this.merchant,
    required this.evidenceLength,
    required this.kind,
  });

  final Merchant merchant;
  final int evidenceLength;
  final _MerchantMatchKind kind;

  static int compare(_MerchantMatch left, _MerchantMatch right) {
    final evidence = right.evidenceLength.compareTo(left.evidenceLength);
    if (evidence != 0) return evidence;
    final kind = right.kind.rank.compareTo(left.kind.rank);
    if (kind != 0) return kind;
    return left.merchant.id.value.compareTo(right.merchant.id.value);
  }
}
