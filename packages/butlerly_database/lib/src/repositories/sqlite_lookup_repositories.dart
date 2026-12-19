import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../database/butlerly_database.dart';

final class SqlitePaymentSourceRepository implements PaymentSourceRepository {
  const SqlitePaymentSourceRepository(this.database);
  final ButlerlyDatabase database;

  @override
  Future<void> save(PaymentSource value) => database.transaction((tx) async {
    final current = await _find(tx, 'payment_sources', value.id.value);
    if (current != null && current['type'] != value.type.name) {
      final links = await tx.rawQuery(
        """SELECT 1 FROM financial_statements s
            JOIN statement_rows r ON r.statement_id = s.id
            WHERE s.payment_source_id = ? AND r.status = 'settled'
            UNION ALL
            SELECT 1 FROM payment_settlements
            WHERE payment_source_id = ? AND ? != 'card'
            UNION ALL
            SELECT 1 FROM payment_settlements
            WHERE funding_payment_source_id = ? AND ? != 'account'
            LIMIT 1""",
        [
          value.id.value,
          value.id.value,
          value.type.name,
          value.id.value,
          value.type.name,
        ],
      );
      if (links.isNotEmpty) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'change the type of a payment source with settlement dependencies',
        );
      }
    }
    await _write(tx, 'payment_sources', {
      'id': value.id.value,
      'name': value.name,
      'type': value.type.name,
      'status': value.status.name,
      'display_identity': value.displayIdentity,
      'last_four': value.lastFour,
      'issuer': value.issuer,
      'network': value.network,
      'currency': value.currency,
      'note': value.note,
    });
  });

  @override
  Future<PaymentSource?> findById(PaymentSourceId id) async {
    final row = await _find(database.connection, 'payment_sources', id.value);
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<List<PaymentSource>> listAll() async => (await _list(
    database.connection,
    'payment_sources',
  )).map(_fromRow).toList(growable: false);

  static PaymentSource _fromRow(Map<String, Object?> row) => PaymentSource(
    id: PaymentSourceId(row['id']! as String),
    name: row['name']! as String,
    type: PaymentSourceType.values.byName(row['type']! as String),
    status: PaymentSourceStatus.values.byName(row['status']! as String),
    displayIdentity: row['display_identity'] as String?,
    lastFour: row['last_four'] as String?,
    issuer: row['issuer'] as String?,
    network: row['network'] as String?,
    currency: row['currency'] as String?,
    note: row['note'] as String?,
  );
}

