import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:test/test.dart';

final _merchantCreatedAt = DateTime.utc(2026, 9, 1, 12);

void main() {
  final createdAt = _merchantCreatedAt;

  test(
    'updates merchant matching configuration through one operation',
    () async {
      final existingAlias = MerchantAlias(
        id: MerchantAliasId('alias.old'),
        merchantId: MerchantId('merchant.costco'),
        alias: 'Costco old',
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final scopedAlias = MerchantAlias(
        id: MerchantAliasId('alias.scoped'),
        merchantId: MerchantId('merchant.costco'),
        alias: 'Scoped statement descriptor',
        paymentSourceId: PaymentSourceId('source-stable'),
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final existingPattern = MerchantNormalizationPattern(
        id: MerchantNormalizationPatternId('pattern.old'),
        merchantId: MerchantId('merchant.costco'),
        pattern: 'COSTCO OLD',
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final repository = _ConfigurationRepository();
      final result =
          await UpdateMerchantMatchingConfiguration(
            repository,
            _FixedClock(createdAt.add(const Duration(hours: 1))),
          ).call(
            merchant: Merchant(
              id: MerchantId('merchant.costco'),
              name: 'Costco',
              rawName: 'COSTCO #1234',
              aliases: [existingAlias, scopedAlias],
              normalizationPatterns: [existingPattern],
            ),
            aliases: const ['Costco old'],
            patterns: const ['COSTCO OLD'],
          );

      expect(result, isA<ApplicationSuccess<Merchant>>());
      expect(repository.calls, 1);
      expect(repository.merchant?.name, 'Costco');
      expect(repository.aliases.single.alias, 'Costco old');
      expect(repository.aliases.single.id, existingAlias.id);
      expect(repository.aliases.single.createdAt, existingAlias.createdAt);
      expect(repository.aliases.single.provenance, existingAlias.provenance);
      expect(repository.merchant?.aliases, contains(scopedAlias));
      expect(repository.aliases, isNot(contains(scopedAlias)));
      expect(repository.patterns.single.pattern, 'COSTCO OLD');
      expect(repository.patterns.single.id, existingPattern.id);
      expect(repository.patterns.single.createdAt, existingPattern.createdAt);
    },
  );

  test('merchant rename preserves archived substring metadata', () async {
    final id = MerchantId('merchant.costco');
    final rule = MerchantNormalizationPattern(
      id: MerchantNormalizationPatternId('archived.rule'),
      merchantId: id,
      pattern: 'COSTCO OLD',
      normalizedPattern: 'legacy costco key',
      provenance: MerchantAliasProvenance.manual,
      status: MerchantMatchingStatus.archived,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
    final repository = _ConfigurationRepository();
    final result =
        await UpdateMerchantMatchingConfiguration(
          repository,
          _FixedClock(createdAt.add(const Duration(hours: 1))),
        ).call(
          merchant: Merchant(
            id: id,
            name: 'Renamed',
            normalizationPatterns: [rule],
          ),
          aliases: const [],
          patterns: [rule.pattern],
        );
    expect(result, isA<ApplicationSuccess<Merchant>>());
    expect(repository.patterns.single, same(rule));
    expect(repository.merchant!.normalizationPatterns.single, same(rule));
  });

  test('legacy editor cannot turn regex rules into substring rules', () async {
    final id = MerchantId('merchant.costco');
    final expression = confirmedMerchantRegexCandidate('COSTCO WHSE #123')!;
    final rules = [
      for (final scope in ['card-a', 'card-b'])
        MerchantNormalizationPattern(
          id: MerchantNormalizationPatternId('regex.$scope'),
          merchantId: id,
          pattern: expression,
          kind: MerchantPatternKind.regex,
          paymentSourceId: PaymentSourceId(scope),
          provenance: MerchantAliasProvenance.userConfirmed,
          createdAt: createdAt,
          updatedAt: createdAt,
        ),
    ];
    final repository = _ConfigurationRepository();
    final result =
        await UpdateMerchantMatchingConfiguration(
          repository,
          _FixedClock(createdAt),
        ).call(
          merchant: Merchant(
            id: id,
            name: 'Renamed',
            normalizationPatterns: rules,
          ),
          aliases: const [],
          patterns: [expression, expression, 'COSTCO OLD'],
        );
    expect(result, isA<ApplicationSuccess<Merchant>>());
    expect(repository.patterns.single.pattern, 'COSTCO OLD');
    expect(repository.merchant!.normalizationPatterns, containsAll(rules));
    expect(repository.merchant!.normalizationPatterns, hasLength(3));
  });

  test('individual legacy save protects active and archived regex', () async {
    final owner = MerchantId('merchant.costco');
    final expression = confirmedMerchantRegexCandidate('COSTCO WHSE #123')!;
    for (final status in MerchantMatchingStatus.values) {
      final rule = MerchantNormalizationPattern(
        id: MerchantNormalizationPatternId('regex.${status.name}'),
        merchantId: owner,
        pattern: expression,
        kind: MerchantPatternKind.regex,
        paymentSourceId: PaymentSourceId('card'),
        provenance: MerchantAliasProvenance.userConfirmed,
        status: status,
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final repository = _PatternRepository(rule);
      final save = SaveMerchantNormalizationPattern(
        repository,
        _FixedClock(createdAt.add(const Duration(hours: 1))),
      );
      final unchanged = await save(
        id: rule.id.value,
        merchantId: owner.value,
        pattern: rule.pattern,
      );
      expect(
        unchanged,
        isA<ApplicationSuccess<MerchantNormalizationPattern>>(),
      );
      expect(
        (unchanged as ApplicationSuccess<MerchantNormalizationPattern>).value,
        same(rule),
      );
      expect(
        await save(
          id: rule.id.value,
          merchantId: owner.value,
          pattern: 'COSTCO OLD',
        ),
        isA<ApplicationFailure<MerchantNormalizationPattern>>(),
      );
      expect(
        await save(
          id: rule.id.value,
          merchantId: 'other-owner',
          pattern: rule.pattern,
        ),
        isA<ApplicationFailure<MerchantNormalizationPattern>>(),
      );
      expect(repository.value, same(rule));
      expect(repository.writes, 0);
    }
  });

  test('individual substring save preserves archived metadata', () async {
    final rule = MerchantNormalizationPattern(
      id: MerchantNormalizationPatternId('legacy.rule'),
      merchantId: MerchantId('merchant.costco'),
      pattern: 'COSTCO OLD',
      normalizedPattern: 'legacy costco key',
      provenance: MerchantAliasProvenance.manual,
      status: MerchantMatchingStatus.archived,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
    final repository = _PatternRepository(rule);
    final now = createdAt.add(const Duration(hours: 1));
    final save = SaveMerchantNormalizationPattern(repository, _FixedClock(now));
    expect(
      await save(
        id: rule.id.value,
        merchantId: rule.merchantId.value,
        pattern: rule.pattern,
      ),
      isA<ApplicationSuccess<MerchantNormalizationPattern>>(),
    );
    expect(repository.value!.normalizedPattern, rule.normalizedPattern);
    expect(
      await save(
        id: rule.id.value,
        merchantId: rule.merchantId.value,
        pattern: 'COSTCO NEW',
      ),
      isA<ApplicationSuccess<MerchantNormalizationPattern>>(),
    );
    final updated = repository.value!;
    expect(updated.pattern, 'COSTCO NEW');
    expect(updated.kind, MerchantPatternKind.substring);
    expect(updated.paymentSourceId, isNull);
    expect(updated.status, rule.status);
    expect(updated.provenance, rule.provenance);
    expect(updated.createdAt, rule.createdAt);
    expect(updated.updatedAt, now);
    expect(repository.writes, 2);
  });

  test(
    'reconciles existing merchant review after configuration changes',
    () async {
      final merchant = Merchant(
        id: MerchantId('merchant.safeway'),
        name: 'Safeway',
      );
      final repository = _ConfigurationRepository()..merchant = merchant;
      final transaction = _merchantReviewTransaction('SAFEWAY GROCERY');
      final transactions = _Transactions(
        synchronizeMerchantReviewIssue(transaction, createdAt),
      );

      final result =
          await UpdateMerchantMatchingConfiguration(
            repository,
            _FixedClock(createdAt.add(const Duration(hours: 1))),
            synchronize: SynchronizeMerchantReviewIssues(
              transactions,
              repository,
              () => createdAt.add(const Duration(hours: 1)),
            ),
          ).call(
            merchant: merchant,
            aliases: const ['Safeway Grocery'],
            patterns: const [],
          );

      expect(result, isA<ApplicationSuccess<Merchant>>());
      expect(
        (await transactions.findById(
          transaction.id,
        ))!.reviewIssues.single.status,
        ReviewIssueStatus.resolved,
      );
    },
  );

  test(
    'preserves legacy normalized keys for unchanged alias identities',
    () async {
      final canonical = MerchantAlias(
        id: MerchantAliasId('alias.canonical'),
        merchantId: MerchantId('merchant.cafe'),
        alias: 'ABC Cafe',
        normalizedAlias: 'abc cafe',
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final legacySquare = MerchantAlias(
        id: MerchantAliasId('alias.square'),
        merchantId: MerchantId('merchant.cafe'),
        alias: 'SQ *ABC Cafe',
        normalizedAlias: 'sq abc cafe',
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final repository = _ConfigurationRepository();

      await UpdateMerchantMatchingConfiguration(
        repository,
        _FixedClock(createdAt.add(const Duration(hours: 1))),
      ).call(
        merchant: Merchant(
          id: MerchantId('merchant.cafe'),
          name: 'ABC Cafe',
          aliases: [canonical, legacySquare],
        ),
        aliases: const ['ABC Cafe', 'SQ *ABC Cafe'],
        patterns: const [],
      );

      expect(repository.aliases, hasLength(2));
      expect(
        repository.aliases
            .singleWhere((value) => value.id == legacySquare.id)
            .normalizedAlias,
        'sq abc cafe',
      );
    },
  );
}

final class _FixedClock implements ApplicationClock {
  const _FixedClock(this.value);

  final DateTime value;

  @override
  DateTime now() => value;
}

final class _ConfigurationRepository
    implements MerchantMatchingConfigurationRepository, MerchantRepository {
  int calls = 0;
  Merchant? merchant;
  List<MerchantAlias> aliases = const [];
  List<MerchantNormalizationPattern> patterns = const [];

  @override
  Future<void> saveConfiguration({
    required Merchant merchant,
    required List<MerchantAlias> aliases,
    required List<MerchantNormalizationPattern> patterns,
  }) async {
    calls++;
    this.merchant = merchant;
    this.aliases = List.of(aliases);
    this.patterns = List.of(patterns);
  }

  @override
  Future<void> save(Merchant merchant) async => this.merchant = merchant;

  @override
  Future<Merchant?> findById(MerchantId id) async =>
      merchant?.id == id ? merchant : null;

  @override
  Future<List<Merchant>> listAll() async {
    final value = merchant;
    return value == null ? const [] : [value];
  }
}

final class _PatternRepository
    implements MerchantNormalizationPatternRepository {
  _PatternRepository(this.value);

  MerchantNormalizationPattern? value;
  int writes = 0;

  @override
  Future<MerchantNormalizationPattern?> findById(
    MerchantNormalizationPatternId id,
  ) async => value?.id == id ? value : null;

  @override
  Future<List<MerchantNormalizationPattern>> listForMerchant(
    MerchantId merchantId,
  ) async => [if (value?.merchantId == merchantId) value!];

  @override
  Future<void> save(MerchantNormalizationPattern pattern) async {
    writes++;
    value = pattern;
  }

  @override
  Future<void> remove(MerchantNormalizationPatternId id) async {
    if (value?.id == id) value = null;
  }
}

final class _Transactions implements TransactionRepository {
  _Transactions(Transaction value) : values = {value.id: value};

  final Map<TransactionId, Transaction> values;

  @override
  Future<void> save(Transaction transaction) async =>
      values[transaction.id] = transaction;

  @override
  Future<Transaction?> findById(TransactionId id) async => values[id];

  @override
  Future<List<Transaction>> listAll() async => values.values.toList();

  @override
  Future<List<Transaction>> query(TransactionRepositoryQuery query) async =>
      values.values.toList();

  @override
  Future<void> removePermanently(TransactionId id) async => values.remove(id);
}

Transaction _merchantReviewTransaction(String evidence) => Transaction(
  id: TransactionId('transaction.merchant-review'),
  timing: KnownTransactionTime(_merchantCreatedAt),
  money: Money(amount: DecimalValue.parse('12'), currency: CurrencyCode('USD')),
  direction: TransactionDirection.expense,
  sourceType: TransactionSourceType.manual,
  rawCounterparty: evidence,
  transactionDate: '2026-09-01',
  provenance: [
    Provenance(
      id: ProvenanceId('provenance.merchant-review'),
      sourceType: ProvenanceSourceType.userEntry,
      capturedAt: _merchantCreatedAt,
    ),
  ],
  createdAt: _merchantCreatedAt,
  updatedAt: _merchantCreatedAt,
);
