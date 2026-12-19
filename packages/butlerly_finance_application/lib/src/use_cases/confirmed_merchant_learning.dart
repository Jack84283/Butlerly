import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import 'transaction_use_cases.dart';

typedef MerchantMappingPlan = ({
  MerchantAlias? alias,
  MerchantNormalizationPattern? pattern,
  List<MerchantAlias> retiredAliases,
  List<MerchantNormalizationPattern> retiredPatterns,
});

/// Plans and persists explicit merchant corrections across intake channels.
/// The same identities and atomic ownership checks apply to both channels.
final class ConfirmedMerchantLearning {
  const ConfirmedMerchantLearning(
    this.clock, {
    this.merchants,
    this.merchantAliases,
    this.merchantPatterns,
    this.paymentSources,
  });

  final ApplicationClock clock;
  final MerchantRepository? merchants;
  final MerchantAliasRepository? merchantAliases;
  final MerchantNormalizationPatternRepository? merchantPatterns;
  final PaymentSourceRepository? paymentSources;

  Future<MerchantMappingPlan> prepare({
    required MerchantId selected,
    required String descriptor,
    required PaymentSourceId? paymentSourceId,
    required bool explicitlySelected,
  }) async {
    MerchantAlias? aliasToPersist;
    MerchantNormalizationPattern? patternToPersist;
    final aliasesToArchive = <MerchantAlias>[];
    final patternsToArchive = <MerchantNormalizationPattern>[];
    final canLearnRegex =
        paymentSourceId != null &&
        (paymentSources == null ||
            (await paymentSources!.findById(paymentSourceId))?.status ==
                PaymentSourceStatus.active);
    final expression = confirmedMerchantRegexCandidate(
      descriptor,
    );
    if (paymentSourceId != null && !canLearnRegex) {
      throw const DomainValidationException(
        code: DomainErrorCode.invalidState,
        field: 'merchantAlias',
        message: 'Select an active payment source before learning a mapping.',
      );
    }
    if (merchantAliases != null) {
      final normalized = normalizeMerchantName(descriptor);
      if (normalized.isNotEmpty) {
        final allMerchants = await merchants?.listAll() ?? const <Merchant>[];
        if (!allMerchants.any(
          (merchant) =>
              merchant.status == MerchantStatus.active &&
              merchant.id == selected,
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
                  merchant.id != selected,
            )
            .firstOrNull;
        if (paymentSourceId == null && canonicalCollision != null) {
          throw const DomainValidationException(
            code: DomainErrorCode.invalidState,
            field: 'merchantAlias',
            message: 'This merchant descriptor is already a merchant name.',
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
        final canCorrect = canLearnRegex && explicitlySelected;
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
                'This merchant descriptor is already mapped to another merchant.',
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
            .where((alias) => alias.merchantId == selected)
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
    final learningRepository = merchantAliases;
    if (learningRepository == null ||
        (learningRepository is! AtomicMerchantLearningRepository &&
            (aliasesToArchive.isNotEmpty ||
                patternsToArchive.isNotEmpty ||
                patternToPersist != null))) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'persist learned merchant ownership atomically',
      );
    }
    return (
      alias: aliasToPersist,
      pattern: patternToPersist,
      retiredAliases: aliasesToArchive,
      retiredPatterns: patternsToArchive,
    );
  }

  Future<void> commit({
    required MerchantMappingPlan plan,
    required MerchantId merchantId,
    required PaymentSourceId? paymentSourceId,
    required String descriptor,
  }) async {
    final learningRepository = merchantAliases;
    if (learningRepository is AtomicMerchantLearningRepository) {
      await (learningRepository as AtomicMerchantLearningRepository)
          .commitConfirmedMapping(
            merchantId: merchantId,
            paymentSourceId: paymentSourceId,
            descriptor: descriptor,
            retiredAliases: plan.retiredAliases,
            retiredPatterns: plan.retiredPatterns,
            alias: plan.alias,
            pattern: plan.pattern,
            at: clock.now(),
          );
    } else if (plan.alias != null) {
      await merchantAliases!.save(plan.alias!);
    }
  }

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
}
