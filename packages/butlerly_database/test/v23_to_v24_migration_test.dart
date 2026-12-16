import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

import 'support/deployment_sql.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('v24 retains legacy ambiguity and protects alias identity', () async {
    final directory = await Directory.systemTemp.createTemp('butlerly-v24-');
    final path = '${directory.path}/legacy.db';
    final schema = await File('database/schema/v1.sql').readAsString();
    final legacy = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: withoutV24MerchantGuards(schema),
      targetVersion: 23,
    );
    final upgraded = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: schema,
      migrations: {24: await migrationSqlForVersion(24)},
      targetVersion: 24,
    );
    addTearDown(() async {
      await legacy.close();
      await upgraded.close();
      await directory.delete(recursive: true);
    });
    const time = '2026-12-01T00:00:00.000Z';
    Map<String, Object?> alias(String id, String owner, String descriptor) => {
      'id': id,
      'merchant_id': owner,
      'alias': descriptor,
      'normalized_alias': descriptor,
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    };

    await legacy.open();
    for (final id in ['a', 'b', 'c']) {
      await legacy.connection.insert('merchants', {
        'id': id,
        'name': id,
        'normalized_name': id,
        'status': 'active',
        'created_at': time,
        'updated_at': time,
      });
    }
    await legacy.connection.insert('merchant_aliases', alias('x', 'a', 'same'));
    await legacy.connection.insert('merchant_aliases', alias('y', 'b', 'same'));
    await legacy.close();

    await upgraded.open();
    expect(await upgraded.connection.getVersion(), 24);
    final db = upgraded.connection;
    expect(await db.query('merchant_aliases'), hasLength(2));
    await expectLater(
      db.insert('merchant_aliases', alias('z', 'c', 'same')),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      db.insert(
        'merchant_aliases',
        alias('replacement', 'a', 'same'),
        conflictAlgorithm: ConflictAlgorithm.replace,
      ),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      db.update(
        'merchant_aliases',
        {'merchant_id': 'c'},
        where: 'id = ?',
        whereArgs: ['x'],
      ),
      throwsA(isA<DatabaseException>()),
    );
    await expectLater(
      db.update(
        'merchants',
        {'normalized_name': 'same'},
        where: 'id = ?',
        whereArgs: ['c'],
      ),
      throwsA(isA<DatabaseException>()),
    );
    await db.transaction((tx) async {
      await tx.insert('merchant_alias_restore_context', {'id': 1});
      await tx.insert('merchant_aliases', alias('z', 'c', 'same'));
      await tx.delete('merchant_alias_restore_context');
    });
    expect(await db.query('merchant_aliases'), hasLength(3));
    expect(await db.query('merchant_alias_restore_context'), isEmpty);
    await upgraded.close();
    await upgraded.open();
    expect(await upgraded.connection.query('merchant_aliases'), hasLength(3));
    expect(await upgraded.passesIntegrityCheck(), isTrue);
  });
}