final class SqliteMerchantRepository
    implements MerchantRepository, IndexedMerchantDescriptorRepository {
  const SqliteMerchantRepository(this.database);
  final ButlerlyDatabase database;

  @override
  Future<void> save(Merchant value) => database.transaction((tx) async {
    final existing = await _find(tx, 'merchants', value.id.value);
    if (value.status == MerchantStatus.active &&
        (existing == null ||
            existing['status'] != value.status.name ||
            existing['normalized_name'] != value.normalizedName)) {
      final conflicts = await tx.query(
        'merchant_aliases',
        columns: ['id'],
        where:
            'normalized_alias = ? AND payment_source_id IS NULL '
            "AND merchant_id <> ? AND status = ? AND provenance <> 'inferred'",
        whereArgs: [
          value.normalizedName,
          value.id.value,
          MerchantMatchingStatus.active.name,
        ],
        limit: 1,
      );
      if (conflicts.isNotEmpty) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'merchant name conflicts with another merchant alias',
        );
      }
      final aliasConflicts = await tx.rawQuery(
        """SELECT 1 FROM merchant_aliases a
            JOIN merchant_aliases b ON a.normalized_alias = b.normalized_alias
            WHERE a.merchant_id = ? AND b.merchant_id <> ?
              AND a.payment_source_id IS NULL
              AND b.payment_source_id IS NULL
              AND a.status = 'active' AND b.status = 'active'
              AND a.provenance <> 'inferred' AND b.provenance <> 'inferred'
            UNION ALL
            SELECT 1 FROM merchant_aliases a
            JOIN merchants m ON a.normalized_alias = m.normalized_name
            WHERE a.merchant_id = ? AND m.id <> ?
              AND a.payment_source_id IS NULL
              AND a.status = 'active' AND m.status = 'active'
              AND a.provenance <> 'inferred'
            LIMIT 1""",
        List.filled(4, value.id.value),
      );
      if (aliasConflicts.isNotEmpty) {
        throw const RepositoryException(
          RepositoryFailureCode.constraint,
          'merchant has conflicting active aliases',
        );
      }
    }
    await _write(tx, 'merchants', {
      'id': value.id.value,
      'name': value.name,
      'status': value.status.name,
      'raw_name': value.rawName,
      'normalized_name': value.normalizedName,
      'default_category_id': value.defaultCategoryId?.value,
      'default_subcategory_id': value.defaultSubcategoryId?.value,
      'is_built_in': value.isBuiltIn ? 1 : 0,
    });
  });

  @override
  Future<List<Merchant>> findExactDescriptorOwners(
    String normalizedDescriptor, {
    PaymentSourceId? paymentSourceId,
  }) async {
    if (normalizedDescriptor.isEmpty) return const [];
    if (paymentSourceId != null) {
      final scopedRows = await database.connection.rawQuery(
        """SELECT DISTINCT m.* FROM merchant_aliases a
           JOIN merchants m ON m.id = a.merchant_id
           WHERE a.normalized_alias = ? AND a.status = 'active'
             AND a.provenance <> 'inferred'
             AND a.payment_source_id = ?""",
        [normalizedDescriptor, paymentSourceId.value],
      );
      if (scopedRows.isNotEmpty) {
        return scopedRows
            .map((row) => _fromRow(row, aliases: const [], patterns: const []))
            .toList(growable: false);
      }
    }
    final rows = await database.connection.rawQuery(
      """SELECT DISTINCT m.* FROM merchant_aliases a
         JOIN merchants m ON m.id = a.merchant_id
         WHERE a.normalized_alias = ? AND a.status = 'active'
           AND a.provenance <> 'inferred'
           AND a.payment_source_id IS NULL
         UNION
         SELECT m.* FROM merchants m
         WHERE m.normalized_name = ? AND m.status = 'active'""",
      [normalizedDescriptor, normalizedDescriptor],
    );
    return rows
        .map((row) => _fromRow(row, aliases: const [], patterns: const []))
        .toList(growable: false);
  }

  @override
  Future<Merchant?> findById(MerchantId id) async {
    final row = await _find(database.connection, 'merchants', id.value);
    if (row == null) return null;
    final aliases = await database.connection.query(
      'merchant_aliases',
      where: 'merchant_id = ?',
      whereArgs: [id.value],
    );
    final patterns = await database.connection.query(
      'merchant_normalization_patterns',
      where: 'merchant_id = ?',
      whereArgs: [id.value],
    );
    return _fromRow(
      row,
      aliases: aliases.map(_aliasFromRow),
      patterns: patterns.map(_patternFromRow),
    );
  }

  @override
  Future<List<Merchant>> listAll() async {
    final rows = await _list(database.connection, 'merchants');
    final aliasRows = await database.connection.query(
      'merchant_aliases',
      orderBy: 'merchant_id ASC, alias COLLATE NOCASE ASC',
    );
    final patternRows = await database.connection.query(
      'merchant_normalization_patterns',
      orderBy: 'merchant_id ASC, pattern COLLATE NOCASE ASC',
    );
    final aliasesByMerchant = <String, List<MerchantAlias>>{};
    for (final row in aliasRows) {
      aliasesByMerchant
          .putIfAbsent(row['merchant_id']! as String, () => [])
          .add(_aliasFromRow(row));
    }
    final patternsByMerchant = <String, List<MerchantNormalizationPattern>>{};
    for (final row in patternRows) {
      patternsByMerchant
          .putIfAbsent(row['merchant_id']! as String, () => [])
          .add(_patternFromRow(row));
    }
    return rows
        .map(
          (row) => _fromRow(
            row,
            aliases: aliasesByMerchant[row['id']! as String] ?? const [],
            patterns: patternsByMerchant[row['id']! as String] ?? const [],
          ),
        )
        .toList(growable: false);
  }

  Merchant _fromRow(
    Map<String, Object?> row, {
    required Iterable<MerchantAlias> aliases,
    required Iterable<MerchantNormalizationPattern> patterns,
  }) {
    final merchantId = MerchantId(row['id']! as String);
    return Merchant(
      id: merchantId,
      name: row['name']! as String,
      status: MerchantStatus.values.byName(
        row['status'] as String? ?? 'active',
      ),
      rawName: row['raw_name'] as String?,
      normalizedName: normalizeMerchantName(
        (row['normalized_name'] as String?)?.trim().isNotEmpty == true
            ? row['normalized_name']! as String
            : row['name']! as String,
      ),
      defaultCategoryId: row['default_category_id'] == null
          ? null
          : CategoryId(row['default_category_id']! as String),
      defaultSubcategoryId: row['default_subcategory_id'] == null
          ? null
          : CategoryId(row['default_subcategory_id']! as String),
      isBuiltIn: (row['is_built_in'] as int? ?? 0) != 0,
      aliases: aliases,
      normalizationPatterns: patterns,
    );
  }
}

