import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:test/test.dart';

void main() {
  late _Transactions transactions;
  late _Statements statements;
  late _Groups groups;
  late _FailingEvidence evidence;
  late _ReceiptLinks links;
  late StatementServices service;
  final now = DateTime.utc(2026, 8, 29);

  setUp(() {
    transactions = _Transactions();
    statements = _Statements(transactions);
    groups = _Groups(transactions);
    evidence = _FailingEvidence();
    links = _ReceiptLinks();
    service = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      evidence: evidence,
      reconciliationLinks: links,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
  });

  test(
    'assesses count, invalid rows, aggregate and confidence before import',
    () async {
      final result = await service.assessBatch(_statement(), [
        _row('one', amount: '12', confidence: .49),
        _row('two', amount: '8', confidence: .50),
        _row('invalid', amount: null),
      ], 'source');
      final value =
          (result as ApplicationSuccess<StatementImportAssessment>).value;
      expect(value.candidateCount, 3);
      expect(value.aggregateAmount, '20');
      expect(value.lowConfidenceCount, 2);
      expect(value.invalidCount, 1);
    },
  );

  test(
    'established alias supplies canonical merchant matching evidence',
    () async {
      final merchant = Merchant(
        id: MerchantId('merchant.costco'),
        name: 'Costco',
        aliases: [
          MerchantAlias(
            id: MerchantAliasId('alias.costco.whse'),
            merchantId: MerchantId('merchant.costco'),
            alias: 'COSTCO WHSE',
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );
      final existing = _transaction(
        'costco-existing',
        amount: '12',
        paymentSourceId: 'source',
        description: 'Costco purchase',
        merchantId: merchant.id,
      );
      await transactions.save(existing);
      final resolvedService = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: _Merchants([merchant]),
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final base = _row('costco-alias');
      final statementRow = StatementRow(
        id: base.id,
        statementId: base.statementId,
        position: base.position,
        originalText: '2026-08-20 COSTCO WHSE #0147 USD 12.00',
        transactionDate: base.transactionDate,
        description: 'COSTCO WHSE #0147',
        merchantDescriptor: 'COSTCO WHSE #0147',
        amount: base.amount,
        currency: base.currency,
        direction: base.direction,
        kind: base.kind,
        confidence: base.confidence,
        status: base.status,
        merchantId: 'merchant.inferred',
        createdAt: base.createdAt,
        updatedAt: base.updatedAt,
      );

      final result = await resolvedService.assessMatches([
        statementRow,
      ], 'source');

      expect(
        (result as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
            .value[base.id]
            ?.status,
        StatementMatchStatus.matched,
      );
      expect(
        (await transactions.findById(existing.id))?.merchantId,
        merchant.id,
      );
    },
  );

  test(
    'recognizes and persists statement descriptors without transaction writes',
    () async {
      final service = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: _Merchants([
          Merchant(id: MerchantId('seven'), name: '7-Eleven'),
          Merchant(id: MerchantId('starbucks'), name: 'Starbucks'),
          Merchant(id: MerchantId('costco'), name: 'Costco'),
          Merchant(id: MerchantId('costco-gas'), name: 'Costco Gas'),
        ]),
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final rows = [
        for (final descriptor in [
          '7-ELEVEN 14315',
          'STAR BUCKS',
          'STARBUKS',
          'COSTCO GAS #0147',
          'COSTCO WHSE #0147',
          'UNKNOWN STORE 1234',
        ])
          StatementRow(
            id: descriptor,
            statementId: 'statement',
            position: 0,
            originalText: descriptor,
            merchantDescriptor: descriptor,
            status: StatementRowStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
      ];
      rows.add(
        StatementRow(
          id: 'explicit-clear',
          statementId: 'statement',
          position: 1,
          originalText: '7-ELEVEN 14315',
          merchantDescriptor: '7-ELEVEN 14315',
          sourceContext: 'Local extraction; merchantExplicitlyCleared',
          dispositionReason: 'userCorrected',
          status: StatementRowStatus.pending,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await statements.saveRows(rows);
      final before = await transactions.listAll();
      final result = await service.recognizeMerchants(rows);
      expect((result as ApplicationSuccess<Map<String, String>>).value, {
        '7-ELEVEN 14315': 'seven',
        'STAR BUCKS': 'starbucks',
        'STARBUKS': 'starbucks',
        'COSTCO GAS #0147': 'costco-gas',
        'COSTCO WHSE #0147': 'costco',
      });
      expect(rows.every((row) => row.merchantId == null), isTrue);
      expect(
        statements.rows
            .singleWhere((row) => row.id == '7-ELEVEN 14315')
            .merchantId,
        'seven',
      );
      expect(
        statements.rows
            .singleWhere((row) => row.id == 'explicit-clear')
            .merchantId,
        isNull,
      );
      expect(await transactions.listAll(), orderedEquals(before));
    },
  );

  test(
    'indexed recognition preserves evidence without catalog reads',
    () async {
      final merchant = Merchant(id: MerchantId('shop'), name: 'Example Shop');
      final repository = _IndexedMerchants([merchant]);
      final service = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: repository,
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      const descriptor = 'EXAMPLE SHOP #1234';
      final row = StatementRow(
        id: 'indexed',
        statementId: 'statement',
        position: 0,
        originalText: descriptor,
        merchantDescriptor: descriptor,
        status: StatementRowStatus.pending,
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveRows([row]);
      final before = await transactions.listAll();
      final result = await service.recognizeMerchants([row]);
      expect((result as ApplicationSuccess<Map<String, String>>).value, {
        'indexed': 'shop',
      });
      expect(repository.catalogReads, 0);
      expect(repository.lookups, ['example shop']);
      expect(statements.rows.single.originalText, descriptor);
      expect(statements.rows.single.merchantDescriptor, descriptor);
      expect(await transactions.listAll(), orderedEquals(before));
    },
  );

  test(
    'source-specific exact aliases override only their stable source',
    () async {
      final global = Merchant(
        id: MerchantId('global'),
        name: 'Global Merchant',
        aliases: [
          MerchantAlias(
            id: MerchantAliasId('alias.global'),
            merchantId: MerchantId('global'),
            alias: 'ABC Services',
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );
      final scoped = Merchant(
        id: MerchantId('scoped'),
        name: 'Scoped Merchant',
        aliases: [
          MerchantAlias(
            id: MerchantAliasId('alias.scoped'),
            merchantId: MerchantId('scoped'),
            alias: 'ABC Services',
            paymentSourceId: PaymentSourceId('source-b'),
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );
      final repository = _IndexedMerchants([global, scoped]);
      final resolver = MerchantResolutionService(repository);

      expect(
        (await resolver.resolve(
          'ABC SERVICES',
          paymentSourceId: PaymentSourceId('source-b'),
        ))?.id,
        scoped.id,
      );
      expect(
        (await resolver.resolve(
          'ABC SERVICES',
          paymentSourceId: PaymentSourceId('source-a'),
        ))?.id,
        global.id,
      );
      expect((await resolver.resolve('ABC SERVICES'))?.id, global.id);
      expect(repository.catalogReads, 0);
    },
  );

  test(
    'same-source exact conflicts are ambiguous and never fall back',
    () async {
      Merchant scoped(String id) => Merchant(
        id: MerchantId(id),
        name: '$id merchant',
        aliases: [
          MerchantAlias(
            id: MerchantAliasId('alias.$id'),
            merchantId: MerchantId(id),
            alias: 'ABC Services',
            paymentSourceId: PaymentSourceId('source-b'),
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );
      final repository = _IndexedMerchants([
        scoped('one'),
        scoped('two'),
        Merchant(id: MerchantId('fallback'), name: 'ABC Services'),
      ]);
      final resolver = MerchantResolutionService(repository);

      expect(
        await resolver.resolve(
          'ABC SERVICES',
          paymentSourceId: PaymentSourceId('source-b'),
          allowFuzzy: true,
        ),
        isNull,
      );
      expect(
        await resolver.hasAmbiguousOwnership(
          'ABC SERVICES',
          paymentSourceId: PaymentSourceId('source-b'),
        ),
        isTrue,
      );
      expect(repository.catalogReads, 0);
    },
  );

  test('indexed ambiguity and archived ownership block fallback', () async {
    final active = Merchant(id: MerchantId('active'), name: 'Example Shop');
    final archived = Merchant(
      id: MerchantId('archived'),
      name: 'Archived Shop',
      status: MerchantStatus.archived,
      aliases: [
        MerchantAlias(
          id: MerchantAliasId('archived-owner-alias'),
          merchantId: MerchantId('archived'),
          alias: 'Example Shop',
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );
    for (final owners in [
      [active, archived],
      [archived],
    ]) {
      final repository = _IndexedMerchants(owners);
      final resolver = MerchantResolutionService(repository);
      expect(await resolver.resolve('Example Shop', allowFuzzy: true), isNull);
      expect(await resolver.hasAmbiguousOwnership('Example Shop'), isTrue);
      expect(repository.catalogReads, 0);
    }
  });

  test('archived aliases are excluded from exact ownership', () async {
    final merchant = Merchant(
      id: MerchantId('shop'),
      name: 'Example Shop',
      aliases: [
        MerchantAlias(
          id: MerchantAliasId('archived-alias'),
          merchantId: MerchantId('shop'),
          alias: 'Old descriptor',
          status: MerchantMatchingStatus.archived,
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );
    final repository = _IndexedMerchants([merchant]);
    final resolver = MerchantResolutionService(repository);
    expect(await resolver.resolve('Old descriptor'), isNull);
    expect(repository.lookups, ['old descriptor']);
    expect(repository.catalogReads, 1);
  });

  test('unknown exact descriptor uses conservative fallback', () async {
    final merchant = Merchant(id: MerchantId('shop'), name: 'Starbucks');
    final repository = _IndexedMerchants([merchant]);
    final resolver = MerchantResolutionService(repository);
    expect(
      (await resolver.resolve('STARBUKS', allowFuzzy: true))?.id,
      merchant.id,
    );
    expect(repository.lookups, ['starbuks']);
    expect(repository.catalogReads, 1);
    expect(await resolver.resolve('UNKNOWN'), isNull);
  });

  test('ambiguous compact matching cannot fall through to spelling', () async {
    final repository = _IndexedMerchants([
      Merchant(id: MerchantId('one'), name: 'Star bucks'),
      Merchant(id: MerchantId('two'), name: 'Starb ucks'),
      Merchant(id: MerchantId('three'), name: 'Starbuckz'),
    ]);
    final resolver = MerchantResolutionService(repository);
    expect(await resolver.resolve('Starbucks', allowFuzzy: true), isNull);
  });

  test('unconfirmed inferred merchant does not block recognition', () async {
    final recognizedService = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: _Merchants([
        Merchant(id: MerchantId('seven'), name: '7-Eleven'),
      ]),
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final base = _row('inferred');
    final row = StatementRow(
      id: base.id,
      statementId: base.statementId,
      position: base.position,
      originalText: '7-ELEVEN 14315',
      transactionDate: base.transactionDate,
      description: '7-ELEVEN 14315',
      merchantDescriptor: '7-ELEVEN 14315',
      amount: base.amount,
      currency: base.currency,
      direction: base.direction,
      status: base.status,
      merchantId: 'merchant.unconfirmed',
      createdAt: base.createdAt,
      updatedAt: base.updatedAt,
    );
    await statements.saveRows([row]);

    final result = await recognizedService.recognizeMerchants([row]);

    expect(
      (result as ApplicationSuccess<Map<String, String>>).value[row.id],
      'seven',
    );
    expect(statements.rows.single.merchantId, 'seven');
    expect(statements.rows.single.dispositionReason, isNull);
  });

  test(
    'stale recognition cannot overwrite a newer explicit correction',
    () async {
      final recognizedService = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now.add(const Duration(minutes: 2))),
        merchants: _Merchants([
          Merchant(id: MerchantId('seven'), name: '7-Eleven'),
        ]),
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final stale = StatementRow(
        id: 'stale-recognition',
        statementId: 'statement',
        position: 4,
        originalText: '7-ELEVEN 14315 original evidence',
        transactionDate: DateTime.utc(2026, 8, 20),
        postingDate: DateTime.utc(2026, 8, 21),
        description: '7-ELEVEN 14315',
        merchantDescriptor: '7-ELEVEN 14315',
        amount: '12',
        currency: 'USD',
        direction: TransactionDirection.expense.name,
        sourceContext: 'Local extraction',
        status: StatementRowStatus.pending,
        categoryId: 'category.original',
        subcategoryId: 'subcategory.original',
        tagIds: const ['tag.original'],
        paymentSourceId: 'source',
        sourceReferenceId: 'reference.original',
        reviewReason: 'review.original',
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveRows([stale]);
      final correctedAt = now.add(const Duration(minutes: 1));
      statements.beforeMerchantCompareAndSet = () => statements.updateRow(
        StatementRow(
          id: stale.id,
          statementId: stale.statementId,
          position: 9,
          originalText: stale.originalText,
          transactionDate: DateTime.utc(2026, 8, 22),
          postingDate: DateTime.utc(2026, 8, 23),
          description: 'User corrected description',
          merchantDescriptor: stale.merchantDescriptor,
          amount: '99',
          currency: 'CAD',
          direction: TransactionDirection.refund.name,
          sourceContext:
              'Local extraction; merchantExplicitlySelected; user corrected',
          status: StatementRowStatus.unresolved,
          merchantId: 'merchant.manual',
          categoryId: 'category.corrected',
          subcategoryId: 'subcategory.corrected',
          tagIds: const ['tag.corrected'],
          paymentSourceId: 'source.corrected',
          sourceReferenceId: 'reference.corrected',
          reviewReason: 'review.corrected',
          dispositionReason: 'userCorrected',
          createdAt: stale.createdAt,
          updatedAt: correctedAt,
        ),
      );

      final result = await recognizedService.recognizeMerchants([stale]);

      expect(
        (result as ApplicationSuccess<Map<String, String>>).value[stale.id],
        'merchant.manual',
      );
      final persisted = statements.rows.single;
      expect(persisted.updatedAt, correctedAt);
      expect(persisted.merchantId, 'merchant.manual');
      expect(persisted.description, 'User corrected description');
      expect(persisted.transactionDate, DateTime.utc(2026, 8, 22));
      expect(persisted.postingDate, DateTime.utc(2026, 8, 23));
      expect(persisted.amount, '99');
      expect(persisted.currency, 'CAD');
      expect(persisted.categoryId, 'category.corrected');
      expect(persisted.subcategoryId, 'subcategory.corrected');
      expect(persisted.tagIds, ['tag.corrected']);
      expect(persisted.status, StatementRowStatus.unresolved);
      expect(persisted.dispositionReason, 'userCorrected');
    },
  );

  test(
    'recognition updates only merchant state and the row revision',
    () async {
      final recognizedService = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now.add(const Duration(minutes: 1))),
        merchants: _Merchants([
          Merchant(id: MerchantId('seven'), name: '7-Eleven'),
        ]),
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final row = StatementRow(
        id: 'preserve-unrelated',
        statementId: 'statement',
        position: 7,
        originalText: 'immutable source evidence',
        transactionDate: DateTime.utc(2026, 8, 20),
        postingDate: DateTime.utc(2026, 8, 21),
        description: 'Editable description',
        merchantDescriptor: '7-ELEVEN 14315',
        amount: '12.34',
        currency: 'USD',
        direction: TransactionDirection.expense.name,
        kind: StatementRowKind.purchase,
        confidence: 0.91,
        sourceContext: 'Local extraction',
        status: StatementRowStatus.unresolved,
        merchantId: 'merchant.unsupported',
        categoryId: 'category',
        subcategoryId: 'subcategory',
        tagIds: const ['tag-a', 'tag-b'],
        paymentSourceId: 'source',
        sourceReferenceId: 'reference',
        reviewReason: 'review',
        dispositionReason: 'needsReview',
        statusBeforeSkip: StatementRowStatus.pending,
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveRows([row]);

      await recognizedService.recognizeMerchants([row]);

      final persisted = statements.rows.single;
      expect(persisted.merchantId, 'seven');
      expect(persisted.updatedAt, now.add(const Duration(minutes: 1)));
      expect(persisted.position, row.position);
      expect(persisted.originalText, row.originalText);
      expect(persisted.transactionDate, row.transactionDate);
      expect(persisted.postingDate, row.postingDate);
      expect(persisted.description, row.description);
      expect(persisted.merchantDescriptor, row.merchantDescriptor);
      expect(persisted.amount, row.amount);
      expect(persisted.currency, row.currency);
      expect(persisted.direction, row.direction);
      expect(persisted.kind, row.kind);
      expect(persisted.confidence, row.confidence);
      expect(persisted.status, row.status);
      expect(persisted.categoryId, row.categoryId);
      expect(persisted.subcategoryId, row.subcategoryId);
      expect(persisted.tagIds, row.tagIds);
      expect(persisted.paymentSourceId, row.paymentSourceId);
      expect(persisted.sourceReferenceId, row.sourceReferenceId);
      expect(persisted.reviewReason, row.reviewReason);
      expect(persisted.dispositionReason, row.dispositionReason);
      expect(persisted.statusBeforeSkip, row.statusBeforeSkip);
      expect(persisted.createdAt, row.createdAt);
    },
  );

  test('recognition does not reopen a completed row', () async {
    final recognizedService = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now.add(const Duration(minutes: 1))),
      merchants: _Merchants([
        Merchant(id: MerchantId('seven'), name: '7-Eleven'),
      ]),
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final base = _row('completed');
    final completed = StatementRow(
      id: base.id,
      statementId: base.statementId,
      position: base.position,
      originalText: '7-ELEVEN 14315',
      transactionDate: base.transactionDate,
      description: base.description,
      merchantDescriptor: '7-ELEVEN 14315',
      amount: base.amount,
      currency: base.currency,
      direction: base.direction,
      status: StatementRowStatus.saved,
      transactionId: 'transaction.completed',
      merchantId: 'merchant.completed',
      createdAt: base.createdAt,
      updatedAt: base.updatedAt,
    );
    await statements.saveRows([completed]);

    await recognizedService.recognizeMerchants([completed]);

    expect(statements.rows.single.status, StatementRowStatus.saved);
    expect(statements.rows.single.transactionId, 'transaction.completed');
    expect(statements.rows.single.merchantId, 'merchant.completed');
    expect(statements.rows.single.updatedAt, completed.updatedAt);
  });

  test('ambiguous merchant evidence remains unresolved', () async {
    Merchant ambiguous(String id) => Merchant(
      id: MerchantId(id),
      name: 'Merchant $id',
      aliases: [
        MerchantAlias(
          id: MerchantAliasId('alias-$id'),
          merchantId: MerchantId(id),
          alias: 'SHARED SHOP',
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );
    final recognizedService = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: _Merchants([ambiguous('one'), ambiguous('two')]),
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final base = _row('ambiguous-merchant');
    final row = StatementRow(
      id: base.id,
      statementId: base.statementId,
      position: base.position,
      originalText: 'SHARED SHOP 1234',
      transactionDate: base.transactionDate,
      description: 'SHARED SHOP 1234',
      merchantDescriptor: 'SHARED SHOP 1234',
      amount: base.amount,
      currency: base.currency,
      direction: base.direction,
      status: base.status,
      merchantId: 'one',
      createdAt: base.createdAt,
      updatedAt: base.updatedAt,
    );
    await statements.saveRows([row]);

    final result = await recognizedService.recognizeMerchants([row]);

    expect((result as ApplicationSuccess<Map<String, String>>).value, isEmpty);
    expect(statements.rows.single.merchantId, isNull);
  });

  test('archived merchant evidence clears a previous inference', () async {
    final recognizedService = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: _Merchants([
        Merchant(
          id: MerchantId('archived'),
          name: 'Archived Shop',
          status: MerchantStatus.archived,
        ),
      ]),
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final base = _row('archived-merchant');
    final row = StatementRow(
      id: base.id,
      statementId: base.statementId,
      position: base.position,
      originalText: 'ARCHIVED SHOP 1234',
      transactionDate: base.transactionDate,
      description: 'ARCHIVED SHOP 1234',
      merchantDescriptor: 'ARCHIVED SHOP 1234',
      amount: base.amount,
      currency: base.currency,
      direction: base.direction,
      status: base.status,
      merchantId: 'archived',
      sourceContext: 'Local extraction; merchantInferred',
      createdAt: base.createdAt,
      updatedAt: base.updatedAt,
    );
    await statements.saveRows([row]);

    final result = await recognizedService.recognizeMerchants([row]);

    expect((result as ApplicationSuccess<Map<String, String>>).value, isEmpty);
    expect(statements.rows.single.merchantId, isNull);
  });

  test(
    'matching assessment distinguishes new and incomplete rows without writes',
    () async {
      final before = await transactions.listAll();
      final result = await service.assessMatches([
        _row('new', amount: '12'),
        _row('invalid', amount: null),
      ], 'source');
      final rows =
          (result as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value;
      expect(rows['row-new']?.status, StatementMatchStatus.notMatched);
      expect(rows['row-invalid']?.status, StatementMatchStatus.needsReview);
      expect(await transactions.listAll(), orderedEquals(before));
    },
  );

  test(
    'remembered merchant correction applies only to matching open rows',
    () async {
      final merchant = Merchant(
        id: MerchantId('merchant.costco'),
        name: 'Costco',
      );
      final aliases = _Aliases();
      final mappedService = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: _Merchants([merchant]),
        merchantAliases: aliases,
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      await transactions.save(
        _transaction(
          'existing-costco',
          amount: '11',
          paymentSourceId: 'source',
          description: 'Costco purchase',
          merchantId: merchant.id,
        ),
      );
      for (final id in ['ambiguous-costco-a', 'ambiguous-costco-b']) {
        await transactions.save(
          _transaction(
            id,
            amount: '15',
            paymentSourceId: 'source',
            description: 'Costco purchase',
            merchantId: merchant.id,
          ),
        );
      }
      final before = await transactions.listAll();
      final selected = _row('costco-selected', amount: '11');
      final repeated = _row('costco-repeated', amount: '40');
      final additional = [
        _row('costco-third', amount: '80'),
        _row('costco-fourth', amount: '120'),
        _row('costco-fifth', amount: '15'),
      ];
      final deferred = _row(
        'costco-deferred',
        status: StatementRowStatus.deferred,
      );
      final unrelated = _row('other');
      StatementRow withDescriptor(
        StatementRow row,
        String descriptor, {
        String? merchantId,
      }) => StatementRow(
        id: row.id,
        statementId: row.statementId,
        position: row.position,
        originalText: descriptor,
        transactionDate: row.transactionDate,
        postingDate: row.postingDate,
        description: descriptor,
        merchantDescriptor: descriptor,
        amount: row.amount,
        currency: row.currency,
        direction: row.direction,
        kind: row.kind,
        confidence: row.confidence,
        status: row.status,
        merchantId: merchantId,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );
      await statements.saveRows([
        withDescriptor(selected, 'COSTCO WHSE #0147'),
        withDescriptor(
          repeated,
          'COSTCO WHSE #0147',
          merchantId: 'merchant.inferred',
        ),
        for (final row in additional) withDescriptor(row, 'COSTCO WHSE #0147'),
        withDescriptor(deferred, 'COSTCO WHSE #0147'),
        unrelated,
      ]);

      final result = await mappedService.correctAndRememberMerchant(
        withDescriptor(
          selected,
          'COSTCO WHSE #0147',
          merchantId: merchant.id.value,
        ),
        rememberMapping: true,
      );

      expect(result, isA<ApplicationSuccess<void>>());
      expect(aliases.values.single.normalizedAlias, 'costco whse');
      for (final row in [selected, repeated, ...additional]) {
        expect(
          statements.rows.singleWhere((value) => value.id == row.id).merchantId,
          merchant.id.value,
        );
      }
      final reassessmentService = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: _Merchants([
          Merchant(
            id: merchant.id,
            name: merchant.name,
            aliases: aliases.values,
          ),
        ]),
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final eligibleIds = [
        selected,
        repeated,
        ...additional,
      ].map((row) => row.id).toSet();
      final assessment = await reassessmentService.assessMatches(
        statements.rows.where((row) => eligibleIds.contains(row.id)).toList(),
        'source',
      );
      final matches =
          (assessment
                  as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value;
      expect(matches, hasLength(5));
      expect(matches[selected.id]?.status, StatementMatchStatus.matched);
      expect(matches[selected.id]?.transaction?.id, 'existing-costco');
      expect(matches[repeated.id]?.status, StatementMatchStatus.notMatched);
      expect(
        matches[additional[0].id]?.status,
        StatementMatchStatus.notMatched,
      );
      expect(
        matches[additional[1].id]?.status,
        StatementMatchStatus.notMatched,
      );
      expect(
        matches[additional[2].id]?.status,
        StatementMatchStatus.needsReview,
      );
      expect(await transactions.listAll(), orderedEquals(before));
      expect(
        statements.rows.singleWhere((row) => row.id == repeated.id).merchantId,
        merchant.id.value,
      );
      expect(
        statements.rows.singleWhere((row) => row.id == deferred.id).merchantId,
        isNull,
      );
      expect(
        statements.rows.singleWhere((row) => row.id == unrelated.id).merchantId,
        isNull,
      );
    },
  );

  test(
    'explicit correction remembers a source-scoped alias without financial writes',
    () async {
      final before = await transactions.listAll();
      final merchant = Merchant(
        id: MerchantId('merchant.scoped'),
        name: 'Scoped',
      );
      final aliases = _Aliases();
      statements.assignedSource = 'source-stable-id';
      final mappedService = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: _Merchants([merchant]),
        merchantAliases: aliases,
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final selected = _row(
        'scoped-selected',
        merchantDescriptor: 'ABC SERVICES #1234',
        merchantId: merchant.id.value,
        dispositionReason: 'userCorrected',
      );
      await statements.saveRows([selected]);

      final result = await mappedService.correctAndRememberMerchant(
        selected,
        rememberMapping: true,
      );

      expect(result, isA<ApplicationSuccess<void>>());
      expect(
        aliases.values.single.paymentSourceId,
        PaymentSourceId('source-stable-id'),
      );
      expect(aliases.values.single.normalizedAlias, 'abc services');
      expect(
        aliases.values.single.provenance,
        MerchantAliasProvenance.userConfirmed,
      );
      expect(await transactions.listAll(), orderedEquals(before));
    },
  );

  test('stale and finalized statement edits cannot learn mappings', () async {
    final patterns = _Patterns();
    final aliases = _AtomicAliases(patterns);
    final service = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: _LearningMerchants(aliases, patterns),
      merchantAliases: aliases,
      merchantPatterns: patterns,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final selected = _row(
      'stale',
      merchantDescriptor: 'COSTCO WHSE #0147',
      merchantId: 'alpha',
      dispositionReason: 'userCorrected',
    );
    await statements.saveRows([selected]);
    expect(
      await service.correctAndRememberMerchant(
        selected,
        rememberMapping: false,
        expectedUpdatedAt: selected.updatedAt,
      ),
      isA<ApplicationSuccess<void>>(),
    );
    final current = statements.rows.single;
    expect(current.updatedAt.isAfter(selected.updatedAt), isTrue);
    expect(
      await service.correctAndRememberMerchant(
        selected,
        rememberMapping: true,
        expectedUpdatedAt: selected.updatedAt,
      ),
      isA<ApplicationFailure<void>>(),
    );
    expect(statements.rows.single, same(current));
    final finalized = _row(
      'stale',
      status: StatementRowStatus.saved,
      transactionId: 'existing-transaction',
    );
    await statements.updateRow(finalized);
    expect(
      await service.correctAndRememberMerchant(
        selected,
        rememberMapping: true,
        expectedUpdatedAt: finalized.updatedAt,
      ),
      isA<ApplicationFailure<void>>(),
    );
    expect(statements.rows.single, same(finalized));
    expect(aliases.values, isEmpty);
    expect(patterns.values, isEmpty);
  });

  test('same statement row can learn independently for two sources', () async {
    statements.assignedSource = 'card-a';
    final patterns = _Patterns();
    final aliases = _AtomicAliases(patterns);
    final service = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: _LearningMerchants(aliases, patterns),
      merchantAliases: aliases,
      merchantPatterns: patterns,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final selected = _row(
      'source-reassignment',
      merchantDescriptor: 'COSTCO WHSE #0147',
      merchantId: 'alpha',
      dispositionReason: 'userCorrected',
    );
    await statements.saveRows([selected]);
    expect(
      await service.correctAndRememberMerchant(selected, rememberMapping: true),
      isA<ApplicationSuccess<void>>(),
    );
    statements.assignedSource = 'card-b';
    expect(
      await service.correctAndRememberMerchant(
        statements.rows.single,
        rememberMapping: true,
      ),
      isA<ApplicationSuccess<void>>(),
    );
    expect(aliases.values.map((alias) => alias.id).toSet(), hasLength(2));
    expect(
      aliases.values.map((alias) => alias.paymentSourceId),
      unorderedEquals([PaymentSourceId('card-a'), PaymentSourceId('card-b')]),
    );
    expect(patterns.values, hasLength(2));
  });

  test('archived merchant mappings cannot be transferred', () async {
    statements.assignedSource = 'card';
    final patterns = _Patterns();
    final aliases = _AtomicAliases(patterns);
    final catalog = _LearningMerchants(aliases, patterns);
    final service = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: catalog,
      merchantAliases: aliases,
      merchantPatterns: patterns,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    StatementRow selected(String merchant) => _row(
      'archive-protection',
      merchantDescriptor: 'COSTCO WHSE #0147',
      merchantId: merchant,
      dispositionReason: 'userCorrected',
    );
    await statements.saveRows([selected('alpha')]);
    expect(
      await service.correctAndRememberMerchant(
        selected('alpha'),
        rememberMapping: true,
      ),
      isA<ApplicationSuccess<void>>(),
    );
    catalog.archived.add('alpha');
    final current = statements.rows.single;
    expect(
      await service.correctAndRememberMerchant(
        selected('beta'),
        rememberMapping: true,
        expectedUpdatedAt: current.updatedAt,
      ),
      isA<ApplicationFailure<void>>(),
    );
    expect(statements.rows.single, same(current));
    expect(aliases.values.single.status, MerchantMatchingStatus.active);
    expect(patterns.values.single.status, MerchantMatchingStatus.active);
    expect(aliases.values.single.merchantId, MerchantId('alpha'));
    expect(patterns.values.single.merchantId, MerchantId('alpha'));
  });

  test('learned merchant ownership can be corrected and retried', () async {
    final source = PaymentSourceId('source-stable-id');
    statements.assignedSource = source.value;
    final patterns = _Patterns();
    final aliases = _AtomicAliases(patterns);
    final catalog = _LearningMerchants(aliases, patterns);
    final mappedService = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: catalog,
      merchantAliases: aliases,
      merchantPatterns: patterns,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    StatementRow selected(String merchant) => _row(
      'learned',
      merchantDescriptor: 'COSTCO WHSE #0147',
      merchantId: merchant,
      dispositionReason: 'userCorrected',
    );
    final unrelated = _row(
      'unrelated',
      merchantDescriptor: 'Completely unrelated',
      merchantId: 'existing-inference',
    );
    await statements.saveRows([selected('alpha'), unrelated]);
    final before = await transactions.listAll();
    expect(
      await mappedService.correctAndRememberMerchant(
        selected('alpha'),
        rememberMapping: true,
      ),
      isA<ApplicationSuccess<void>>(),
    );
    expect(patterns.values.single.merchantId, MerchantId('alpha'));
    patterns.failSaves = true;
    expect(
      await mappedService.correctAndRememberMerchant(
        selected('beta'),
        rememberMapping: true,
        expectedUpdatedAt: statements.rows
            .singleWhere((row) => row.id == selected('beta').id)
            .updatedAt,
      ),
      isA<ApplicationFailure<void>>(),
    );
    expect(patterns.values.single.merchantId, MerchantId('alpha'));
    expect(aliases.values.single.merchantId, MerchantId('alpha'));
    patterns.failSaves = false;
    expect(
      await mappedService.correctAndRememberMerchant(
        selected('beta'),
        rememberMapping: true,
        expectedUpdatedAt: statements.rows
            .singleWhere((row) => row.id == selected('beta').id)
            .updatedAt,
      ),
      isA<ApplicationSuccess<void>>(),
    );
    expect(
      await mappedService.correctAndRememberMerchant(
        selected('beta'),
        rememberMapping: true,
        expectedUpdatedAt: statements.rows
            .singleWhere((row) => row.id == selected('beta').id)
            .updatedAt,
      ),
      isA<ApplicationSuccess<void>>(),
    );
    expect(
      patterns.values
          .where((value) => value.status == MerchantMatchingStatus.active)
          .single
          .merchantId,
      MerchantId('beta'),
    );
    expect(
      aliases.values
          .where((value) => value.status == MerchantMatchingStatus.active)
          .single
          .merchantId,
      MerchantId('beta'),
    );
    expect(
      statements.rows.singleWhere((row) => row.id == unrelated.id).merchantId,
      unrelated.merchantId,
    );
    expect(await transactions.listAll(), orderedEquals(before));
  });

  test('explicit confirmation promotes an existing alias', () async {
    final source = PaymentSourceId('source-stable-id');
    final alias = MerchantAlias(
      id: MerchantAliasId('alias.legacy'),
      merchantId: MerchantId('merchant.scoped'),
      alias: 'ABC Services',
      paymentSourceId: source,
      createdAt: now.subtract(const Duration(days: 1)),
      updatedAt: now,
    );
    final merchant = Merchant(
      id: alias.merchantId,
      name: 'Scoped Merchant',
      aliases: [alias],
    );
    final aliases = _Aliases();
    await aliases.save(alias);
    statements.assignedSource = source.value;
    final service = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: _Merchants([merchant]),
      merchantAliases: aliases,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final selected = _row(
      'promoted',
      merchantDescriptor: 'ABC Services',
      merchantId: merchant.id.value,
      dispositionReason: 'userCorrected',
    );
    await statements.saveRows([selected]);
    final result = await service.correctAndRememberMerchant(
      selected,
      rememberMapping: true,
    );
    expect(result, isA<ApplicationSuccess<void>>());
    final saved = aliases.values.single;
    expect(saved.id, alias.id);
    expect(saved.alias, alias.alias);
    expect(saved.createdAt, alias.createdAt);
    expect(saved.paymentSourceId, source);
    expect(saved.provenance, MerchantAliasProvenance.userConfirmed);
  });

  test('inferred aliases never override established ownership', () async {
    final source = PaymentSourceId('source-b');
    Merchant owner(String id, MerchantAliasProvenance provenance) => Merchant(
      id: MerchantId(id),
      name: '$id merchant',
      aliases: [
        MerchantAlias(
          id: MerchantAliasId('alias.$id'),
          merchantId: MerchantId(id),
          alias: 'ABC Services',
          paymentSourceId: source,
          provenance: provenance,
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );
    final inferred = owner('inferred', MerchantAliasProvenance.inferred);
    final confirmed = owner('confirmed', MerchantAliasProvenance.userConfirmed);
    for (final repository in [
      _Merchants([inferred, confirmed]),
      _IndexedMerchants([inferred, confirmed]),
    ]) {
      final resolver = MerchantResolutionService(repository);
      expect(
        (await resolver.resolve('ABC Services', paymentSourceId: source))?.id,
        confirmed.id,
      );
      expect(
        await resolver.hasAmbiguousOwnership(
          'ABC Services',
          paymentSourceId: source,
        ),
        isFalse,
      );
    }
    expect(
      await MerchantResolutionService(
        _Merchants([inferred]),
      ).resolve('ABC Services', paymentSourceId: source),
      isNull,
    );
  });

  test('explicit confirmation can override another inferred alias', () async {
    final source = PaymentSourceId('source-stable-id');
    final inferred = MerchantAlias(
      id: MerchantAliasId('alias.inferred'),
      merchantId: MerchantId('merchant.inferred'),
      alias: 'ABC Services',
      paymentSourceId: source,
      provenance: MerchantAliasProvenance.inferred,
      createdAt: now,
      updatedAt: now,
    );
    final merchant = Merchant(
      id: MerchantId('merchant.confirmed'),
      name: 'Confirmed Merchant',
    );
    final aliases = _Aliases();
    await aliases.save(inferred);
    statements.assignedSource = source.value;
    final service = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: _Merchants([
        merchant,
        Merchant(
          id: inferred.merchantId,
          name: 'Inferred Merchant',
          aliases: [inferred],
        ),
      ]),
      merchantAliases: aliases,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final selected = _row(
      'confirmed-over-inferred',
      merchantDescriptor: 'ABC Services',
      merchantId: merchant.id.value,
      dispositionReason: 'userCorrected',
    );
    await statements.saveRows([selected]);
    final result = await service.correctAndRememberMerchant(
      selected,
      rememberMapping: true,
    );
    expect(result, isA<ApplicationSuccess<void>>());
    expect(aliases.values, hasLength(2));
    final confirmed = aliases.values.singleWhere(
      (alias) => alias.merchantId == merchant.id,
    );
    expect(confirmed.provenance, MerchantAliasProvenance.userConfirmed);
    expect(confirmed.paymentSourceId, source);
  });

  test('ambiguous merchant ownership blocks history classification', () async {
    Merchant owner(String id) => Merchant(
      id: MerchantId(id),
      name: '$id merchant',
      aliases: [
        MerchantAlias(
          id: MerchantAliasId('alias.$id'),
          merchantId: MerchantId(id),
          alias: 'ABC Services',
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );
    final first = owner('first');
    final second = owner('second');
    await transactions.save(
      _transaction(
        'history',
        amount: '12',
        categoryId: 'category.food',
        description: 'ABC Services',
        merchantId: first.id,
      ),
    );
    for (final repository in [
      _Merchants([first, second]),
      _IndexedMerchants([first, second]),
    ]) {
      final classifier = ProposeTransactionClassification(
        transactions,
        repository,
      );
      final result = await classifier.call(description: 'ABC Services');
      final proposal =
          (result as ApplicationSuccess<ClassificationProposal>).value;
      expect(proposal.source, ClassificationSource.unresolved);
      expect(proposal.categoryId, isNull);
      expect(proposal.merchantId, isNull);
    }
  });

  test('partial merchant propagation resumes without edits lost', () async {
    final before = await transactions.listAll();
    final merchant = Merchant(
      id: MerchantId('merchant.costco'),
      name: 'Costco',
    );
    final aliases = _Aliases();
    final catalog = _Merchants([merchant]);
    StatementServices createService() => StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: catalog,
      merchantAliases: aliases,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    const descriptor = 'COSTCO WHSE #0147';
    final selected = _row(
      'selected',
      merchantDescriptor: descriptor,
      merchantId: merchant.id.value,
      dispositionReason: 'userCorrected',
    );
    final first = _row('first', merchantDescriptor: descriptor);
    final second = _row('second', merchantDescriptor: descriptor);
    final explicit = _row(
      'explicit',
      merchantDescriptor: descriptor,
      merchantId: 'merchant.other',
      dispositionReason: 'userCorrected',
    );
    await statements.saveRows([selected, first, second, explicit]);
    statements.beforeMerchantCompareAndSet = () async {
      statements.beforeMerchantCompareAndSet = () async {
        throw const RepositoryException(
          RepositoryFailureCode.unavailable,
          'injected propagation failure',
        );
      };
    };
    expect(
      await createService().correctAndRememberMerchant(
        selected,
        rememberMapping: true,
      ),
      isA<ApplicationFailure<void>>(),
    );
    StatementRow persisted(StatementRow row) =>
        statements.rows.singleWhere((value) => value.id == row.id);
    expect(persisted(first).merchantId, merchant.id.value);
    expect(persisted(second).merchantId, isNull);
    expect(
      persisted(selected).sourceContext,
      contains('merchantMappingPending'),
    );
    expect(aliases.values, hasLength(1));
    final revision = persisted(first).updatedAt;
    expect(
      await createService().correctAndRememberMerchant(
        persisted(selected),
        rememberMapping: true,
      ),
      isA<ApplicationSuccess<void>>(),
    );
    expect(persisted(first).updatedAt, revision);
    expect(persisted(second).merchantId, merchant.id.value);
    expect(persisted(explicit).merchantId, 'merchant.other');
    expect(
      persisted(selected).sourceContext,
      isNot(contains('merchantMappingPending')),
    );
    expect(aliases.values, hasLength(1));
    expect(await transactions.listAll(), orderedEquals(before));
  });

  test(
    'failed alias persistence leaves a durable retryable merchant correction',
    () async {
      final merchant = Merchant(
        id: MerchantId('merchant.costco'),
        name: 'Costco',
      );
      final aliases = _Aliases()..failSaves = true;
      final mappedService = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: _Merchants([merchant]),
        merchantAliases: aliases,
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final original = _row('retry-alias');
      await statements.saveRows([original]);
      final corrected = StatementRow(
        id: original.id,
        statementId: original.statementId,
        position: original.position,
        originalText: '2026-08-20 COSTCO WHSE #0147 USD 12.00',
        transactionDate: original.transactionDate,
        description: 'Costco correction',
        merchantDescriptor: 'COSTCO WHSE #0147',
        amount: original.amount,
        currency: original.currency,
        direction: original.direction,
        kind: original.kind,
        confidence: original.confidence,
        status: original.status,
        merchantId: merchant.id.value,
        dispositionReason: 'userCorrected',
        createdAt: original.createdAt,
        updatedAt: original.updatedAt,
      );

      final failed = await mappedService.correctAndRememberMerchant(
        corrected,
        rememberMapping: true,
      );

      expect(failed, isA<ApplicationFailure<void>>());
      expect(aliases.values, isEmpty);
      expect(statements.rows.single.merchantId, merchant.id.value);
      expect(statements.rows.single.dispositionReason, 'userCorrected');
      expect(
        statements.rows.single.sourceContext,
        contains('merchantMappingPending'),
      );

      aliases.failSaves = false;
      final retried = await mappedService.correctAndRememberMerchant(
        statements.rows.single,
        rememberMapping: true,
      );

      expect(retried, isA<ApplicationSuccess<void>>());
      expect(aliases.values, hasLength(1));
      expect(aliases.values.single.alias, 'COSTCO WHSE #0147');
      expect(statements.rows.single.dispositionReason, 'userCorrected');
      expect(
        statements.rows.single.sourceContext,
        isNot(contains('merchantMappingPending')),
      );
    },
  );

  test('rejects remembering an alias that is another merchant name', () async {
    final selected = Merchant(
      id: MerchantId('merchant.selected'),
      name: 'Costco',
    );
    final canonical = Merchant(
      id: MerchantId('merchant.target'),
      name: 'Target',
    );
    final aliases = _Aliases();
    final mappedService = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      merchants: _Merchants([selected, canonical]),
      merchantAliases: aliases,
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    final before = await transactions.listAll();
    final row = _row('canonical-collision');
    await statements.saveRows([row]);
    final result = await mappedService.correctAndRememberMerchant(
      StatementRow(
        id: row.id,
        statementId: row.statementId,
        position: row.position,
        originalText: row.originalText,
        transactionDate: row.transactionDate,
        description: 'Target',
        merchantDescriptor: 'Target',
        amount: row.amount,
        currency: row.currency,
        direction: row.direction,
        kind: row.kind,
        confidence: row.confidence,
        status: row.status,
        merchantId: selected.id.value,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      ),
      rememberMapping: true,
    );

    expect(result, isA<ApplicationFailure<void>>());
    expect(aliases.values, isEmpty);
    expect(statements.rows.single.merchantId, isNull);
    expect(statements.rows.single.description, row.description);
    expect(await transactions.listAll(), orderedEquals(before));
  });

  test(
    'classifies a 19-item statement without changing existing purchases',
    () async {
      for (var index = 0; index < 5; index++) {
        await transactions.save(
          _transaction(
            'purchase-$index',
            amount: '${(index + 1) * 20}',
            paymentSourceId: 'source',
            description: 'Merchant matched-$index',
          ),
        );
      }
      for (final id in ['ambiguous-a', 'ambiguous-b']) {
        await transactions.save(
          _transaction(
            id,
            amount: '150',
            paymentSourceId: 'source',
            description: 'Merchant ambiguous',
          ),
        );
      }
      final before = await transactions.listAll();
      final fixture = [
        for (var index = 0; index < 5; index++)
          _row('matched-$index', amount: '${(index + 1) * 20}'),
        for (var index = 0; index < 12; index++)
          _row('new-$index', amount: '${index + 200}'),
        _row('ambiguous', amount: '150'),
        _row('payment', amount: '100', kind: StatementRowKind.payment),
      ];
      final result = await service.assessMatches(fixture, 'source');
      final rows =
          (result as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value;
      expect(
        rows.values.where((row) => row.status == StatementMatchStatus.matched),
        hasLength(5),
      );
      expect(
        rows.values.where(
          (row) => row.status == StatementMatchStatus.notMatched,
        ),
        hasLength(12),
      );
      expect(
        rows.values.where(
          (row) => row.status == StatementMatchStatus.needsReview,
        ),
        hasLength(2),
      );
      expect(await transactions.listAll(), orderedEquals(before));
      final stale = Map<String, StatementMatchAssessment>.of(rows)
        ..remove('row-matched-0');
      final rejected = await service.importBatch(
        _statement(),
        fixture,
        'source',
        reviewedMatches: stale,
      );
      expect(rejected, isA<ApplicationFailure<StatementImportSummary>>());
      expect(await transactions.listAll(), orderedEquals(before));
      expect(await statements.listRows('statement'), isEmpty);
      final confirmation = await service.importBatch(
        _statement(),
        fixture,
        'source',
        reviewedMatches: rows,
      );
      final summary =
          (confirmation as ApplicationSuccess<StatementImportSummary>).value;
      expect(summary.linked, 5);
      expect(summary.imported, 12);
      expect(summary.needsReview + summary.possibleDuplicates, 2);
      final stored = await statements.listRows('statement');
      expect(
        stored.where((row) => row.status == StatementRowStatus.linked),
        hasLength(5),
      );
      expect(
        stored.where((row) => row.status == StatementRowStatus.unresolved),
        hasLength(2),
      );
      final confirmedTransactions = await transactions.listAll();
      expect(confirmedTransactions, hasLength(before.length + 12));
      expect(confirmedTransactions, containsAll(before));
      final retryAssessment = await service.assessMatches(stored, 'source');
      final retry = await service.importBatch(
        _statement(),
        stored,
        'source',
        reviewedMatches:
            (retryAssessment
                    as ApplicationSuccess<
                      Map<String, StatementMatchAssessment>
                    >)
                .value,
      );
      final retrySummary =
          (retry as ApplicationSuccess<StatementImportSummary>).value;
      expect(retrySummary.linked, 0);
      expect(retrySummary.imported, 0);
      expect(
        await transactions.listAll(),
        orderedEquals(confirmedTransactions),
      );
    },
  );

  test(
    'a low-confidence exact match stays unresolved after confirmation',
    () async {
      await transactions.save(
        _transaction(
          'existing-low',
          amount: '32',
          paymentSourceId: 'source',
          description: 'Merchant uncertain',
        ),
      );
      final row = _row('uncertain', amount: '32', confidence: .5);
      final result = await service.assessMatches([row], 'source');
      final assessed =
          (result as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value;
      expect(assessed[row.id]?.status, StatementMatchStatus.needsReview);
      final confirmation = await service.importBatch(
        _statement(),
        [row],
        'source',
        reviewedMatches: assessed,
      );
      final summary =
          (confirmation as ApplicationSuccess<StatementImportSummary>).value;
      expect(summary.linked, 0);
      expect(summary.imported, 0);
      expect(
        (await statements.listRows('statement')).single.status,
        StatementRowStatus.unresolved,
      );
    },
  );

  test(
    'receipt evidence matches without creating a second purchase on retry',
    () async {
      final receipt = _transaction(
        'receipt',
        amount: '40',
        paymentSourceId: 'source',
        description: 'Merchant receipt',
        sourceType: TransactionSourceType.evidenceCapture,
      );
      await transactions.save(receipt);
      final before = await transactions.listAll();
      final row = _row('receipt', amount: '40');
      final assessed =
          (await service.assessMatches([row], 'source')
                  as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value;
      expect(assessed[row.id]?.transaction?.id, 'receipt');
      final result = await service.importBatch(
        _statement(),
        [row],
        'source',
        reviewedMatches: assessed,
      );
      expect(
        (result as ApplicationSuccess<StatementImportSummary>).value.linked,
        1,
      );
      final persisted = (await statements.listRows('statement')).single;
      final retried = await service.importBatch(
        _statement(),
        [persisted],
        'source',
        reviewedMatches: assessed,
      );
      expect(
        (retried as ApplicationSuccess<StatementImportSummary>).value.imported,
        0,
      );
      expect(await transactions.listAll(), orderedEquals(before));
    },
  );

  test(
    'posting-only receipt matches and multiple receipt matches require review',
    () async {
      final row = _row(
        'receipt',
        amount: '40',
        postingDate: DateTime.utc(2026, 8, 24),
      );
      await transactions.save(
        _transaction(
          'posted',
          amount: '40',
          paymentSourceId: 'source',
          description: 'Merchant receipt',
          transactionDate: '2026-08-24',
          sourceType: TransactionSourceType.evidenceCapture,
        ),
      );
      final likely = await service.likelyMatches(row, 'source');
      expect(
        (likely as ApplicationSuccess<List<ReconciliationMatchCandidate>>)
            .value
            .single
            .transaction
            .id,
        'posted',
      );
      final posting = await service.assessMatches([row], 'source');
      expect(
        (posting as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
            .value[row.id]
            ?.status,
        StatementMatchStatus.needsReview,
      );
      for (final id in ['receipt-one', 'receipt-two']) {
        await transactions.save(
          _transaction(
            id,
            amount: '40',
            paymentSourceId: 'source',
            description: 'Merchant receipt',
            sourceType: TransactionSourceType.evidenceCapture,
          ),
        );
      }
      final ambiguous = await service.assessMatches([row], 'source');
      expect(
        (ambiguous as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
            .value[row.id]
            ?.status,
        StatementMatchStatus.needsReview,
      );
    },
  );

  test(
    'already reconciled receipt is never offered as a link target',
    () async {
      await transactions.save(
        _transaction(
          'receipt',
          amount: '40',
          paymentSourceId: 'source',
          description: 'Merchant receipt',
          transactionDate: '2026-08-24',
          sourceType: TransactionSourceType.evidenceCapture,
        ),
      );
      await transactions.save(
        _transaction(
          'payment',
          amount: '40',
          paymentSourceId: 'source',
          description: 'Merchant receipt',
          transactionDate: '2026-08-30',
        ),
      );
      await links.save(
        ReconciliationLink(
          id: 'confirmed',
          candidateId: 'candidate',
          receiptTransactionId: TransactionId('receipt'),
          paymentTransactionId: TransactionId('payment'),
          createdAt: now,
        ),
      );
      final row = _row(
        'receipt',
        amount: '40',
        postingDate: DateTime.utc(2026, 8, 24),
      );
      final assessed = await service.assessMatches([row], 'source');
      expect(
        (assessed as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
            .value[row.id]
            ?.status,
        StatementMatchStatus.needsReview,
      );
      final targets =
          (await service.likelyMatches(row, 'source')
                  as ApplicationSuccess<List<ReconciliationMatchCandidate>>)
              .value;
      expect(targets.single.transaction.id, 'payment');
      await service.create(_statement(), [row]);
      final before = await transactions.listAll();
      expect(
        await service.link(row, 'payment'),
        isA<ApplicationSuccess<void>>(),
      );
      expect(await transactions.listAll(), orderedEquals(before));
      expect(
        await service.link(row, 'receipt'),
        isA<ApplicationFailure<void>>(),
      );
      expect(
        links.values.single.paymentTransactionId,
        TransactionId('payment'),
      );
    },
  );

  test(
    'low-confidence unmatched purchases cannot enter an eligible batch',
    () async {
      final row = _row('unmatched', amount: '82', confidence: .5);
      final assessed =
          (await service.assessMatches([row], 'source')
                  as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value;
      expect(assessed[row.id]?.reviewReason, 'statementLowConfidence');
      final confirmation = await service.importBatch(
        _statement(),
        [row],
        'source',
        reviewedMatches: assessed,
      );
      expect(
        (confirmation as ApplicationSuccess<StatementImportSummary>)
            .value
            .imported,
        0,
      );
      expect(
        (await statements.listRows('statement')).single.status,
        StatementRowStatus.unresolved,
      );
      final corrected = _row(
        'unmatched',
        amount: '82',
        confidence: .5,
        dispositionReason: 'userCorrected',
      );
      expect(await service.correct(corrected), isA<ApplicationSuccess<void>>());
      final refreshed = await service.assessMatches([corrected], 'source');
      expect(
        (refreshed as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
            .value[corrected.id]
            ?.status,
        StatementMatchStatus.notMatched,
      );
    },
  );

  test(
    'a resumed row still requires explicit creation when a new duplicate cannot be linked',
    () async {
      final row = _row('deferred-copy', amount: '12', confidence: .4);
      await service.create(_statement(), [row]);
      expect(
        await service.setDisposition(row, StatementRowStatus.deferred),
        isA<ApplicationSuccess<void>>(),
      );
      final deferred = (await statements.listRows('statement')).single;
      await transactions.save(
        _transaction(
          'other-source',
          amount: '12',
          paymentSourceId: 'another-source',
        ),
      );
      final strict = await service.duplicates(deferred);
      expect(
        (strict as ApplicationSuccess<DuplicateTransactionCheckResult>)
            .value
            .candidates,
        hasLength(1),
      );
      final eligible = await service.duplicates(
        deferred,
        eligibleForSource: 'source',
      );
      expect(
        (eligible as ApplicationSuccess<DuplicateTransactionCheckResult>)
            .value
            .candidates,
        isEmpty,
      );
      final before = await transactions.listAll();
      expect(
        await service.save(deferred, 'source'),
        isA<ApplicationFailure<TransactionDto>>(),
      );
      expect(await transactions.listAll(), orderedEquals(before));
      expect(
        (await statements.listRows('statement')).single.status,
        StatementRowStatus.deferred,
      );
    },
  );

  test(
    'confirmed separate purchase retains Keep Both when follow-up fails',
    () async {
      await transactions.save(_transaction('existing-separate', amount: '12'));
      final row = _row('separate-after-failure');
      final statement = _statement();
      await service.create(statement, [row]);
      groups.failSaves = true;
      expect(
        await service.save(row, 'source', allowCreateNew: true),
        isA<ApplicationFailure<TransactionDto>>(),
      );
      final stored = (await statements.listRows(statement.id)).single;
      expect(stored.status, StatementRowStatus.saved);
      final committed = await transactions.listAll();
      expect(
        (await service.missingStatementEvidence(statement, [stored])
                as ApplicationSuccess<Set<String>>)
            .value,
        {row.id},
      );
      groups.failSaves = false;
      expect(
        await service.repairConfirmedStatementRow(statement.id, row.id),
        isA<ApplicationSuccess<void>>(),
      );
      expect(
        (await groups.list()).single.status,
        DuplicateCandidateGroupStatus.keepBoth,
      );
      expect(
        (await statements.listRows(statement.id)).single.dispositionReason,
        'createNew',
      );
      expect(await transactions.listAll(), orderedEquals(committed));
    },
  );

  test('pending statement evidence keeps a resolved group visible', () async {
    final row = _row('pending-evidence', status: StatementRowStatus.unresolved);
    await service.create(_statement(), [row]);
    final decision = DuplicateCandidateGroup(
      id: 'keep-both',
      transactionIds: [TransactionId('one'), TransactionId('two')],
      duplicateKey: DuplicateTransactionKey(
        transactionDate: '2026-08-20',
        amount: DecimalValue.parse('12'),
        currency: 'USD',
        direction: 'expense',
      ),
      status: DuplicateCandidateGroupStatus.keepBoth,
      statementRows: [
        DuplicateCandidateStatementRow(
          statementId: row.statementId,
          rowId: row.id,
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    await groups.save(decision);
    final list = ListDuplicateCandidateGroups(groups, statements: statements);
    final result = await list();
    expect(
      (result as ApplicationSuccess<List<DuplicateCandidateGroup>>).value,
      [decision],
    );
    expect(
      (await groups.list()).single.status,
      DuplicateCandidateGroupStatus.keepBoth,
    );
    final persisted = (await statements.listRows('statement')).single;
    await service.setDisposition(persisted, StatementRowStatus.deferred);
    final deferred = await list();
    expect(
      (deferred as ApplicationSuccess<List<DuplicateCandidateGroup>>).value,
      isEmpty,
    );
  });

  test('creating a same-key purchase cannot reset a consolidation', () async {
    final row = _row('consolidation', status: StatementRowStatus.unresolved);
    await service.create(_statement(), [row]);
    final representative = TransactionId('representative');
    final group = DuplicateCandidateGroup(
      id: 'consolidated',
      transactionIds: [representative, TransactionId('suppressed')],
      duplicateKey: DuplicateTransactionKey(
        transactionDate: '2026-08-20',
        amount: DecimalValue.parse('12'),
        currency: 'USD',
        direction: 'expense',
      ),
      status: DuplicateCandidateGroupStatus.consolidated,
      selectedTransactionId: representative,
      createdAt: now,
      updatedAt: now,
    );
    await groups.save(group);
    final before = await transactions.listAll();
    final automatic = await service.assessMatches(
      [_row('unreviewed-copy', status: StatementRowStatus.deferred)],
      'source',
      includeDeferred: true,
    );
    expect(
      (automatic as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
          .value['row-unreviewed-copy']
          ?.status,
      StatementMatchStatus.needsReview,
    );
    expect(
      await service.save(row, 'source'),
      isA<ApplicationFailure<TransactionDto>>(),
    );
    expect(await transactions.listAll(), orderedEquals(before));
    final result = await service.save(row, 'source', allowCreateNew: true);
    expect(result, isA<ApplicationSuccess<TransactionDto>>());
    expect(await transactions.listAll(), hasLength(before.length + 1));
    expect(await transactions.listAll(), containsAll(before));
    final saved = (await statements.listRows('statement')).single;
    expect(
      saved.dispositionReason,
      group.duplicateKey.distinctStatementDisposition,
    );
    expect(
      (await groups.list()).single.status,
      DuplicateCandidateGroupStatus.consolidated,
    );
    expect((await groups.list()).single.selectedTransactionId, representative);
  });

  test('assessment counts every same-batch duplicate row once', () async {
    final result = await service.assessBatch(_statement(), [
      _row('same-a', amount: '12'),
      _row('same-b', amount: '12'),
    ], 'source');

    expect(
      (result as ApplicationSuccess<StatementImportAssessment>)
          .value
          .possibleDuplicateCount,
      2,
    );
  });

  test(
    'nearby amount stays in review instead of creating another purchase',
    () async {
      statements.assignedSource = 'source';
      await transactions.save(
        _transaction(
          'nearby',
          amount: '100',
          paymentSourceId: 'source',
          description: 'Merchant near',
        ),
      );
      final result = await service.assessMatches([
        _row('near', amount: '105'),
      ], 'source');
      final assessment =
          (result as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value;
      expect(assessment['row-near']?.status, StatementMatchStatus.needsReview);
      final confirmed = await service.importBatch(
        _statement(),
        [_row('near', amount: '105')],
        'source',
        reviewedMatches: assessment,
      );
      expect(
        (confirmed as ApplicationSuccess<StatementImportSummary>)
            .value
            .imported,
        0,
      );
      expect(
        (await groups.list()).single.transactionIds,
        isNot(contains(TransactionId('nearby'))),
      );
      final stored = (await statements.listRows('statement')).single;
      final candidates = await service.statementReviewCandidates(stored, []);
      expect(
        (candidates as ApplicationSuccess<List<TransactionDto>>).value.map(
          (candidate) => candidate.id,
        ),
        contains('nearby'),
      );
    },
  );

  test('reassesses a previously unavailable duplicate check', () async {
    final row = _row(
      'recover',
      status: StatementRowStatus.unresolved,
      reviewReason: 'statementDuplicateCheckUnavailable',
    );
    final result = await service.assessMatches([row], 'source');
    final assessment =
        (result as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
            .value;
    expect(assessment[row.id]?.status, StatementMatchStatus.notMatched);
    final confirmation = await service.importBatch(
      _statement(),
      [row],
      'source',
      reviewedMatches: assessment,
    );
    expect(
      (confirmation as ApplicationSuccess<StatementImportSummary>)
          .value
          .imported,
      1,
    );
  });

  test(
    'nearby dates require review and old purchases do not block imports',
    () async {
      await transactions.save(
        _transaction(
          'yesterday',
          amount: '20',
          paymentSourceId: 'source',
          description: 'Merchant again',
          transactionDate: '2026-08-19',
        ),
      );
      await transactions.save(
        _transaction(
          'historic',
          amount: '30',
          paymentSourceId: 'source',
          description: 'Unrelated hardware',
          transactionDate: '2026-01-15',
        ),
      );
      final assessment = await service.assessMatches([
        _row('again', amount: '20'),
        _row('new-shop', amount: '30'),
      ], 'source');
      final result =
          (assessment
                  as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value;
      expect(result['row-again']?.status, StatementMatchStatus.needsReview);
      expect(result['row-new-shop']?.status, StatementMatchStatus.notMatched);
    },
  );

  test('assessment surfaces unavailable duplicate checking', () async {
    transactions.failQueries = true;

    final result = await service.assessBatch(_statement(), [
      _row('unavailable'),
    ], 'source');

    final assessment =
        (result as ApplicationSuccess<StatementImportAssessment>).value;
    expect(assessment.possibleDuplicateCount, 0);
    expect(assessment.duplicateCheckUnavailableCount, 1);
  });

  test(
    'batch import saves complete rows and preserves unresolved evidence',
    () async {
      final result = await service.importBatch(_statement(), [
        _row('low', amount: '12', confidence: .49),
        _row(
          'unresolved',
          amount: '8',
          confidence: .90,
          status: StatementRowStatus.unresolved,
        ),
        _row('high', amount: '4', confidence: .51),
        _row('invalid', amount: null),
      ], 'source');
      final value =
          (result as ApplicationSuccess<StatementImportSummary>).value;
      expect(value.imported, 1);
      expect(value.needsReview, 2);
      expect(value.possibleDuplicates, 0);
      expect(value.failed, 1);
      expect(transactions.values['statement-statement-row-low'], isNull);
      expect(
        (await statements.listRows(
          'statement',
        )).singleWhere((row) => row.id == 'row-low').reviewReason,
        'statementLowConfidence',
      );
      expect(transactions.values['statement-statement-row-unresolved'], isNull);
      expect(transactions.values['statement-statement-row-invalid'], isNull);
      expect(
        transactions.values['statement-statement-row-high']!.reviewIssues,
        hasLength(1),
      );
    },
  );

  test('batch import puts the remaining payment in statement review', () async {
    final payment = _row('autopay', amount: '542.90', direction: 'transfer');
    final result = await service.importBatch(_statement(), [
      _row('purchase', amount: '18'),
      payment,
    ], 'source');
    final summary =
        (result as ApplicationSuccess<StatementImportSummary>).value;
    expect(summary.imported, 1);
    expect(summary.needsReview, 1);
    final review = await service.reviewExceptions();
    final rows =
        (review as ApplicationSuccess<List<StatementReviewException>>).value;
    expect(rows.single.rowId, payment.id);
    expect(rows.single.reason, 'statementSettlementNeedsReview');
  });

  test('statement import applies persisted transaction rules', () async {
    final rule = TransactionRule(
      id: TransactionRuleId('rule.statement-fuel'),
      name: 'Classify fuel',
      descriptionContains: 'fuel',
      assignCategoryId: CategoryId('category.transport'),
      createdAt: now,
      updatedAt: now,
    );
    final ruledService = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      applyRules: ApplyTransactionRules(_RuleRepository([rule]), _Clock(now)),
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );

    final result = await ruledService.importBatch(_statement(), [
      _row('fuel'),
    ], 'source');

    expect(result, isA<ApplicationSuccess<StatementImportSummary>>());
    expect(
      transactions.values['statement-statement-row-fuel']?.categoryId,
      CategoryId('category.transport'),
    );
  });

  test(
    'statement merchant authority is consistent for individual and batch classification',
    () async {
      for (final batch in [false, true]) {
        final testTransactions = _Transactions();
        final testStatements = _Statements(testTransactions);
        final testGroups = _Groups(testTransactions);
        final suggested = Merchant(
          id: MerchantId('merchant.suggested'),
          name: 'Suggested Merchant',
          defaultCategoryId: CategoryId('category.food'),
          defaultSubcategoryId: CategoryId('category.food.dining'),
          aliases: [
            MerchantAlias(
              id: MerchantAliasId('alias.suggested.shared'),
              merchantId: MerchantId('merchant.suggested'),
              alias: 'SHARED SHOP',
              createdAt: now,
              updatedAt: now,
            ),
          ],
        );
        final alternate = Merchant(
          id: MerchantId('merchant.alternate'),
          name: 'Alternate Merchant',
          aliases: [
            MerchantAlias(
              id: MerchantAliasId('alias.alternate.shared'),
              merchantId: MerchantId('merchant.alternate'),
              alias: 'SHARED SHOP',
              createdAt: now,
              updatedAt: now,
            ),
          ],
        );
        final merchantRepository = _Merchants([suggested, alternate]);
        final classifier = ProposeTransactionClassification(
          testTransactions,
          merchantRepository,
        );
        final proposal =
            (await classifier.call(description: 'Suggested Merchant')
                    as ApplicationSuccess<ClassificationProposal>)
                .value;
        expect(proposal.merchantId, suggested.id);
        expect(proposal.categoryId, CategoryId('category.food'));
        expect(proposal.subcategoryId, CategoryId('category.food.dining'));
        final testService = StatementServices(
          testStatements,
          testTransactions,
          testStatements,
          _Clock(now),
          merchants: merchantRepository,
          classifier: classifier,
          duplicateGroups: testGroups,
          duplicateChecker: DuplicateTransactionChecker(testTransactions),
        );
        final row = _row(
          'ambiguous-${batch ? 'batch' : 'individual'}',
          amount: batch ? '14' : '13',
          description: 'Suggested Merchant',
          merchantDescriptor: 'SHARED SHOP 1234',
        );

        final before = await testTransactions.listAll();
        await testStatements.saveRows([row]);
        if (batch) {
          final blocked = await testService.importBatch(_statement(), [
            row,
          ], 'source');
          expect(
            (blocked as ApplicationSuccess<StatementImportSummary>)
                .value
                .needsReview,
            1,
          );
        } else {
          expect(
            await testService.save(row, 'source', allowCreateNew: true),
            isA<ApplicationFailure<TransactionDto>>(),
          );
        }
        expect(await testTransactions.listAll(), orderedEquals(before));

        final corrected = _row(
          'ambiguous-${batch ? 'batch' : 'individual'}',
          amount: batch ? '14' : '13',
          description: 'Suggested Merchant',
          merchantDescriptor: 'SHARED SHOP 1234',
          merchantId: suggested.id.value,
          sourceContext: 'merchantExplicitlySelected',
          dispositionReason: 'userCorrected',
        );
        expect(
          await testService.correct(corrected),
          isA<ApplicationSuccess<void>>(),
        );
        if (batch) {
          final result = await testService.importBatch(_statement(), [
            corrected,
          ], 'source');
          expect(
            (result as ApplicationSuccess<StatementImportSummary>)
                .value
                .imported,
            1,
          );
        } else {
          expect(
            await testService.save(corrected, 'source', allowCreateNew: true),
            isA<ApplicationSuccess<TransactionDto>>(),
          );
        }

        final imported = testTransactions.values.values
            .where((value) => value.sourceType == TransactionSourceType.import)
            .single;
        expect(imported.merchantId, suggested.id);
        expect(imported.categoryId, CategoryId('category.food'));
        expect(imported.subcategoryId, CategoryId('category.food.dining'));
      }
    },
  );

  test(
    'statement merchant decisions survive rules while rule classification remains',
    () async {
      final recognized = Merchant(
        id: MerchantId('merchant.recognized'),
        name: 'Recognized Merchant',
      );
      final manual = Merchant(
        id: MerchantId('merchant.manual'),
        name: 'Manual Merchant',
      );
      final ruleMerchant = Merchant(
        id: MerchantId('merchant.rule'),
        name: 'Rule Merchant',
      );
      for (final decision in [
        (
          id: 'recognized',
          merchantId: recognized.id.value,
          sourceContext: 'Local extraction; merchantInferred',
          dispositionReason: null,
          descriptor: recognized.name,
          expected: recognized.id,
          batch: false,
        ),
        (
          id: 'manual',
          merchantId: manual.id.value,
          sourceContext:
              'Local extraction; merchantExplicitlySelected; user corrected',
          dispositionReason: 'userCorrected',
          descriptor: ruleMerchant.name,
          expected: manual.id,
          batch: true,
        ),
        (
          id: 'cleared',
          merchantId: null,
          sourceContext:
              'Local extraction; merchantExplicitlyCleared; user corrected',
          dispositionReason: 'userCorrected',
          descriptor: recognized.name,
          expected: null,
          batch: true,
        ),
      ]) {
        final testTransactions = _Transactions();
        final testStatements = _Statements(testTransactions);
        final testGroups = _Groups(testTransactions);
        final rule = TransactionRule(
          id: TransactionRuleId('rule.${decision.id}'),
          name: 'Classify statement row',
          descriptionContains: 'Rule target',
          assignMerchantId: ruleMerchant.id,
          assignCategoryId: CategoryId('category.transport'),
          assignSubcategoryId: CategoryId('category.transport.fuel'),
          createdAt: now,
          updatedAt: now,
        );
        final testService = StatementServices(
          testStatements,
          testTransactions,
          testStatements,
          _Clock(now),
          merchants: _Merchants([recognized, manual, ruleMerchant]),
          applyRules: ApplyTransactionRules(
            _RuleRepository([rule]),
            _Clock(now),
          ),
          duplicateGroups: testGroups,
          duplicateChecker: DuplicateTransactionChecker(testTransactions),
        );
        final row = _row(
          decision.id,
          amount: decision.batch ? '14' : '13',
          description: 'Rule target ${decision.id}',
          merchantDescriptor: decision.descriptor,
          merchantId: decision.merchantId,
          sourceContext: decision.sourceContext,
          dispositionReason: decision.dispositionReason,
        );

        if (decision.batch) {
          expect(
            await testService.importBatch(_statement(), [row], 'source'),
            isA<ApplicationSuccess<StatementImportSummary>>(),
          );
        } else {
          expect(
            await testService.save(row, 'source', allowCreateNew: true),
            isA<ApplicationSuccess<TransactionDto>>(),
          );
        }

        final imported = testTransactions.values.values
            .where((value) => value.sourceType == TransactionSourceType.import)
            .single;
        expect(imported.merchantId, decision.expected);
        expect(imported.categoryId, CategoryId('category.transport'));
        expect(imported.subcategoryId, CategoryId('category.transport.fuel'));
      }
    },
  );

  test(
    'batch import leaves suspected duplicates pending for explicit resolution',
    () async {
      transactions.values['existing'] = _transaction('existing', amount: '12');
      final rows = [
        _row('duplicate', amount: '12'),
        _row('other', amount: '7'),
      ];
      final assessment =
          (await service.assessBatch(_statement(), rows, 'source')
                  as ApplicationSuccess<StatementImportAssessment>)
              .value;
      expect(assessment.possibleDuplicateCount, 1);
      final summary =
          (await service.importBatch(_statement(), rows, 'source')
                  as ApplicationSuccess<StatementImportSummary>)
              .value;
      expect(summary.imported, 1);
      expect(summary.possibleDuplicates, 1);
      expect(transactions.values['statement-statement-row-duplicate'], isNull);
      final group = groups.values['duplicate:2026-08-20|12|USD|expense'];
      expect(group, isNotNull);
      expect(group!.transactionIds, [TransactionId('existing')]);
      expect(group.statementRows.single.canonical, 'statement:row-duplicate');
    },
  );

  test('same-batch duplicate rows remain pending before persistence', () async {
    final summary =
        (await service.importBatch(_statement(), [
                  _row('same-a', amount: '12'),
                  _row('same-b', amount: '12'),
                ], 'source')
                as ApplicationSuccess<StatementImportSummary>)
            .value;

    expect(summary.imported, 0);
    expect(summary.possibleDuplicates, 2);
    expect(summary.failed, 0);
    expect(transactions.values['statement-statement-row-same-a'], isNull);
    expect(transactions.values['statement-statement-row-same-b'], isNull);
    expect(
      statements.rows.map((row) => row.status),
      everyElement(StatementRowStatus.unresolved),
    );
    expect(
      (await service.reviewExceptions()
              as ApplicationSuccess<List<StatementReviewException>>)
          .value,
      isEmpty,
    );
    final group = groups.values['duplicate:2026-08-20|12|USD|expense'];
    expect(group, isNotNull);
    expect(group!.transactionIds, isEmpty);
    expect(
      group.statementRows.map((value) => value.rowId),
      unorderedEquals(['row-same-a', 'row-same-b']),
    );
  });

  test(
    'existing statement duplicate can be explicitly linked from review',
    () async {
      transactions.values['existing'] = _transaction('existing', amount: '12');
      await service.importBatch(_statement(), [_row('link-me')], 'source');

      final pending = statements.rows.single;
      expect(pending.status, StatementRowStatus.unresolved);
      expect(pending.transactionId, isNull);
      expect(groups.values, hasLength(1));

      await service.link(pending, 'existing');

      expect(statements.rows.single.status, StatementRowStatus.linked);
      expect(statements.rows.single.dispositionReason, 'linkExisting');
      expect(groups.values, isEmpty);
      expect(
        transactions.values.keys,
        isNot(contains('statement-statement-row-link-me')),
      );
    },
  );

  test(
    'creating a distinct statement transaction resolves the group as Keep Both',
    () async {
      transactions.values['existing'] = _transaction('existing', amount: '12');
      final row = _row('create-distinct');
      await service.importBatch(_statement(), [row], 'source');

      final result = await service.save(
        statements.rows.single,
        'source',
        allowCreateNew: true,
      );
      expect(result, isA<ApplicationSuccess<TransactionDto>>());

      final group = groups.values.values.single;
      expect(group.status, DuplicateCandidateGroupStatus.keepBoth);
      expect(group.statementRows, isEmpty);
      final selection = selectCanonicalTransactions(
        source: transactions.values.values.toList(),
        duplicateGroups: [group],
      );
      expect(
        selection.transactions.map((value) => value.id.value),
        containsAll(<String>[
          'existing',
          'statement-statement-row-create-distinct',
        ]),
      );
      expect(selection.qualityIssues, isEmpty);
    },
  );

  test(
    'same-batch duplicate can create distinct without double importing on retry',
    () async {
      final rows = [_row('create-a'), _row('create-b')];
      await service.importBatch(_statement(), rows, 'source');

      final pending = statements.rows.first;
      await service.save(pending, 'source', allowCreateNew: true);

      expect(
        transactions.values,
        containsPair('statement-statement-row-create-a', isA<Transaction>()),
      );
      expect(groups.values, hasLength(1));
      expect(groups.values.values.single.statementRows, hasLength(1));

      final retry = await service.importBatch(_statement(), rows, 'source');
      expect(
        (retry as ApplicationSuccess<StatementImportSummary>).value.imported,
        0,
      );
      expect(
        transactions.values.keys,
        isNot(contains('statement-statement-row-create-b')),
      );
    },
  );

  test(
    'pending statement duplicate can be deferred without creating a transaction',
    () async {
      transactions.values['existing'] = _transaction('existing', amount: '12');
      await service.importBatch(_statement(), [_row('defer-me')], 'source');

      await service.setDisposition(
        statements.rows.single,
        StatementRowStatus.deferred,
      );

      expect(statements.rows.single.status, StatementRowStatus.deferred);
      expect(statements.rows.single.transactionId, isNull);
      expect(await statements.canDeleteStatement('statement'), isTrue);
      expect(groups.values, isEmpty);
      expect(
        transactions.values.keys,
        isNot(contains('statement-statement-row-defer-me')),
      );
    },
  );

  test('correcting a statement candidate moves its review reference', () async {
    transactions.values['existing'] = _transaction('existing', amount: '12');
    transactions.values['new-key'] = _transaction('new-key', amount: '13');
    await service.importBatch(_statement(), [_row('correct-me')], 'source');

    await service.correct(
      _row('correct-me', amount: '13', status: StatementRowStatus.unresolved),
    );

    expect(groups.values['duplicate:2026-08-20|12|USD|expense'], isNull);
    final moved = groups.values['duplicate:2026-08-20|13|USD|expense'];
    expect(moved, isNotNull);
    expect(moved!.transactionIds, [TransactionId('new-key')]);
    expect(moved.statementRows.single.rowId, 'row-correct-me');
  });

  test(
    'deleting an unprocessed statement removes duplicate references',
    () async {
      transactions.values['existing'] = _transaction('existing', amount: '12');
      await service.importBatch(_statement(), [_row('delete-me')], 'source');

      final result = await service.deleteStatement('statement');

      expect(result, isA<ApplicationSuccess<EvidenceItem?>>());
      expect(groups.values, isEmpty);
    },
  );

  test('retry preserves deferred and skipped duplicate dispositions', () async {
    transactions.values['existing'] = _transaction('existing', amount: '12');
    final row = _row('preserve-disposition');
    await service.importBatch(_statement(), [row], 'source');

    await service.setDisposition(
      statements.rows.single,
      StatementRowStatus.deferred,
    );
    final deferredRetry = await service.importBatch(_statement(), [
      row,
    ], 'source');
    expect(
      (deferredRetry as ApplicationSuccess<StatementImportSummary>)
          .value
          .possibleDuplicates,
      0,
    );
    expect(statements.rows.single.status, StatementRowStatus.deferred);
    expect(groups.values, isEmpty);

    await service.setDisposition(
      statements.rows.single,
      StatementRowStatus.unresolved,
    );
    await service.setDisposition(
      statements.rows.single,
      StatementRowStatus.skipped,
    );
    final skippedRetry = await service.importBatch(_statement(), [
      row,
    ], 'source');
    expect(
      (skippedRetry as ApplicationSuccess<StatementImportSummary>)
          .value
          .possibleDuplicates,
      0,
    );
    expect(statements.rows.single.status, StatementRowStatus.skipped);
    expect(groups.values, isEmpty);
    expect(transactions.values.keys, contains('existing'));
    expect(
      transactions.values.keys,
      isNot(contains('statement-statement-row-preserve-disposition')),
    );
  });

  test(
    'statement resolution retries after a post-write repair failure',
    () async {
      transactions.values['existing'] = _transaction('existing', amount: '12');
      await service.importBatch(_statement(), [
        _row('retry-resolution'),
      ], 'source');
      final pending = statements.rows.single;

      groups.failSaves = true;
      final first = await service.save(pending, 'source', allowCreateNew: true);
      expect(first, isA<ApplicationFailure<TransactionDto>>());
      expect(statements.rows.single.status, StatementRowStatus.saved);
      expect(
        transactions.values,
        contains('statement-statement-row-retry-resolution'),
      );

      groups.failSaves = false;
      final retry = await service.save(
        statements.rows.single,
        'source',
        allowCreateNew: true,
      );
      expect(retry, isA<ApplicationSuccess<TransactionDto>>());
      expect(
        groups.values.values.single.status,
        DuplicateCandidateGroupStatus.keepBoth,
      );
      expect(groups.values.values.single.statementRows, isEmpty);
    },
  );

  test('link resolution retries after a post-write repair failure', () async {
    transactions.values['existing'] = _transaction('existing', amount: '12');
    await service.importBatch(_statement(), [_row('retry-link')], 'source');
    final pending = statements.rows.single;

    evidence.failLinks = true;
    final first = await service.link(pending, 'existing');
    expect(first, isA<ApplicationFailure<void>>());
    expect(statements.rows.single.status, StatementRowStatus.linked);

    evidence.failLinks = false;
    final retry = await service.link(statements.rows.single, 'existing');
    expect(retry, isA<ApplicationSuccess<void>>());
    expect(groups.values, isEmpty);
  });

  test(
    'malformed statement rows can be deferred without a repair failure',
    () async {
      final row = _row('malformed', amount: null);
      await service.create(_statement(), [row]);
      final result = await service.setDisposition(
        row,
        StatementRowStatus.deferred,
      );

      expect(result, isA<ApplicationSuccess<void>>());
      expect(statements.rows.single.status, StatementRowStatus.deferred);
    },
  );

  test('retry does not reopen resolved same-batch duplicate rows', () async {
    final rows = [_row('same-a', amount: '12'), _row('same-b', amount: '12')];
    final first = await service.importBatch(_statement(), rows, 'source');
    expect(
      (first as ApplicationSuccess<StatementImportSummary>)
          .value
          .possibleDuplicates,
      2,
    );

    // Resolve both exceptions by explicitly creating the transactions and
    // keep a user correction on the persisted statement rows.
    await service.save(
      _row(
        'same-a',
        amount: '12',
        categoryId: 'category.corrected',
        status: StatementRowStatus.unresolved,
      ),
      'source',
      allowCreateNew: true,
    );
    await service.save(
      _row(
        'same-b',
        amount: '12',
        categoryId: 'category.corrected',
        status: StatementRowStatus.unresolved,
      ),
      'source',
      allowCreateNew: true,
    );
    final transactionCount = transactions.values.length;

    final retry = await service.importBatch(_statement(), rows, 'source');
    final summary = (retry as ApplicationSuccess<StatementImportSummary>).value;
    expect(summary.imported, 0);
    expect(summary.possibleDuplicates, 0);
    expect(summary.failed, 0);
    expect(transactions.values, hasLength(transactionCount));
    expect(
      statements.rows,
      everyElement(
        predicate<StatementRow>(
          (row) =>
              row.status == StatementRowStatus.saved &&
              row.dispositionReason == 'createNew' &&
              row.reviewReason == null,
        ),
      ),
    );
    expect(
      transactions.values['statement-statement-row-same-a']?.categoryId,
      CategoryId('category.corrected'),
    );
    expect(
      transactions.values['statement-statement-row-same-b']?.categoryId,
      CategoryId('category.corrected'),
    );
  });

  test(
    'an unresolved OCR reason survives a coincident transaction and retry',
    () async {
      final statement = _statement();
      final row = _row(
        'ocr-review',
        status: StatementRowStatus.unresolved,
        reviewReason: 'incompleteTransactionEvidence',
      );
      await service.create(statement, [row]);
      transactions.values['existing'] = _transaction('existing', amount: '12');
      final first = await service.importBatch(statement, [row], 'source');
      expect(
        (first as ApplicationSuccess<StatementImportSummary>)
            .value
            .possibleDuplicates,
        0,
      );
      expect(
        statements.rows.single.reviewReason,
        'incompleteTransactionEvidence',
      );
      transactions.values.remove('existing');
      final retry = await service.importBatch(statement, [row], 'source');
      expect(
        (retry as ApplicationSuccess<StatementImportSummary>).value.imported,
        0,
      );
      expect(
        statements.rows.single.reviewReason,
        'incompleteTransactionEvidence',
      );
    },
  );

  test('retry repairs duplicate references after correction fails', () async {
    final existing = _transaction('existing', amount: '12');
    await transactions.save(existing);
    final before = await transactions.listAll();
    final original = _row('correction-recovery');
    await service.create(_statement(), [original]);
    await service.importBatch(_statement(), [original], 'source');
    expect(groups.values.values.single.statementRows, hasLength(1));

    final corrected = _row(
      'correction-recovery',
      amount: '13',
      status: StatementRowStatus.unresolved,
      reviewReason: 'statementDuplicateCandidate',
    );
    groups.failLists = true;
    expect(await service.correct(corrected), isA<ApplicationFailure<void>>());
    expect(statements.rows.single.amount, '13');
    groups.failLists = false;
    final restarted = StatementServices(
      statements,
      transactions,
      statements,
      _Clock(now),
      duplicateGroups: groups,
      duplicateChecker: DuplicateTransactionChecker(transactions),
    );
    expect(
      await restarted.correct(statements.rows.single),
      isA<ApplicationSuccess<void>>(),
    );
    expect(groups.values, isEmpty);
    expect(await transactions.listAll(), orderedEquals(before));
  });

  test(
    'ambiguous exact merchant blocks statement assessment and import',
    () async {
      final before = await transactions.listAll();
      final first = Merchant(
        id: MerchantId('merchant.first'),
        name: 'Shared merchant',
      );
      final second = Merchant(
        id: MerchantId('merchant.second'),
        name: 'Other merchant',
        aliases: [
          MerchantAlias(
            id: MerchantAliasId('alias.shared'),
            merchantId: MerchantId('merchant.second'),
            alias: 'Shared merchant',
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );
      final resolved = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: _Merchants([first, second]),
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final row = _row('ambiguous', description: 'Shared merchant');
      await statements.saveRows([row]);
      final result = await resolved.assessMatches([row], 'source');
      final assessment =
          (result as ApplicationSuccess<Map<String, StatementMatchAssessment>>)
              .value[row.id]!;
      expect(assessment.status, StatementMatchStatus.needsReview);
      expect(assessment.reviewReason, 'statementMerchantAmbiguous');
      final imported = await resolved.importBatch(_statement(), [
        row,
      ], 'source');
      expect(
        (imported as ApplicationSuccess<StatementImportSummary>).value.imported,
        0,
      );
      expect(await transactions.listAll(), orderedEquals(before));
    },
  );

  test('retry preserves corrections on an unresolved duplicate row', () async {
    transactions.values['existing'] = _transaction('existing', amount: '12');
    final sourceRow = _row('retry-correction', amount: '12');
    await service.create(_statement(), [sourceRow]);

    final first = await service.importBatch(_statement(), [
      sourceRow,
    ], 'source');
    expect(
      (first as ApplicationSuccess<StatementImportSummary>)
          .value
          .possibleDuplicates,
      1,
    );
    final pending = statements.rows.single;

    final corrected = StatementRow(
      id: sourceRow.id,
      statementId: sourceRow.statementId,
      position: sourceRow.position,
      originalText: sourceRow.originalText,
      transactionDate: sourceRow.transactionDate,
      description: 'Corrected merchant',
      amount: '13',
      currency: sourceRow.currency,
      direction: sourceRow.direction,
      confidence: sourceRow.confidence,
      sourceContext: 'User corrected before retry',
      categoryId: 'category.corrected',
      status: StatementRowStatus.unresolved,
      reviewReason: pending.reviewReason,
      createdAt: sourceRow.createdAt,
      updatedAt: sourceRow.updatedAt.add(const Duration(seconds: 1)),
    );
    expect(await service.correct(corrected), isA<ApplicationSuccess<void>>());

    final retry = await service.importBatch(_statement(), [
      sourceRow,
    ], 'source');
    expect(
      (retry as ApplicationSuccess<StatementImportSummary>)
          .value
          .possibleDuplicates,
      0,
    );
    final persisted = statements.rows.single;
    expect(persisted.description, 'Corrected merchant');
    expect(persisted.sourceContext, 'User corrected before retry');
    expect(persisted.categoryId, 'category.corrected');
    expect(persisted.status, StatementRowStatus.saved);
    expect(persisted.transactionId, 'statement-statement-row-retry-correction');
    expect(
      transactions.values[persisted.transactionId]!.money.amount,
      DecimalValue.parse('13'),
    );
  });

  test('duplicate-check failure keeps the row pending', () async {
    transactions.failQueries = true;

    final summary =
        (await service.importBatch(_statement(), [
                  _row('unavailable'),
                ], 'source')
                as ApplicationSuccess<StatementImportSummary>)
            .value;

    expect(summary.imported, 0);
    expect(summary.possibleDuplicates, 0);
    expect(summary.failed, 1);
    expect(transactions.values['statement-statement-row-unavailable'], isNull);
    expect(statements.rows.single.status, StatementRowStatus.unresolved);
    expect(
      statements.rows.single.reviewReason,
      'statementDuplicateCheckUnavailable',
    );
  });

  test('duplicate metadata failure prevents an unverified import', () async {
    transactions.values['existing'] = _transaction('existing', amount: '12');
    groups.failLists = true;

    final summary =
        (await service.importBatch(_statement(), [
                  _row('duplicate', amount: '12'),
                  _row('valid', amount: '7'),
                ], 'source')
                as ApplicationSuccess<StatementImportSummary>)
            .value;

    expect(summary.imported, 0);
    expect(summary.possibleDuplicates, 1);
    expect(summary.failed, 2);
    expect(transactions.values['statement-statement-row-valid'], isNull);
    expect(transactions.values['statement-statement-row-duplicate'], isNull);
  });

  test('retry repairs missing canonical duplicate review metadata', () async {
    final row = _row('repair', amount: '12');

    final first = await service.importBatch(_statement(), [row], 'source');
    expect(
      (first as ApplicationSuccess<StatementImportSummary>).value.imported,
      1,
    );
    transactions.values['statement-statement-row-repair'] = transactions
        .values['statement-statement-row-repair']!
        .assignCategory(CategoryId('user-correction'), now);

    // A second record appears after the first import, while the persisted
    // statement row remains saved. Retrying must repair the missing group
    // metadata without creating another transaction.
    transactions.values['existing'] = _transaction('existing', amount: '12');

    final key = DuplicateTransactionKey(
      transactionDate: '2026-08-20',
      amount: DecimalValue.parse('12'),
      currency: 'USD',
      direction: TransactionDirection.expense.name,
    );
    final groupId = 'duplicate:${key.canonical}';
    expect(groups.values[groupId], isNull);
    groups.values.remove(groupId);

    final retry = await service.importBatch(_statement(), [row], 'source');
    expect(
      (retry as ApplicationSuccess<StatementImportSummary>).value.imported,
      0,
    );
    expect(retry.value.possibleDuplicates, 0);
    expect(retry.value.failed, 0);
    expect(
      transactions.values['statement-statement-row-repair']?.categoryId,
      CategoryId('user-correction'),
    );
    expect(statements.rows.single.status, StatementRowStatus.saved);
    expect(groups.values[groupId], isNotNull);
  });

  test(
    'retry preserves archived duplicate history and resolved decisions',
    () async {
      final row = _row('archived-history', amount: '12');
      final first = await service.importBatch(_statement(), [row], 'source');
      expect(
        (first as ApplicationSuccess<StatementImportSummary>).value.imported,
        1,
      );
      final importedId = 'statement-statement-row-archived-history';
      transactions.values[importedId] = transactions.values[importedId]!
          .archive(now);
      final activeA = _transaction('active-a', amount: '12');
      final activeB = _transaction('active-b', amount: '12');
      transactions.values
        ..[activeA.id.value] = activeA
        ..[activeB.id.value] = activeB;
      final key = DuplicateTransactionKey(
        transactionDate: '2026-08-20',
        amount: DecimalValue.parse('12'),
        currency: 'USD',
        direction: TransactionDirection.expense.name,
      );
      final groupId = 'duplicate:${key.canonical}';
      groups.values[groupId] = DuplicateCandidateGroup(
        id: groupId,
        transactionIds: [TransactionId(importedId), activeA.id, activeB.id],
        duplicateKey: key,
        status: DuplicateCandidateGroupStatus.consolidated,
        selectedTransactionId: activeA.id,
        createdAt: now,
        updatedAt: now,
      );

      final retry = await service.importBatch(_statement(), [row], 'source');

      expect(
        (retry as ApplicationSuccess<StatementImportSummary>).value.imported,
        0,
      );
      expect(groups.values[groupId]!.transactionIds, [
        activeA.id,
        activeB.id,
        TransactionId(importedId),
      ]);
      expect(
        groups.values[groupId]!.status,
        DuplicateCandidateGroupStatus.consolidated,
      );
      expect(groups.values[groupId]!.selectedTransactionId, activeA.id);
    },
  );

  test(
    'rejects a mismatched PaymentSource and does not re-import a saved row',
    () async {
      final statement = _statement(paymentSourceId: 'source-a');
      expect(
        await service.importBatch(statement, [_row('one')], 'source-b'),
        isA<ApplicationFailure<StatementImportSummary>>(),
      );
      final first = await service.importBatch(_statement(), [
        _row('one'),
      ], 'source');
      final second = await service.importBatch(_statement(), [
        _row('one'),
      ], 'source');
      expect((first as ApplicationSuccess).value.imported, 1);
      expect((second as ApplicationSuccess).value.imported, 0);
      expect(transactions.values, hasLength(2));
      expect(statements.rows.single.status, StatementRowStatus.saved);
      final imported = transactions.values['statement-statement-row-one']!;
      expect(imported.provenance.single.sourceId, 'statement');
      expect(
        imported.provenance.single.originalRepresentation,
        contains('Merchant'),
      );
    },
  );

  test(
    'preserves an explicit parent when history proposes another category',
    () async {
      final merchants = _Merchants();
      transactions.values['historical'] = _transaction(
        'historical',
        amount: '99',
        categoryId: 'category.travel',
        subcategoryId: 'category.travel.hotels',
      );
      service = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
        classifier: ProposeTransactionClassification(transactions, merchants),
      );

      final result = await service.save(
        _row('explicit-parent', amount: '13', categoryId: 'category.food'),
        'source',
        allowCreateNew: true,
      );

      expect(result, isA<ApplicationSuccess<TransactionDto>>());
      final saved =
          transactions.values['statement-statement-row-explicit-parent']!;
      expect(saved.categoryId, CategoryId('category.food'));
      expect(saved.subcategoryId, isNull);
    },
  );

  test('skip and restore toggle the existing statement row', () async {
    for (final previous in [
      StatementRowStatus.pending,
      StatementRowStatus.unresolved,
      StatementRowStatus.deferred,
    ]) {
      final row = _row('toggle-${previous.name}', status: previous);
      statements.rows
        ..clear()
        ..add(row);
      await service.setDisposition(row, StatementRowStatus.skipped);
      expect(statements.rows.single.status, StatementRowStatus.skipped);
      expect(statements.rows.single.statusBeforeSkip, previous);
      await service.setDisposition(statements.rows.single, previous);
      expect(statements.rows, hasLength(1));
      expect(statements.rows.single.status, previous);
      expect(statements.rows.single.statusBeforeSkip, isNull);
      expect(statements.rows.single.originalText, row.originalText);
    }
  });

  test('statement intake preserves missing financial values', () async {
    final row = _row('missing', currency: null, direction: null);
    final result = await service.create(_statement(), [row]);
    expect(result, isA<ApplicationSuccess<void>>());
    expect(statements.rows.single.currency, isNull);
    expect(statements.rows.single.direction, isNull);
    expect(statements.rows.single.originalText, row.originalText);
  });

  test('review exceptions expose unresolved non-canonical rows', () async {
    await service.create(_statement(), [
      _row(
        'missing',
        currency: null,
        direction: null,
        status: StatementRowStatus.unresolved,
      ),
    ]);

    final result = await service.reviewExceptions();
    final values =
        (result as ApplicationSuccess<List<StatementReviewException>>).value;

    expect(values, hasLength(1));
    expect(values.single.statementId, 'statement');
    expect(values.single.rowId, 'row-missing');
    expect(transactions.values['statement-statement-row-missing'], isNull);
  });

  test('statement intake preserves explicit extracted values', () async {
    await service.create(_statement(), [
      _row('missing', currency: null, direction: null),
      _row('explicit', currency: 'JPY', direction: 'expense'),
    ]);
    expect(statements.rows[0].currency, isNull);
    expect(statements.rows[0].direction, isNull);
    expect(statements.rows[1].currency, 'JPY');
    expect(statements.rows[1].direction, 'expense');
  });

  test(
    'confidence policy preserves the inclusive threshold and missing value',
    () {
      const policy = StatementIntakePolicy(lowConfidenceThreshold: .7);
      expect(policy.needsConfidenceReview(.7), isTrue);
      expect(policy.needsConfidenceReview(.71), isFalse);
      expect(policy.needsConfidenceReview(null), isFalse);
    },
  );

  test('abandon import cannot remove a protected statement', () async {
    statements.rows.add(
      _row('protected', transactionId: 'existing-transaction'),
    );
    final result = await service.abandonImport('statement');
    expect(result, isA<ApplicationFailure<EvidenceItem?>>());
    expect(statements.rows, hasLength(1));
  });
}

FinancialStatement _statement({String? paymentSourceId}) => FinancialStatement(
  id: 'statement',
  evidenceId: 'evidence',
  paymentSourceId: paymentSourceId,
  status: StatementStatus.ready,
  createdAt: DateTime.utc(2026, 8, 1),
  updatedAt: DateTime.utc(2026, 8, 1),
  periodStart: DateTime.utc(2026, 8, 1),
  periodEnd: DateTime.utc(2026, 8, 31),
);

StatementRow _row(
  String id, {
  String? amount = '12',
  double confidence = .9,
  String? transactionId,
  StatementRowStatus status = StatementRowStatus.pending,
  String? currency = 'USD',
  String? direction = 'expense',
  String? categoryId,
  String? subcategoryId,
  String? description,
  String? merchantDescriptor,
  String? merchantId,
  String? sourceContext,
  String? reviewReason,
  String? dispositionReason,
  DateTime? postingDate,
  StatementRowKind kind = StatementRowKind.purchase,
}) => StatementRow(
  id: 'row-$id',
  statementId: 'statement',
  position: 0,
  kind: kind,
  originalText: 'Merchant $id',
  transactionDate: DateTime.utc(2026, 8, 20),
  postingDate: postingDate,
  description: description ?? 'Merchant $id',
  merchantDescriptor: merchantDescriptor ?? description ?? 'Merchant $id',
  amount: amount,
  currency: currency,
  direction: direction,
  categoryId: categoryId,
  subcategoryId: subcategoryId,
  merchantId: merchantId,
  sourceContext: sourceContext,
  confidence: confidence,
  transactionId: transactionId,
  status: status,
  reviewReason: reviewReason,
  dispositionReason: dispositionReason,
  createdAt: DateTime.utc(2026, 8, 1),
  updatedAt: DateTime.utc(2026, 8, 1),
);

Transaction _transaction(
  String id, {
  required String amount,
  String? categoryId,
  String? subcategoryId,
  String? paymentSourceId,
  String? description,
  MerchantId? merchantId,
  String transactionDate = '2026-08-20',
  TransactionSourceType sourceType = TransactionSourceType.manual,
}) => Transaction(
  id: TransactionId(id),
  timing: const UnknownTransactionTime(UnknownTransactionTimeReason.unknown),
  money: Money(
    amount: DecimalValue.parse(amount),
    currency: CurrencyCode('USD'),
  ),
  direction: TransactionDirection.expense,
  sourceType: sourceType,
  merchantId: merchantId,
  transactionDate: transactionDate,
  paymentSourceId: paymentSourceId == null
      ? null
      : PaymentSourceId(paymentSourceId),
  description: description,
  categoryId: categoryId == null ? null : CategoryId(categoryId),
  subcategoryId: subcategoryId == null ? null : CategoryId(subcategoryId),
  provenance: [
    Provenance(
      id: ProvenanceId('$id-p'),
      sourceType: ProvenanceSourceType.userEntry,
      capturedAt: DateTime.utc(2026, 8, 20),
      originalRepresentation: id,
    ),
  ],
  createdAt: DateTime.utc(2026, 8, 20),
  updatedAt: DateTime.utc(2026, 8, 20),
);

final class _ReceiptLinks implements ReconciliationLinkRepository {
  final values = <ReconciliationLink>[];
  @override
  Future<List<ReconciliationLink>> listAll() async => List.of(values);
  @override
  Future<void> save(ReconciliationLink link) async => values.add(link);
}

final class _Merchants implements MerchantRepository {
  _Merchants([this.values = const []]);
  final List<Merchant> values;
  @override
  Future<Merchant?> findById(MerchantId id) async =>
      values.where((value) => value.id == id).firstOrNull;

  @override
  Future<List<Merchant>> listAll() async => values;

  @override
  Future<void> save(Merchant merchant) async {}
}

final class _IndexedMerchants
    implements MerchantRepository, IndexedMerchantDescriptorRepository {
  _IndexedMerchants(this.owners);

  final List<Merchant> owners;
  int catalogReads = 0;
  final lookups = <String>[];

  @override
  Future<List<Merchant>> findExactDescriptorOwners(
    String normalizedDescriptor, {
    PaymentSourceId? paymentSourceId,
  }) async {
    lookups.add(normalizedDescriptor);
    final scoped = paymentSourceId == null
        ? const <Merchant>[]
        : owners
              .where(
                (merchant) => merchant.aliases.any(
                  (alias) =>
                      alias.status == MerchantMatchingStatus.active &&
                      alias.provenance != MerchantAliasProvenance.inferred &&
                      alias.paymentSourceId == paymentSourceId &&
                      alias.normalizedAlias == normalizedDescriptor,
                ),
              )
              .toList(growable: false);
    if (scoped.isNotEmpty) return scoped;
    return owners.where((merchant) {
      return (merchant.status == MerchantStatus.active &&
              merchant.normalizedName == normalizedDescriptor) ||
          merchant.aliases.any(
            (alias) =>
                alias.status == MerchantMatchingStatus.active &&
                alias.provenance != MerchantAliasProvenance.inferred &&
                alias.paymentSourceId == null &&
                alias.normalizedAlias == normalizedDescriptor,
          );
    }).toList();
  }

  @override
  Future<Merchant?> findById(MerchantId id) async =>
      owners.where((value) => value.id == id).firstOrNull;

  @override
  Future<List<Merchant>> listAll() async {
    catalogReads++;
    return owners;
  }

  @override
  Future<void> save(Merchant merchant) async {}
}

final class _LearningMerchants implements MerchantRepository {
  _LearningMerchants(this.aliases, this.patterns);

  final _Aliases aliases;
  final _Patterns patterns;
  final archived = <String>{};

  @override
  Future<List<Merchant>> listAll() async => [
    for (final id in ['alpha', 'beta'])
      Merchant(
        id: MerchantId(id),
        name: id,
        status: archived.contains(id)
            ? MerchantStatus.archived
            : MerchantStatus.active,
        aliases: await aliases.listForMerchant(MerchantId(id)),
        normalizationPatterns: await patterns.listForMerchant(MerchantId(id)),
      ),
  ];

  @override
  Future<Merchant?> findById(MerchantId id) async =>
      (await listAll()).where((value) => value.id == id).firstOrNull;

  @override
  Future<void> save(Merchant merchant) async {}
}

final class _Patterns implements MerchantNormalizationPatternRepository {
  final values = <MerchantNormalizationPattern>[];
  bool failSaves = false;

  @override
  Future<MerchantNormalizationPattern?> findById(
    MerchantNormalizationPatternId id,
  ) async => values.where((value) => value.id == id).firstOrNull;

  @override
  Future<List<MerchantNormalizationPattern>> listForMerchant(
    MerchantId id,
  ) async => values.where((value) => value.merchantId == id).toList();

  @override
  Future<void> remove(MerchantNormalizationPatternId id) async =>
      values.removeWhere((value) => value.id == id);

  @override
  Future<void> save(MerchantNormalizationPattern value) async {
    if (failSaves) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'injected regex persistence failure',
      );
    }
    values.removeWhere((item) => item.id == value.id);
    values.add(value);
  }
}

class _Aliases implements MerchantAliasRepository {
  final values = <MerchantAlias>[];
  bool failSaves = false;

  @override
  Future<MerchantAlias?> findById(MerchantAliasId id) async =>
      values.where((value) => value.id == id).firstOrNull;

  @override
  Future<List<MerchantAlias>> listForMerchant(MerchantId merchantId) async =>
      values.where((value) => value.merchantId == merchantId).toList();

  @override
  Future<void> remove(MerchantAliasId id) async =>
      values.removeWhere((value) => value.id == id);

  @override
  Future<void> save(MerchantAlias alias) async {
    if (failSaves) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'injected alias persistence failure',
      );
    }
    values.removeWhere((value) => value.id == alias.id);
    values.add(alias);
  }
}

final class _AtomicAliases extends _Aliases
    implements AtomicMerchantLearningRepository {
  _AtomicAliases(this.patterns);

  final _Patterns patterns;

  @override
  Future<void> commitConfirmedMapping({
    required MerchantId merchantId,
    required PaymentSourceId? paymentSourceId,
    required String descriptor,
    required List<MerchantAlias> retiredAliases,
    required List<MerchantNormalizationPattern> retiredPatterns,
    required MerchantAlias? alias,
    required MerchantNormalizationPattern? pattern,
    required DateTime at,
  }) async {
    final originalAliases = List<MerchantAlias>.of(values);
    final originalPatterns = List<MerchantNormalizationPattern>.of(
      patterns.values,
    );
    try {
      for (final value in retiredAliases) {
        await save(value.archive(at));
      }
      for (final value in retiredPatterns) {
        await patterns.save(value.archive(at));
      }
      if (alias != null) await save(alias);
      if (pattern != null) await patterns.save(pattern);
    } catch (_) {
      values
        ..clear()
        ..addAll(originalAliases);
      patterns.values
        ..clear()
        ..addAll(originalPatterns);
      rethrow;
    }
  }
}

final class _FailingEvidence implements EvidenceRepository {
  bool failLinks = false;

  @override
  Future<void> save(EvidenceItem evidence) async {}

  @override
  Future<void> saveExtraction(Extraction extraction) async {}

  @override
  Future<void> link(AttachmentLink link) async {
    if (failLinks) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'evidence link unavailable',
      );
    }
  }

  @override
  Future<void> unlinkFromTransaction(
    TransactionId transactionId,
    EvidenceId evidenceId,
  ) async {}

  @override
  Future<EvidenceItem?> findById(EvidenceId id) async => null;

  @override
  Future<List<EvidenceItem>> listForTransaction(TransactionId id) async => [];

  @override
  Future<void> remove(EvidenceId id) async {}
}

final class _Clock implements ApplicationClock {
  const _Clock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}

final class _RuleRepository implements TransactionRuleRepository {
  _RuleRepository(Iterable<TransactionRule> values) : _values = values.toList();

  final List<TransactionRule> _values;

  @override
  Future<TransactionRule?> findById(TransactionRuleId id) async =>
      _values.where((value) => value.id == id).firstOrNull;

  @override
  Future<List<TransactionRule>> listAll() async => List.of(_values);

  @override
  Future<void> remove(TransactionRuleId id) async =>
      _values.removeWhere((value) => value.id == id);

  @override
  Future<void> save(TransactionRule rule) async {
    _values.removeWhere((value) => value.id == rule.id);
    _values.add(rule);
  }
}

final class _Transactions implements TransactionRepository {
  final values = <String, Transaction>{}
    ..addAll({'seed': _transaction('seed', amount: '99')});
  bool failQueries = false;
  @override
  Future<void> save(Transaction value) async => values[value.id.value] = value;
  @override
  Future<Transaction?> findById(TransactionId id) async => values[id.value];
  @override
  Future<List<Transaction>> listAll() async => values.values.toList();
  @override
  Future<void> removePermanently(TransactionId id) async =>
      values.remove(id.value);
  @override
  Future<List<Transaction>> query(TransactionRepositoryQuery query) async {
    if (failQueries) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'duplicate query unavailable',
      );
    }
    return values.values
        .where(
          (v) =>
              v.status == query.status &&
              v.transactionDate == '2026-08-20' &&
              v.money.currency.value == query.currency &&
              v.money.amount == DecimalValue.parse('12'),
        )
        .toList();
  }
}

final class _Statements
    implements
        StatementRepository,
        StatementCorrectionRepository,
        StatementMerchantRecognitionRepository,
        StatementWorkflowRepository {
  _Statements(this.transactions);
  final _Transactions transactions;
  final rows = <StatementRow>[];
  Future<void> Function()? beforeMerchantCompareAndSet;
  @override
  Future<void> saveStatement(FinancialStatement value) async {}
  @override
  Future<void> saveRows(List<StatementRow> value) async => rows.addAll(value);
  @override
  Future<void> saveStatementWithRows(
    FinancialStatement value,
    List<StatementRow> valueRows,
  ) async => rows.addAll(valueRows);
  String? assignedSource;
  @override
  Future<FinancialStatement?> findStatement(String id) async =>
      _statement(paymentSourceId: assignedSource);
  @override
  Future<List<FinancialStatement>> listStatements({
    bool includeArchived = false,
  }) async => [_statement()];
  @override
  Future<List<StatementRow>> listRows(String id) async => rows;
  @override
  Future<void> assignPaymentSource(
    String id,
    String sourceId,
    DateTime updatedAt,
  ) async {}
  @override
  Future<void> updateRow(StatementRow row) async {
    rows.removeWhere((v) => v.id == row.id);
    rows.add(row);
  }

  @override
  Future<bool> compareAndSetCorrection({
    required StatementRow row,
    required DateTime expectedUpdatedAt,
  }) async {
    final current = rows
        .where(
          (value) => value.id == row.id && value.statementId == row.statementId,
        )
        .firstOrNull;
    if (current == null ||
        current.updatedAt != expectedUpdatedAt ||
        ![
          StatementRowStatus.pending,
          StatementRowStatus.unresolved,
          StatementRowStatus.deferred,
          StatementRowStatus.skipped,
        ].contains(current.status)) {
      return false;
    }
    await updateRow(row);
    return true;
  }

  @override
  Future<StatementRow?> compareAndSetInferredMerchant({
    required String statementId,
    required String rowId,
    required DateTime expectedUpdatedAt,
    required String? merchantId,
    required String? sourceContext,
    required DateTime updatedAt,
  }) async {
    final before = beforeMerchantCompareAndSet;
    beforeMerchantCompareAndSet = null;
    if (before != null) await before();
    final current = rows
        .where((row) => row.id == rowId && row.statementId == statementId)
        .firstOrNull;
    final flags = current?.sourceContext
        ?.split(';')
        .map((value) => value.trim())
        .toSet();
    final eligible =
        current != null &&
        current.updatedAt == expectedUpdatedAt &&
        (current.status == StatementRowStatus.pending ||
            current.status == StatementRowStatus.unresolved) &&
        flags?.contains('merchantExplicitlySelected') != true &&
        flags?.contains('merchantMappingPending') != true &&
        !(current.dispositionReason == 'userCorrected' &&
            current.merchantId != null &&
            flags?.contains('merchantInferred') != true) &&
        !(current.merchantId == null &&
            flags?.contains('merchantExplicitlyCleared') == true);
    if (!eligible) return current;
    final updated = StatementRow(
      id: current.id,
      statementId: current.statementId,
      position: current.position,
      originalText: current.originalText,
      transactionDate: current.transactionDate,
      postingDate: current.postingDate,
      description: current.description,
      merchantDescriptor: current.merchantDescriptor,
      amount: current.amount,
      currency: current.currency,
      direction: current.direction,
      kind: current.kind,
      confidence: current.confidence,
      sourceContext: sourceContext,
      status: current.status,
      transactionId: current.transactionId,
      merchantId: merchantId,
      categoryId: current.categoryId,
      subcategoryId: current.subcategoryId,
      tagIds: current.tagIds,
      paymentSourceId: current.paymentSourceId,
      sourceReferenceId: current.sourceReferenceId,
      reviewReason: current.reviewReason,
      dispositionReason: current.dispositionReason,
      statusBeforeSkip: current.statusBeforeSkip,
      createdAt: current.createdAt,
      updatedAt: updatedAt,
    );
    await updateRow(updated);
    return updated;
  }

  @override
  Future<bool> canDeleteStatement(String id) async =>
      !rows.any((row) => row.transactionId != null);

  @override
  Future<void> removeStatement(String id) async {}
  @override
  Future<void> saveRowTransactions(List<StatementRowTransaction> values) async {
    for (final value in values) {
      if (value.transaction case final transaction?) {
        await saveRowTransaction(value.row, transaction);
      } else {
        await linkRow(value.row);
      }
    }
  }

  @override
  Future<void> saveRowTransaction(
    StatementRow row,
    Transaction transaction,
  ) async {
    await transactions.save(transaction);
    await updateRow(row);
  }

  @override
  Future<void> linkRow(StatementRow row) async => updateRow(row);
}

final class _Groups implements DuplicateCandidateGroupRepository {
  _Groups(this.transactions);

  final _Transactions transactions;
  final values = <String, DuplicateCandidateGroup>{};
  bool failLists = false;
  bool failSaves = false;
  @override
  Future<void> save(DuplicateCandidateGroup group) async {
    if (failSaves) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'duplicate group save unavailable',
      );
    }
    values[group.id] = group;
  }

  @override
  Future<List<DuplicateCandidateGroup>> list({
    DuplicateCandidateGroupStatus? status,
  }) async {
    if (failLists) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'duplicate groups unavailable',
      );
    }
    return values.values.toList();
  }

  @override
  Future<List<DuplicateTransactionGroupMatch>>
  findActiveDuplicateGroups() async => [];
  @override
  Future<List<TransactionId>> findActiveTransactionIdsForKey(
    DuplicateTransactionKey key,
  ) async => transactions.values.values
      .where((value) => DuplicateTransactionKey.fromTransaction(value) == key)
      .map((value) => value.id)
      .toList(growable: false);
  @override
  Future<void> remove(String id) async => values.remove(id);
}
