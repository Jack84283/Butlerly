import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

import '../result/application_result.dart';
import 'merchant_review_use_cases.dart';
import 'transaction_use_cases.dart';

final class UpdateMerchantMatchingConfiguration {
  const UpdateMerchantMatchingConfiguration(
    this.repository,
    this.clock, {
    this.synchronize,
  });

  final MerchantMatchingConfigurationRepository repository;
  final ApplicationClock clock;
  final SynchronizeMerchantReviewIssues? synchronize;

  Future<ApplicationResult<Merchant>> call({
    required Merchant merchant,
    required List<String> aliases,
    required List<String> patterns,
  }) => runApplication('update merchant matching configuration', () async {
    final now = clock.now();
    final existingAliases = {
      for (final value in merchant.aliases)
        if (value.paymentSourceId == null) value.alias: value,
    };
    final scopedAliases = merchant.aliases
        .where((value) => value.paymentSourceId != null)
        .toList(growable: false);
    final savedAliases = [
      for (var index = 0; index < aliases.length; index++)
        MerchantAlias(
          id:
              existingAliases[aliases[index]]?.id ??
              MerchantAliasId(
                'user.merchant-alias.${now.microsecondsSinceEpoch}.$index',
              ),
          merchantId: merchant.id,
          alias: aliases[index],
          normalizedAlias: existingAliases[aliases[index]]?.normalizedAlias,
          provenance:
              existingAliases[aliases[index]]?.provenance ??
              MerchantAliasProvenance.manual,
          status:
              existingAliases[aliases[index]]?.status ??
              MerchantMatchingStatus.active,
          createdAt: existingAliases[aliases[index]]?.createdAt ?? now,
          updatedAt: now,
        ),
    ];
    final existingPatterns = {
      for (final value in merchant.normalizationPatterns)
        if (value.kind == MerchantPatternKind.substring) value.pattern: value,
    };
    final regexExpressions = merchant.normalizationPatterns
        .where((value) => value.kind == MerchantPatternKind.regex)
        .map((value) => value.pattern)
        .toSet();
    final savedPatterns = [
      for (var index = 0; index < patterns.length; index++)
        if (!regexExpressions.contains(patterns[index]) ||
            existingPatterns.containsKey(patterns[index]))
          MerchantNormalizationPattern(
            id:
                existingPatterns[patterns[index]]?.id ??
                MerchantNormalizationPatternId(
                  'user.merchant-pattern.${now.microsecondsSinceEpoch}.$index',
                ),
            merchantId: merchant.id,
            pattern: patterns[index],
            createdAt: existingPatterns[patterns[index]]?.createdAt ?? now,
            updatedAt: now,
          ),
    ];
    final updated = Merchant(
      id: merchant.id,
      name: merchant.name,
      status: merchant.status,
      rawName: merchant.rawName,
      normalizedName: merchant.normalizedName,
      defaultCategoryId: merchant.defaultCategoryId,
      defaultSubcategoryId: merchant.defaultSubcategoryId,
      isBuiltIn: merchant.isBuiltIn,
      aliases: [...scopedAliases, ...savedAliases],
      normalizationPatterns: [
        ...merchant.normalizationPatterns.where(
          (value) => value.kind == MerchantPatternKind.regex,
        ),
        ...savedPatterns,
      ],
    );
    await repository.saveConfiguration(
      merchant: updated,
      aliases: savedAliases,
      patterns: savedPatterns,
    );
    await synchronize?.call();
    return updated;
  });
}

final class ListMerchantAliases {
  const ListMerchantAliases(this.repository);
  final MerchantAliasRepository repository;

  Future<ApplicationResult<List<MerchantAlias>>> call(String merchantId) =>
      runApplication(
        'list merchant aliases',
        () => repository.listForMerchant(MerchantId(merchantId)),
      );
}

final class SaveMerchantAlias {
  const SaveMerchantAlias(this.repository, this.clock, {this.synchronize});
  final MerchantAliasRepository repository;
  final ApplicationClock clock;
  final SynchronizeMerchantReviewIssues? synchronize;

  Future<ApplicationResult<MerchantAlias>> call({
    required String id,
    required String merchantId,
    required String alias,
    String? normalizedAlias,
  }) => runApplication('save merchant alias', () async {
    final now = clock.now();
    final existing = await repository.findById(MerchantAliasId(id));
    final value = MerchantAlias(
      id: MerchantAliasId(id),
      merchantId: MerchantId(merchantId),
      alias: alias,
      normalizedAlias: normalizedAlias,
      paymentSourceId: existing?.paymentSourceId,
      provenance: existing?.provenance ?? MerchantAliasProvenance.manual,
      status: existing?.status ?? MerchantMatchingStatus.active,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    await repository.save(value);
    await synchronize?.call();
    return value;
  });
}

final class DeleteMerchantAlias {
  const DeleteMerchantAlias(this.repository, {this.synchronize});
  final MerchantAliasRepository repository;
  final SynchronizeMerchantReviewIssues? synchronize;

  Future<ApplicationResult<void>> call(String id) =>
      runApplication('delete merchant alias', () async {
        await repository.remove(MerchantAliasId(id));
        await synchronize?.call();
      });
}

final class ListMerchantNormalizationPatterns {
  const ListMerchantNormalizationPatterns(this.repository);
  final MerchantNormalizationPatternRepository repository;

  Future<ApplicationResult<List<MerchantNormalizationPattern>>> call(
    String merchantId,
  ) => runApplication(
    'list merchant normalization patterns',
    () => repository.listForMerchant(MerchantId(merchantId)),
  );
}

final class SaveMerchantNormalizationPattern {
  const SaveMerchantNormalizationPattern(
    this.repository,
    this.clock, {
    this.synchronize,
  });
  final MerchantNormalizationPatternRepository repository;
  final ApplicationClock clock;
  final SynchronizeMerchantReviewIssues? synchronize;

  Future<ApplicationResult<MerchantNormalizationPattern>> call({
    required String id,
    required String merchantId,
    required String pattern,
    String? normalizedPattern,
  }) => runApplication('save merchant normalization pattern', () async {
    final now = clock.now();
    final existing = await repository.findById(
      MerchantNormalizationPatternId(id),
    );
    final value = MerchantNormalizationPattern(
      id: MerchantNormalizationPatternId(id),
      merchantId: MerchantId(merchantId),
      pattern: pattern,
      normalizedPattern: normalizedPattern,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    await repository.save(value);
    await synchronize?.call();
    return value;
  });
}

final class DeleteMerchantNormalizationPattern {
  const DeleteMerchantNormalizationPattern(this.repository, {this.synchronize});
  final MerchantNormalizationPatternRepository repository;
  final SynchronizeMerchantReviewIssues? synchronize;

  Future<ApplicationResult<void>> call(String id) =>
      runApplication('delete merchant normalization pattern', () async {
        await repository.remove(MerchantNormalizationPatternId(id));
        await synchronize?.call();
      });
}
