import 'dart:convert';
import 'dart:io';

import 'package:butlerly/core/data/local_backup_manager.dart';
import 'package:butlerly/core/data/local_data_manager.dart';
import 'package:butlerly/core/database/local_database.dart';
import 'package:butlerly/core/logging/app_logger.dart';
import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test(
    'merge reopens a local statement row when a remote settlement was deleted',
    () async {
      final source = await _Fixture.create();
      final target = await _Fixture.create();
      addTearDown(source.dispose);
      addTearDown(target.dispose);
      const time = '2025-01-01T00:00:00.000Z';
      for (final fixture in [source, target]) {
        final db = fixture.database.database;
        for (final (id, type) in [
          ('sample-card', 'card'),
          ('sample-bank', 'account'),
        ]) {
          await db.insert('payment_sources', {
            'id': id,
            'name': id,
            'type': type,
            'status': 'active',
            'created_at': time,
            'updated_at': time,
          });
        }
        await db.insert('payment_settlements', {
          'id': 'sample-repayment',
          'payment_source_id': 'sample-card',
          'funding_payment_source_id': 'sample-bank',
          'payment_amount_coefficient': '5429',
          'payment_amount_scale': 1,
          'payment_currency': 'USD',
          'payment_date': '2025-01-02',
          'period_start': '2024-12-01',
          'period_end': '2024-12-31',
          'status': 'open',
          'created_at': time,
          'updated_at': time,
        });
      }
      final db = target.database.database;
      await db.insert('provenances', {
        'id': 'bank-proof',
        'source_type': 'scan',
        'captured_at': time,
      });
      await db.insert('evidence_items', {
        'id': 'bank-document',
        'type': 'document',
        'original_name': 'synthetic.pdf',
        'media_type': 'application/pdf',
        'provenance_id': 'bank-proof',
        'created_at': time,
      });
      await db.insert('financial_statements', {
        'id': 'bank-statement',
        'evidence_id': 'bank-document',
        'payment_source_id': 'sample-bank',
        'status': 'completed',
        'created_at': time,
        'updated_at': time,
      });
      await db.insert('statement_rows', {
        'id': 'bank-observation',
        'statement_id': 'bank-statement',
        'position': 0,
        'original_text': 'Synthetic card debit',
        'posting_date': '2025-01-03',
        'amount': '542.90',
        'currency': 'USD',
        'direction': 'transfer',
        'row_kind': 'payment',
        'status': 'settled',
        'source_reference_id': 'payment-settlement:sample-repayment',
        'created_at': time,
        'updated_at': time,
      });
      await source.database.database.delete('payment_settlements');
      final backup = File(
        path.join(source.root.path, 'deleted-settlement.butlerlybackup'),
      );
      await source.manager.createBackup(backup);
      await target.manager.restore(backup, mode: LocalRestoreMode.merge);
      expect(await db.query('payment_settlements'), isEmpty);
      final row = (await db.query('statement_rows')).single;
      expect(row['status'], 'unresolved');
      expect(row['source_reference_id'], isNull);
      expect(row['posting_date'], '2025-01-03');
      expect(
        (await db.query('financial_statements')).single['status'],
        'ready',
      );
    },
  );

  test('merge and replace retain conflicting merchant aliases', () async {
    final source = await _Fixture.create();
    final target = await _Fixture.create();
    addTearDown(source.dispose);
    addTearDown(target.dispose);
    const time = '2026-01-01T00:00:00.000Z';
    for (final (fixture, id) in [(source, 'remote'), (target, 'local')]) {
      final db = fixture.database.database;
      await db.insert('merchants', {
        'id': id,
        'name': id,
        'normalized_name': id,
        'status': 'active',
        'created_at': time,
        'updated_at': time,
      });
      await db.insert('merchant_aliases', {
        'id': 'alias.$id',
        'merchant_id': id,
        'alias': 'Shared descriptor',
        'normalized_alias': 'shared descriptor',
        'status': 'active',
        'created_at': time,
        'updated_at': time,
      });
    }
    await source.database.database.insert('merchant_aliases', {
      'id': 'alias.unique',
      'merchant_id': 'remote',
      'alias': 'Unique remote descriptor',
      'normalized_alias': 'unique remote descriptor',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    Future<void> verifyResolution(_Fixture fixture) async {
      final repository = SqliteMerchantRepository(
        fixture.database.persistenceDatabase,
      );
      final resolver = MerchantResolutionService(repository);
      expect(
        (await resolver.resolve('Unique remote descriptor'))?.id.value,
        'remote',
      );
      expect(await resolver.resolve('Shared descriptor'), isNull);
      expect(await resolver.hasAmbiguousOwnership('Shared descriptor'), isTrue);
      final indexes = await fixture.database.database.rawQuery(
        "PRAGMA index_list('merchants')",
      );
      expect(
        indexes.map((row) => row['name']),
        contains('idx_merchants_descriptor'),
      );
    }

    final builtIns = await target.database.database.query(
      'merchant_aliases',
      where: 'id NOT IN (?, ?, ?)',
      whereArgs: ['alias.local', 'alias.remote', 'alias.unique'],
      orderBy: 'id',
    );
    final incoming = File(
      path.join(source.root.path, 'incoming.butlerlybackup'),
    );
    await source.manager.createBackup(incoming);
    await target.manager.restore(incoming, mode: LocalRestoreMode.merge);
    final db = target.database.database;
    final aliases = await db.query(
      'merchant_aliases',
      where: 'id IN (?, ?)',
      whereArgs: ['alias.local', 'alias.remote'],
      orderBy: 'id',
    );
    expect(aliases.map((row) => (row['id'], row['merchant_id'])), [
      ('alias.local', 'local'),
      ('alias.remote', 'remote'),
    ]);
    expect(
      await db.query(
        'merchant_aliases',
        where: 'id NOT IN (?, ?, ?)',
        whereArgs: ['alias.local', 'alias.remote', 'alias.unique'],
        orderBy: 'id',
      ),
      builtIns,
    );
    expect(await db.query('merchant_alias_restore_context'), isEmpty);
    await verifyResolution(target);
    final merged = File(path.join(target.root.path, 'merged.butlerlybackup'));
    await target.manager.createBackup(merged);
    await source.manager.restore(merged, mode: LocalRestoreMode.replace);
    await verifyResolution(source);
    expect(
      await source.database.database.query('merchant_aliases', orderBy: 'id'),
      await db.query('merchant_aliases', orderBy: 'id'),
    );
    expect(
      await source.database.database.query('merchant_alias_restore_context'),
      isEmpty,
    );
  });

  test('failed alias restoration rolls back and clears context', () async {
    final source = await _Fixture.create();
    final target = await _Fixture.create();
    addTearDown(source.dispose);
    addTearDown(target.dispose);
    const time = '2026-01-01T00:00:00.000Z';
    for (final (fixture, id) in [(source, 'remote'), (target, 'local')]) {
      final db = fixture.database.database;
      await db.insert('merchants', {
        'id': id,
        'name': id,
        'normalized_name': id,
        'status': 'active',
        'created_at': time,
        'updated_at': time,
      });
      await db.insert('merchant_aliases', {
        'id': 'alias.$id',
        'merchant_id': id,
        'alias': 'Shared descriptor',
        'normalized_alias': 'shared descriptor',
        'status': 'active',
        'created_at': time,
        'updated_at': time,
      });
    }
    final incoming = File(
      path.join(source.root.path, 'rollback.butlerlybackup'),
    );
    await source.manager.createBackup(incoming);
    final db = target.database.database;
    final before = await db.query('merchant_aliases');
    final merchants = await db.query('merchants', orderBy: 'id');
    await db.execute('''
      CREATE TRIGGER fail_restored_alias
      BEFORE INSERT ON merchant_aliases
      WHEN NEW.id = 'alias.remote'
      BEGIN
        SELECT RAISE(ABORT, 'injected alias restoration failure');
      END
      ''');
    for (final mode in [LocalRestoreMode.merge, LocalRestoreMode.replace]) {
      await expectLater(
        target.manager.restore(incoming, mode: mode),
        throwsA(anything),
      );
      expect(await db.query('merchant_aliases'), before);
      expect(await db.query('merchants', orderBy: 'id'), merchants);
      expect(await db.query('merchant_alias_restore_context'), isEmpty);
      expect(await db.query('restore_context'), isEmpty);
    }
    await db.execute('DROP TRIGGER fail_restored_alias');
    await target.manager.restore(incoming, mode: LocalRestoreMode.merge);
    final aliases = await db.query(
      'merchant_aliases',
      where: 'id IN (?, ?)',
      whereArgs: ['alias.local', 'alias.remote'],
      orderBy: 'id',
    );
    expect(aliases.map((row) => (row['id'], row['merchant_id'])), [
      ('alias.local', 'local'),
      ('alias.remote', 'remote'),
    ]);
    expect(
      await db.query(
        'merchant_aliases',
        where: 'id NOT IN (?, ?)',
        whereArgs: ['alias.local', 'alias.remote'],
        orderBy: 'id',
      ),
      before.where((row) => row['id'] != 'alias.local').toList()
        ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String)),
    );
    expect(await db.query('merchant_alias_restore_context'), isEmpty);
  });

  test(
    'merge does not resurrect a review issue deleted after backup',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final old = DateTime.utc(2026, 1, 1);
      await fixture.insertTransaction('tx-review', old);
      await fixture.database.database.insert('review_issues', {
        'id': 'review-1',
        'transaction_id': 'tx-review',
        'reason': 'uncategorized',
        'status': 'active',
        'created_at': old.toIso8601String(),
      });
      final backup = File(
        path.join(fixture.root.path, 'review.butlerlybackup'),
      );
      await fixture.manager.createBackup(backup);

      await fixture.database.database.delete(
        'review_issues',
        where: 'id = ?',
        whereArgs: ['review-1'],
      );
      final future = DateTime.now().toUtc().add(const Duration(minutes: 5));
      await fixture.database.database.update(
        'entity_tombstones',
        {'deleted_at': future.toIso8601String()},
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['review_issues', 'review-1'],
      );

      await fixture.manager.restore(backup, mode: LocalRestoreMode.merge);

      expect(
        await fixture.database.database.query(
          'review_issues',
          where: 'id = ?',
          whereArgs: ['review-1'],
        ),
        isEmpty,
      );
    },
  );

  test(
    'merge does not resurrect deleted matching configuration or rules',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final createdAt = DateTime.utc(2026, 1, 1);
      await fixture.database.database.insert('merchants', {
        'id': 'merchant.restore',
        'name': 'Restore merchant',
        'status': 'active',
        'normalized_name': 'restore merchant',
        'is_built_in': 0,
        'created_at': createdAt.toIso8601String(),
        'updated_at': createdAt.toIso8601String(),
      });
      await fixture.database.database.insert('merchant_aliases', {
        'id': 'alias.restore',
        'merchant_id': 'merchant.restore',
        'alias': 'Restore alias',
        'normalized_alias': 'restore alias',
        'status': 'active',
        'created_at': createdAt.toIso8601String(),
        'updated_at': createdAt.toIso8601String(),
      });
      await fixture.database.database
          .insert('merchant_normalization_patterns', {
            'id': 'pattern.restore',
            'merchant_id': 'merchant.restore',
            'pattern': 'Restore pattern',
            'normalized_pattern': 'restore pattern',
            'status': 'active',
            'created_at': createdAt.toIso8601String(),
            'updated_at': createdAt.toIso8601String(),
          });
      await fixture.database.database.insert('transaction_rules', {
        'id': 'rule.restore',
        'name': 'Restore rule',
        'enabled': 1,
        'priority': 1,
        'description_contains': 'restore',
        'assign_merchant_id': 'merchant.restore',
        'created_at': createdAt.toIso8601String(),
        'updated_at': createdAt.toIso8601String(),
      });

      final backup = File(
        path.join(fixture.root.path, 'matching-configuration.butlerlybackup'),
      );
      await fixture.manager.createBackup(backup);

      for (final (table, id) in [
        ('merchant_aliases', 'alias.restore'),
        ('merchant_normalization_patterns', 'pattern.restore'),
        ('transaction_rules', 'rule.restore'),
      ]) {
        await fixture.database.database.delete(
          table,
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      final localDeletedAt = DateTime.now().toUtc().add(
        const Duration(minutes: 5),
      );
      for (final table in [
        'merchant_aliases',
        'merchant_normalization_patterns',
        'transaction_rules',
      ]) {
        final id = switch (table) {
          'merchant_aliases' => 'alias.restore',
          'merchant_normalization_patterns' => 'pattern.restore',
          _ => 'rule.restore',
        };
        await fixture.database.database.update(
          'entity_tombstones',
          {'deleted_at': localDeletedAt.toIso8601String()},
          where: 'entity_type = ? AND entity_id = ?',
          whereArgs: [table, id],
        );
      }

      await fixture.manager.restore(backup, mode: LocalRestoreMode.merge);

      for (final (table, id) in [
        ('merchant_aliases', 'alias.restore'),
        ('merchant_normalization_patterns', 'pattern.restore'),
        ('transaction_rules', 'rule.restore'),
      ]) {
        expect(
          await fixture.database.database.query(
            table,
            where: 'id = ?',
            whereArgs: [id],
          ),
          isEmpty,
        );
        final tombstones = await fixture.database.database.query(
          'entity_tombstones',
          where: 'entity_type = ? AND entity_id = ?',
          whereArgs: [table, id],
        );
        expect(tombstones, hasLength(1));
        expect(
          tombstones.single['deleted_at'],
          localDeletedAt.toIso8601String(),
        );
      }
    },
  );

  test(
    'merge keeps a durable duplicate membership re-added after backup',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final old = DateTime.utc(2026, 1, 1);
      await fixture.insertTransaction('tx-duplicate', old);
      await fixture.database.database.insert('duplicate_candidate_groups', {
        'id': 'duplicate-group-1',
        'transaction_date': '2026-01-01',
        'amount_coefficient': '100',
        'amount_scale': 2,
        'currency': 'USD',
        'direction': 'expense',
        // keepBoth is a durable user decision; unresolved groups are derived and
        // intentionally regenerated rather than merged.
        'status': 'keepBoth',
        'created_at': old.toIso8601String(),
        'updated_at': old.toIso8601String(),
      });
      await fixture.database.database
          .insert('duplicate_candidate_group_transactions', {
            'group_id': 'duplicate-group-1',
            'transaction_id': 'tx-duplicate',
            'created_at': old.toIso8601String(),
          });
      await fixture.database.database.delete(
        'duplicate_candidate_group_transactions',
        where: 'group_id = ? AND transaction_id = ?',
        whereArgs: ['duplicate-group-1', 'tx-duplicate'],
      );
      final backup = File(
        path.join(fixture.root.path, 'membership.butlerlybackup'),
      );
      await fixture.manager.createBackup(backup);

      final future = DateTime.now().toUtc().add(const Duration(minutes: 5));
      await fixture.database.database
          .insert('duplicate_candidate_group_transactions', {
            'group_id': 'duplicate-group-1',
            'transaction_id': 'tx-duplicate',
            'created_at': future.toIso8601String(),
          });

      await fixture.manager.restore(backup, mode: LocalRestoreMode.merge);

      final memberships = await fixture.database.database.query(
        'duplicate_candidate_group_transactions',
        where: 'group_id = ? AND transaction_id = ?',
        whereArgs: ['duplicate-group-1', 'tx-duplicate'],
      );
      expect(memberships, hasLength(1));
      expect(memberships.single['created_at'], future.toIso8601String());
      expect(
        await fixture.database.database.query(
          'entity_tombstones',
          where: 'entity_type = ? AND entity_id = ?',
          whereArgs: [
            'duplicate_candidate_group_transactions',
            'duplicate-group-1|tx-duplicate',
          ],
        ),
        isEmpty,
      );
    },
  );

  test(
    'merge preserves a newer local tombstone over backup deletion',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final old = DateTime.utc(2026, 1, 1);
      await fixture.insertTransaction('tx-tombstone', old);
      await fixture.database.database.delete(
        'transactions',
        where: 'id = ?',
        whereArgs: ['tx-tombstone'],
      );
      final backupDeletedAt = DateTime.utc(2026, 1, 2);
      await fixture.database.database.update(
        'entity_tombstones',
        {'deleted_at': backupDeletedAt.toIso8601String()},
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['transactions', 'tx-tombstone'],
      );

      final backup = File(
        path.join(fixture.root.path, 'tombstone.butlerlybackup'),
      );
      await fixture.manager.createBackup(backup);

      final recreatedAt = DateTime.now().toUtc().add(
        const Duration(minutes: 1),
      );
      await fixture.insertTransaction('tx-tombstone', recreatedAt);
      await fixture.database.database.delete(
        'transactions',
        where: 'id = ?',
        whereArgs: ['tx-tombstone'],
      );
      final localDeletedAt = DateTime.now().toUtc().add(
        const Duration(minutes: 5),
      );
      await fixture.database.database.update(
        'entity_tombstones',
        {'deleted_at': localDeletedAt.toIso8601String()},
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['transactions', 'tx-tombstone'],
      );

      await fixture.manager.restore(backup, mode: LocalRestoreMode.merge);

      expect(
        await fixture.database.database.query(
          'transactions',
          where: 'id = ?',
          whereArgs: ['tx-tombstone'],
        ),
        isEmpty,
      );
      final tombstones = await fixture.database.database.query(
        'entity_tombstones',
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['transactions', 'tx-tombstone'],
      );
      expect(tombstones, hasLength(1));
      expect(tombstones.single['deleted_at'], localDeletedAt.toIso8601String());
    },
  );

  test(
    'prepared-phase recovery uses directory state and clears restore context',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final evidence = fixture.evidence;
      await File(path.join(evidence.path, 'receipt.bin')).writeAsString('new');
      final operation = 'restore-rename-boundary';
      final previous = Directory('${evidence.path}.restore-previous-$operation')
        ..createSync(recursive: true);
      await File(path.join(previous.path, 'receipt.bin')).writeAsString('old');
      await fixture.database.database.insert('restore_context', {
        'id': 1,
        'backup_time': DateTime.utc(2026, 1, 1).toIso8601String(),
      });
      final journal = File('${evidence.path}.restore-journal.json');
      await journal.writeAsString(
        jsonEncode({
          'operationId': operation,
          'previousPath': previous.path,
          'stagingPath': '${evidence.path}.missing-staging',
          'phase': 'prepared',
        }),
      );

      await fixture.manager.recoverInterruptedRestore();

      expect(
        await File(path.join(evidence.path, 'receipt.bin')).readAsString(),
        'old',
      );
      expect(await fixture.database.database.query('restore_context'), isEmpty);
      expect(await journal.exists(), isFalse);
    },
  );
}