MerchantAlias _aliasFromRow(Map<String, Object?> row) => MerchantAlias(
  id: MerchantAliasId(row['id']! as String),
  merchantId: MerchantId(row['merchant_id']! as String),
  alias: row['alias']! as String,
  normalizedAlias: row['normalized_alias']! as String,
  paymentSourceId: row['payment_source_id'] == null
      ? null
      : PaymentSourceId(row['payment_source_id']! as String),
  provenance: MerchantAliasProvenance.values.byName(
    row['provenance'] as String? ?? 'unknown',
  ),
  status: MerchantMatchingStatus.values.byName(row['status']! as String),
  createdAt: DateTime.parse(row['created_at']! as String),
  updatedAt: DateTime.parse(row['updated_at']! as String),
);

MerchantNormalizationPattern _patternFromRow(Map<String, Object?> row) =>
    MerchantNormalizationPattern(
      id: MerchantNormalizationPatternId(row['id']! as String),
      merchantId: MerchantId(row['merchant_id']! as String),
      pattern: row['pattern']! as String,
      normalizedPattern: row['normalized_pattern']! as String,
      kind: MerchantPatternKind.values.byName(
        row['pattern_kind'] as String? ?? 'substring',
      ),
      paymentSourceId: row['payment_source_id'] == null
          ? null
          : PaymentSourceId(row['payment_source_id']! as String),
      provenance: MerchantAliasProvenance.values.byName(
        row['provenance'] as String? ?? 'unknown',
      ),
      status: MerchantMatchingStatus.values.byName(row['status']! as String),
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );

final class SqliteCategoryRepository implements CategoryRepository {
  const SqliteCategoryRepository(this.database);
  final ButlerlyDatabase database;

  @override
  Future<void> save(Category value) =>
      _write(database.connection, 'categories', {
        'id': value.id.value,
        'name': value.name,
        'origin': value.origin.name,
        'parent_id': value.parentId?.value,
        'status': value.status.name,
      });

  @override
  Future<Category?> findById(CategoryId id) async {
    final row = await _find(database.connection, 'categories', id.value);
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<List<Category>> listAll() async => (await _list(
    database.connection,
    'categories',
  )).map(_fromRow).toList(growable: false);

  static Category _fromRow(Map<String, Object?> row) => Category(
    id: CategoryId(row['id']! as String),
    name: row['name']! as String,
    origin: CategoryOrigin.values.byName(row['origin']! as String),
    parentId: row['parent_id'] == null
        ? null
        : CategoryId(row['parent_id']! as String),
    status: CategoryStatus.values.byName(row['status'] as String? ?? 'active'),
  );
}

final class SqliteTagRepository implements TagRepository {
  const SqliteTagRepository(this.database);
  final ButlerlyDatabase database;

  @override
  Future<void> save(Tag value) => _write(database.connection, 'tags', {
    'id': value.id.value,
    'name': value.name,
    'status': value.status.name,
  });

  @override
  Future<Tag?> findById(TagId id) async {
    final row = await _find(database.connection, 'tags', id.value);
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<List<Tag>> listAll() async => (await _list(
    database.connection,
    'tags',
  )).map(_fromRow).toList(growable: false);

  static Tag _fromRow(Map<String, Object?> row) => Tag(
    id: TagId(row['id']! as String),
    name: row['name']! as String,
    status: TagStatus.values.byName(row['status'] as String? ?? 'active'),
  );
}

Future<void> _write(
  DatabaseExecutor executor,
  String table,
  Map<String, Object?> row,
) async {
  try {
    final id = row['id'];
    final existing = await executor.query(
      table,
      columns: ['created_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    final now = DateTime.now().toUtc().toIso8601String();
    if (existing.isEmpty) {
      await executor.insert(table, {
        ...row,
        'created_at': now,
        'updated_at': now,
      });
      return;
    }
    await executor.update(
      table,
      {...row, 'created_at': existing.single['created_at'], 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  } on DatabaseException catch (error) {
    throw mapDatabaseException(error, 'save $table');
  }
}

Future<Map<String, Object?>?> _find(
  DatabaseExecutor executor,
  String table,
  String id,
) async {
  final rows = await executor.query(table, where: 'id = ?', whereArgs: [id]);
  return rows.isEmpty ? null : rows.single;
}

Future<List<Map<String, Object?>>> _list(
  DatabaseExecutor executor,
  String table,
) => executor.query(table, orderBy: 'name COLLATE NOCASE');