final class _Fixture {
  _Fixture(this.root, this.evidence, this.database, this.manager);

  final Directory root;
  final Directory evidence;
  final LocalDatabase database;
  final LocalBackupManager manager;

  static Future<_Fixture> create() async {
    final root = await Directory.systemTemp.createTemp('butlerly-merge-state-');
    final documents = Directory(path.join(root.path, 'documents'))
      ..createSync();
    final evidence = Directory(path.join(root.path, 'evidence'))..createSync();
    final database = LocalDatabase(
      logger: AppLogger(),
      factory: databaseFactoryFfi,
      databaseDirectory: root.path,
    );
    await database.initialize();
    final data = LocalDataManager(
      database,
      documentsDirectory: documents,
      localEvidenceDirectory: evidence,
    );
    return _Fixture(
      root,
      evidence,
      database,
      LocalBackupManager(database, data),
    );
  }

  Future<void> insertTransaction(String id, DateTime timestamp) async {
    await database.database.insert('transactions', {
      'id': id,
      'unknown_time_reason': 'unknown',
      'amount_coefficient': '100',
      'amount_scale': 2,
      'currency': 'USD',
      'direction': 'expense',
      'source_type': 'manual',
      'status': 'active',
      'created_at': timestamp.toIso8601String(),
      'updated_at': timestamp.toIso8601String(),
    });
  }

  Future<void> dispose() async {
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  }
}
