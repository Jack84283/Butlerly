import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:butlerly/core/data/backup_encryption.dart';
import 'package:butlerly/core/data/local_backup_manager.dart';
import 'package:butlerly/core/data/local_data_gateway.dart';
import 'package:butlerly/core/data/local_data_manager.dart';
import 'package:butlerly/core/data/raw_backup_archive.dart';
import 'package:butlerly/core/data/raw_backup_service.dart';
import 'package:butlerly/core/data/raw_merge_service.dart';
import 'package:butlerly/core/data/raw_restore_service.dart';
import 'package:butlerly/core/database/local_database.dart';
import 'package:butlerly/core/evidence/evidence_mutation_lock.dart';
import 'package:butlerly/core/logging/app_logger.dart';
import 'package:butlerly_database/butlerly_database.dart' show ButlerlyDatabase;
import 'package:butlerly_finance_application/butlerly_finance_application.dart'
    show
        LocalRestoreMode,
        NewerBackupSchemaException,
        RestoreRecoveryRequiredException,
        WorkspaceActionInterrupted,
        WorkspaceDataService;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    if (Platform.isMacOS) {
      // flutter test does not register AppDelegate's native method channel.
      // Exercise the same no-replace POSIX link semantics on the macOS host,
      // while a separate native build verifies Swift channel compilation.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('butlerly/storage_capacity'),
            (call) async {
              if (call.method != 'publishNoReplace') return null;
              final arguments = call.arguments as Map<Object?, Object?>;
              final source = arguments['source'] as String;
              final destination = arguments['destination'] as String;
              final result = await Process.run('ln', [source, destination]);
              if (result.exitCode != 0) {
                throw PlatformException(code: 'publish_failed');
              }
              return null;
            },
          );
    }
  });

  late Directory root;
  late Directory databaseDirectory;
  late Directory evidence;
  late LocalDatabase database;
  late RawBackupService backups;
  late RawRestoreService restores;

  Future<void> setProbe(String value) async {
    await database.database.insert('restore_probe', {
      'id': 'original',
      'value': value,
    });
  }

  Future<String> getProbe() async {
    final rows = await database.database.query(
      'restore_probe',
      columns: ['value'],
      where: 'id = ?',
      whereArgs: ['original'],
    );
    return rows.single['value']! as String;
  }

  Future<void> referenceEvidence(String id, String fileName) async {
    await database.database.insert('provenances', {
      'id': 'provenance-$id',
      'source_type': 'manual',
      'captured_at': '2026-11-05T00:00:00Z',
    });
    await database.database.insert('evidence_items', {
      'id': id,
      'type': 'receipt',
      'original_name': fileName,
      'media_type': 'application/octet-stream',
      'provenance_id': 'provenance-$id',
      'created_at': '2026-11-05T00:00:00Z',
      'local_file_name': fileName,
    });
  }

  /// Build a genuine encrypted raw archive containing a prior SQLite schema.
  /// The archived database is made from real app tables, not a mocked schema.
  Future<File> archivedSchema({
    required int version,
    required String label,
  }) async {
    final oldDb = File(path.join(root.path, '$label.sqlite'));
    final quoted = oldDb.path.replaceAll("'", "''");
    await database.database.execute("VACUUM INTO '$quoted'");
    final connection = await databaseFactoryFfi.openDatabase(oldDb.path);
    try {
      if (version == 17 || version == 18) {
        // Deployment schema 19 introduces financial_profiles.
        await connection.execute('DROP TABLE financial_profiles');
      }
      if (version == 17) {
        // Deployment schema 18 introduces budgets.
        await connection.execute('DROP TABLE budgets');
      }
      await connection.execute('PRAGMA user_version = $version');
    } finally {
      await connection.close();
    }
    final plain = File(path.join(root.path, '$label.raw'));
    await const RawBackupArchive().write(
      sqliteSnapshot: oldDb,
      evidenceDirectory: evidence,
      referencedEvidencePaths: const [],
      destination: plain,
      recordCount: 1,
    );
    final encrypted = File(path.join(root.path, '$label.butlerly'));
    await const BackupEncryption().encrypt(
      plain,
      encrypted,
      password: 'correct horse battery staple',
      innerFormat: 'butlerly-raw-backup',
    );
    return encrypted;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('butlerly-replace-test-');
    databaseDirectory = Directory(path.join(root.path, 'db'))
      ..createSync(recursive: true);
    evidence = Directory(path.join(root.path, 'evidence'))
      ..createSync(recursive: true);
    database = LocalDatabase(
      logger: AppLogger(),
      factory: databaseFactoryFfi,
      databaseDirectory: databaseDirectory.path,
    );
    await database.initialize();
    await database.database.execute(
      'CREATE TABLE restore_probe (id TEXT PRIMARY KEY, value TEXT)',
    );
    backups = RawBackupService(
      database,
      LocalDataManager(database, localEvidenceDirectory: evidence),
    );
    restores = RawRestoreService(database, backups);
  });

  tearDown(() async {
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test(
    'restore and erase recheck after waiting for the evidence queue',
    () async {
      final data = LocalDataManager(database, localEvidenceDirectory: evidence);
      final gateway = LocalWorkspaceDataGateway(
        LocalBackupManager(database, data),
        data,
      );
      final blocker = Completer<void>();
      final held = EvidenceMutationLock.runExclusive(() => blocker.future);
      var authorized = true;
      final service = WorkspaceDataService(
        gateway,
        refreshSystemData: () async {},
      );
      final actions = [
        for (final mode in LocalRestoreMode.values)
          service.restore(
            path.join(databaseDirectory.path, 'unused.butlerly'),
            mode: mode,
            password: 'unused',
            authorize: () => authorized,
          ),
        service.eraseAll(authorize: () => authorized),
      ];
      final assertions = [
        for (final action in actions)
          expectLater(action, throwsA(isA<WorkspaceActionInterrupted>())),
      ];
      authorized = false;
      blocker.complete();
      await held;
      await Future.wait(assertions);
    },
  );

  test(
    'Replace rejects a WAL reader without hanging or modifying local data',
    () async {
      await database.database.execute('PRAGMA journal_mode=WAL');
      await setProbe('archived');
      final archive = File(path.join(root.path, 'reader-blocked.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );

      final reader = await databaseFactoryFfi.openDatabase(
        database.persistenceDatabase.path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      // Exercise native SQLite's default zero timeout. A failed checkpoint
      // must restore this exact per-connection setting before returning.
      await database.database.rawQuery('PRAGMA busy_timeout = 0');
      expect(
        (await database.database.rawQuery(
          'PRAGMA busy_timeout',
        )).single['timeout'],
        0,
      );
      // A deferred read transaction retains a WAL snapshot without
      // obtaining an exclusive writer lock, so live writes can still commit.
      // sqflite's transaction() may start a write transaction instead.
      await reader.execute('BEGIN DEFERRED');
      await reader.query('restore_probe');
      try {
        await database.database.update(
          'restore_probe',
          {'value': 'keep-live'},
          where: 'id = ?',
          whereArgs: ['original'],
        );
        await expectLater(
          restores
              .restoreReplace(archive, password: 'correct horse battery staple')
              .timeout(const Duration(seconds: 15)),
          throwsA(isA<StateError>()),
        );
        expect(await getProbe(), 'keep-live');
        expect(
          (await database.database.rawQuery(
            'PRAGMA busy_timeout',
          )).single['timeout'],
          0,
        );
        expect(
          await File(
            path.join(databaseDirectory.path, '.raw-restore-journal.json'),
          ).exists(),
          isFalse,
        );
      } finally {
        await reader.execute('ROLLBACK');
        await reader.close();
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'Replace restores original SQLite records and attachment bytes',
    () async {
      final originalPersistence = database.persistenceDatabase;
      await setProbe('saved');
      final receipt = File(path.join(evidence.path, 'receipt.bin'));
      await receipt.writeAsBytes([0, 11, 22, 33]);
      final archive = File(path.join(root.path, 'original.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );

      await database.database.update(
        'restore_probe',
        {'value': 'newer-live-value'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      await receipt.writeAsBytes([9, 8, 7]);
      final inspection = await restores.restoreReplace(
        archive,
        password: 'correct horse battery staple',
      );

      expect(inspection.attachmentCount, 1);
      expect(await getProbe(), 'saved');
      expect(await receipt.readAsBytes(), [0, 11, 22, 33]);
      expect(
        identical(originalPersistence, database.persistenceDatabase),
        isTrue,
      );
      expect(
        await File(
          path.join(databaseDirectory.path, '.raw-restore-journal.json'),
        ).exists(),
        isFalse,
      );
    },
  );

  test(
    'committed Replace succeeds when prior-evidence cleanup is unsafe',
    () async {
      if (Platform.isWindows) return;
      await setProbe('from-archive');
      final archive = File(path.join(root.path, 'postcommit-cleanup.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.update(
        'restore_probe',
        {'value': 'before-replace'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      final external = File(path.join(root.path, 'protected-external.txt'));
      await external.writeAsString('do not remove');
      Directory? oldEvidence;
      final result = await restores.restoreReplace(
        archive,
        password: 'correct horse battery staple',
        onStage: (stage) async {
          if (stage == 'restored database reopened') {
            final dirs = await evidence.parent
                .list(followLinks: false)
                .where(
                  (entry) =>
                      entry is Directory &&
                      path
                          .basename(entry.path)
                          .startsWith('evidence.raw-restore-previous-'),
                )
                .toList();
            expect(dirs, hasLength(1));
            oldEvidence = dirs.single as Directory;
            await Link(
              path.join(oldEvidence!.path, 'untrusted-link'),
            ).create(external.path);
          }
        },
      );
      expect(result.recordCount, greaterThanOrEqualTo(0));
      expect(await getProbe(), 'from-archive');
      expect(await external.readAsString(), 'do not remove');
      expect(await oldEvidence!.exists(), isTrue);
      expect(
        await File(
          path.join(databaseDirectory.path, '.raw-restore-journal.json'),
        ).exists(),
        isFalse,
      );
    },
  );

  test('a raw backup restores to an independent installation', () async {
    await setProbe('portable-snapshot');
    final sourceEvidence = File(path.join(evidence.path, 'receipt.bin'));
    await sourceEvidence.writeAsBytes([2, 4, 6, 8]);
    final archive = File(path.join(root.path, 'portable.butlerly'));
    await backups.createBackup(
      archive,
      password: 'correct horse battery staple',
    );
    final originalBytes = await archive.readAsBytes();

    // A second SQLite installation has a different app-support directory and
    // evidence directory. Nothing in the backup identifies the source device.
    final targetDirectory = Directory(path.join(root.path, 'destination-db'))
      ..createSync(recursive: true);
    final targetEvidence = Directory(
      path.join(root.path, 'destination-evidence'),
    )..createSync(recursive: true);
    final target = LocalDatabase(
      logger: AppLogger(),
      factory: databaseFactoryFfi,
      databaseDirectory: targetDirectory.path,
    );
    await target.initialize();
    try {
      final targetData = LocalDataManager(
        target,
        localEvidenceDirectory: targetEvidence,
      );
      final targetBackups = RawBackupService(target, targetData);
      final restore = RawRestoreService(target, targetBackups);
      final preview = await targetBackups.inspect(
        archive,
        password: 'correct horse battery staple',
      );
      expect(preview.createdAtUtc, isA<DateTime>());
      await restore.restoreReplace(
        archive,
        password: 'correct horse battery staple',
      );

      final sourceRows = await target.database.query('restore_probe');
      expect(sourceRows.single['value'], 'portable-snapshot');
      expect(
        await File(path.join(targetEvidence.path, 'receipt.bin')).readAsBytes(),
        [2, 4, 6, 8],
      );
      expect(await archive.readAsBytes(), originalBytes);
    } finally {
      await target.close();
    }
  });

  test('failure after old DB moved rolls back the exact live state', () async {
    await setProbe('saved');
    final receipt = File(path.join(evidence.path, 'receipt.bin'));
    await receipt.writeAsBytes([1, 2, 3]);
    final archive = File(path.join(root.path, 'original.butlerly'));
    await backups.createBackup(
      archive,
      password: 'correct horse battery staple',
    );
    await database.database.update(
      'restore_probe',
      {'value': 'must-stay-live'},
      where: 'id = ?',
      whereArgs: ['original'],
    );
    await receipt.writeAsBytes([7, 8, 9]);

    await expectLater(
      restores.restoreReplace(
        archive,
        password: 'correct horse battery staple',
        onStage: (stage) async {
          if (stage == 'original SQLite preserved') {
            throw StateError('injected restore interruption');
          }
        },
      ),
      throwsA(isA<StateError>()),
    );
    expect(await getProbe(), 'must-stay-live');
    expect(await receipt.readAsBytes(), [7, 8, 9]);
    expect(
      await File(
        path.join(databaseDirectory.path, '.raw-restore-journal.json'),
      ).exists(),
      isFalse,
    );
  });

  test(
    'production gateway uses raw backup and Replace without rule validation',
    () async {
      await setProbe('archived');
      final manager = LocalDataManager(
        database,
        localEvidenceDirectory: evidence,
      );
      final gateway = LocalWorkspaceDataGateway(
        LocalBackupManager(database, manager),
        manager,
      );
      final archive = File(path.join(root.path, 'gateway.butlerly'));
      await gateway.createPortableBackup(
        archive.path,
        password: 'correct horse battery staple',
      );
      final preview = await gateway.inspect(
        archive.path,
        password: 'correct horse battery staple',
      );
      expect(preview.createdAtUtc, isA<DateTime>());
      await database.database.update(
        'restore_probe',
        {'value': 'changed-locally'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      var businessRefreshCalled = false;
      final result = await gateway.restore(
        archive.path,
        mode: LocalRestoreMode.replace,
        password: 'correct horse battery staple',
        postActivationRefresh: () async {
          businessRefreshCalled = true;
          throw StateError('Business validation must not run during restore.');
        },
      );
      expect(result.mode, LocalRestoreMode.replace);
      expect(businessRefreshCalled, isFalse);
      expect(await getProbe(), 'archived');
    },
  );

  test(
    'Restore fences direct repository writes in the final activation window',
    () async {
      await setProbe('snapshot-value');
      final archive = File(path.join(root.path, 'activation-fence.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      var sawFence = false;
      await restores.restoreReplace(
        archive,
        password: 'correct horse battery staple',
        onStage: (stage) async {
          if (stage == 'restore write barrier entered') {
            sawFence = true;
            expect(() => database.database, throwsA(isA<Exception>()));
            expect(
              () => database.persistenceDatabase.connection,
              throwsA(isA<Exception>()),
            );
          }
        },
      );
      expect(sawFence, isTrue);
      expect(await getProbe(), 'snapshot-value');
      // Normal reads and writes are available again only after commit.
      await database.database.insert('restore_probe', {
        'id': 'post-restore',
        'value': 'write-now-allowed',
      });
      final rows = await database.database.query(
        'restore_probe',
        where: 'id = ?',
        whereArgs: ['post-restore'],
      );
      expect(rows.single['value'], 'write-now-allowed');
    },
  );

  test(
    'Merge keeps local changes, imports missing rows and preserves files',
    () async {
      await setProbe('archived-value');
      await database.database.insert('restore_probe', {
        'id': 'backup-only',
        'value': 'from-backup',
      });
      final shared = File(path.join(evidence.path, 'shared.bin'));
      final fromBackup = File(path.join(evidence.path, 'from-backup.bin'));
      await shared.writeAsBytes([1, 2, 3]);
      await fromBackup.writeAsBytes([4, 5, 6]);
      await referenceEvidence('shared', 'shared.bin');
      await referenceEvidence('from-backup', 'from-backup.bin');

      final archive = File(path.join(root.path, 'merge-source.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );

      await database.database.update(
        'restore_probe',
        {'value': 'local-wins'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      await database.database.delete(
        'restore_probe',
        where: 'id = ?',
        whereArgs: ['backup-only'],
      );
      await database.database.insert('restore_probe', {
        'id': 'local-only',
        'value': 'new-local',
      });
      await shared.writeAsBytes([7, 8, 9]);
      await fromBackup.delete();
      final localFile = File(path.join(evidence.path, 'local-only.bin'));
      await localFile.writeAsBytes([10]);

      final merged = await RawMergeService(
        database,
        backups,
        restores,
      ).restoreMerge(archive, password: 'correct horse battery staple');
      expect(merged.recordCount, greaterThan(0));
      expect(await getProbe(), 'local-wins');
      final rows = await database.database.query('restore_probe');
      expect(rows.map((row) => row['id']).toSet(), {
        'original',
        'backup-only',
        'local-only',
      });
      expect(await shared.readAsBytes(), [7, 8, 9]);
      expect(await fromBackup.readAsBytes(), [4, 5, 6]);
      expect(await localFile.readAsBytes(), [10]);
    },
  );

  test(
    'Merge cannot overwrite an attachment created at the publish boundary',
    () async {
      await setProbe('archived');
      final receipt = File(path.join(evidence.path, 'race-receipt.bin'));
      await receipt.writeAsBytes([1, 2, 3]);
      await referenceEvidence('race', 'race-receipt.bin');
      final archive = File(path.join(root.path, 'race-evidence.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await receipt.delete();
      await database.database.update(
        'restore_probe',
        {'value': 'local-wins'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      var injected = false;
      await expectLater(
        RawMergeService(database, backups, restores).restoreMerge(
          archive,
          password: 'correct horse battery staple',
          onStage: (stage) async {
            if (stage == 'before atomic evidence publish') {
              injected = true;
              // Mimics another process writing after the first exists check.
              await receipt.writeAsBytes([9, 8, 7]);
            }
          },
        ),
        throwsA(isA<FormatException>()),
      );
      expect(injected, isTrue);
      expect(await receipt.readAsBytes(), [9, 8, 7]);
      expect(await getProbe(), 'local-wins');
      expect(await archive.exists(), isTrue);
    },
  );

  for (final (sourceLocale, localLocale) in const [
    ('en_US', 'es_ES'),
    ('en_US', null),
    (null, 'es_ES'),
  ]) {
    test(
      'Merge keeps Android SQLite metadata local ($sourceLocale → $localLocale)',
      () async {
        Future<void> setAndroidLocale(String locale) async {
          await database.database.execute(
            'CREATE TABLE android_metadata (locale TEXT)',
          );
          await database.database.insert('android_metadata', {
            'locale': locale,
          });
        }

        await setProbe('backup');
        await database.database.insert('restore_probe', {
          'id': 'backup-only',
          'value': 'import-me',
        });
        if (sourceLocale != null) await setAndroidLocale(sourceLocale);
        final archive = File(path.join(root.path, 'merge-device.butlerly'));
        await backups.createBackup(
          archive,
          password: 'correct horse battery staple',
        );

        if (sourceLocale != null) {
          await database.database.execute('DROP TABLE android_metadata');
        }
        if (localLocale != null) await setAndroidLocale(localLocale);
        await database.database.update(
          'restore_probe',
          {'value': 'local-wins'},
          where: 'id = ?',
          whereArgs: ['original'],
        );
        await database.database.delete(
          'restore_probe',
          where: 'id = ?',
          whereArgs: ['backup-only'],
        );

        await RawMergeService(
          database,
          backups,
          restores,
        ).restoreMerge(archive, password: 'correct horse battery staple');

        expect(await getProbe(), 'local-wins');
        final imported = await database.database.query(
          'restore_probe',
          where: 'id = ?',
          whereArgs: ['backup-only'],
        );
        expect(imported.single['value'], 'import-me');
        if (localLocale == null) {
          final tables = await database.database.query(
            'sqlite_master',
            where: 'type = ? AND name = ?',
            whereArgs: ['table', 'android_metadata'],
          );
          expect(tables, isEmpty);
        } else {
          expect(await database.database.query('android_metadata'), [
            {'locale': localLocale},
          ]);
        }
      },
    );
  }

  test('Merge still rejects a mismatched application table', () async {
    await setProbe('local-record');
    await database.database.execute(
      'CREATE TABLE unexpected_table (id TEXT PRIMARY KEY)',
    );
    final archive = File(path.join(root.path, 'merge-unknown-table.butlerly'));
    await backups.createBackup(
      archive,
      password: 'correct horse battery staple',
    );
    await database.database.execute('DROP TABLE unexpected_table');

    await expectLater(
      RawMergeService(
        database,
        backups,
        restores,
      ).restoreMerge(archive, password: 'correct horse battery staple'),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('unknown SQLite table unexpected_table'),
        ),
      ),
    );
    expect(await getProbe(), 'local-record');
  });

  test(
    'interrupted Merge leaves no partial attachment at its final pathname',
    () async {
      await setProbe('archived');
      final receipt = File(path.join(evidence.path, 'atomic-receipt.bin'));
      await receipt.writeAsBytes([1, 2, 3, 4]);
      await referenceEvidence('atomic', 'atomic-receipt.bin');
      final archive = File(path.join(root.path, 'atomic-receipt.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await receipt.delete();
      var reached = false;
      await expectLater(
        RawMergeService(database, backups, restores).restoreMerge(
          archive,
          password: 'correct horse battery staple',
          onStage: (stage) async {
            if (stage == 'before atomic evidence publish') {
              reached = true;
              throw StateError('simulated process interruption before link');
            }
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(reached, isTrue);
      expect(await receipt.exists(), isFalse);
      expect(await getProbe(), 'archived');

      // The intact staged archive remains safe to retry. A successful retry
      // makes the complete attachment visible, never half a stream.
      await RawMergeService(
        database,
        backups,
        restores,
      ).restoreMerge(archive, password: 'correct horse battery staple');
      expect(await receipt.readAsBytes(), [1, 2, 3, 4]);
    },
  );

  test(
    'crash immediately after atomic link leaves complete immutable evidence',
    () async {
      await setProbe('backup-value');
      final evidenceFile = File(
        path.join(evidence.path, 'complete-receipt.bin'),
      );
      final bytes = List<int>.generate(4096, (i) => i % 251);
      await evidenceFile.writeAsBytes(bytes);
      await referenceEvidence('complete', 'complete-receipt.bin');
      final archive = File(path.join(root.path, 'complete-receipt.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await evidenceFile.delete();
      var linked = false;
      await expectLater(
        RawMergeService(database, backups, restores).restoreMerge(
          archive,
          password: 'correct horse battery staple',
          onStage: (stage) async {
            if (stage == 'after atomic evidence publish') {
              linked = true;
              throw StateError('crash after link, before SQL commit');
            }
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(linked, isTrue);
      expect(await evidenceFile.readAsBytes(), bytes);
      expect(await getProbe(), 'backup-value');
      await RawMergeService(
        database,
        backups,
        restores,
      ).restoreMerge(archive, password: 'correct horse battery staple');
      expect(await evidenceFile.readAsBytes(), bytes);
    },
  );

  test(
    'Merge skips unreferenced backup files and local-wins evidence paths',
    () async {
      await setProbe('archived');
      await referenceEvidence('shared-id', 'backup-name.bin');
      final archivedFile = File(path.join(evidence.path, 'backup-name.bin'));
      final unreferenced = File(path.join(evidence.path, 'orphan.bin'));
      await archivedFile.writeAsBytes([1, 2, 3]);
      await unreferenced.writeAsBytes([7, 7, 7]);
      final archive = File(
        path.join(root.path, 'local-wins-evidence.butlerly'),
      );
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );

      // Same evidence identity now points to another original local file.
      await database.database.update(
        'evidence_items',
        {'local_file_name': 'local-name.bin'},
        where: 'id = ?',
        whereArgs: ['shared-id'],
      );
      await archivedFile.delete();
      await unreferenced.delete();
      final localFile = File(path.join(evidence.path, 'local-name.bin'));
      await localFile.writeAsBytes([9, 8, 7]);

      final merged = await RawMergeService(
        database,
        backups,
        restores,
      ).restoreMerge(archive, password: 'correct horse battery staple');
      expect(merged.attachmentCount, 0);
      expect(await archivedFile.exists(), isFalse);
      expect(await unreferenced.exists(), isFalse);
      expect(await localFile.readAsBytes(), [9, 8, 7]);
      final stored = await database.database.query(
        'evidence_items',
        where: 'id = ?',
        whereArgs: ['shared-id'],
      );
      expect(stored.single['local_file_name'], 'local-name.bin');
      expect(await archive.exists(), isTrue);
    },
  );

  test('Merge publishes only referenced imported backup evidence', () async {
    await setProbe('archived');
    await referenceEvidence('imported-evidence', 'wanted.bin');
    final wanted = File(path.join(evidence.path, 'wanted.bin'));
    final orphan = File(path.join(evidence.path, 'unreferenced.bin'));
    await wanted.writeAsBytes([1, 3, 5]);
    await orphan.writeAsBytes([2, 4, 6]);
    final archive = File(path.join(root.path, 'referenced-only.butlerly'));
    await backups.createBackup(
      archive,
      password: 'correct horse battery staple',
    );
    await database.database.delete(
      'evidence_items',
      where: 'id = ?',
      whereArgs: ['imported-evidence'],
    );
    await database.database.delete(
      'provenances',
      where: 'id = ?',
      whereArgs: ['provenance-imported-evidence'],
    );
    // This test models a missing identity, not a deliberately deleted one.
    // Real deletion tombstones must continue to prevent resurrection.
    await database.database.delete(
      'entity_tombstones',
      where: 'entity_type IN (?, ?) AND entity_id IN (?, ?)',
      whereArgs: [
        'evidence_items',
        'provenances',
        'imported-evidence',
        'provenance-imported-evidence',
      ],
    );
    await wanted.delete();
    await orphan.delete();

    final merged = await RawMergeService(
      database,
      backups,
      restores,
    ).restoreMerge(archive, password: 'correct horse battery staple');
    expect(merged.attachmentCount, 1);
    expect(await wanted.readAsBytes(), [1, 3, 5]);
    expect(await orphan.exists(), isFalse);
  });

  test(
    'Merge does not adopt unreferenced archived bytes for a local-only ID',
    () async {
      await setProbe('backup-value');
      final orphan = File(path.join(evidence.path, 'same-name.bin'));
      await orphan.writeAsBytes([1, 2, 3]);
      final archive = File(path.join(root.path, 'unreferenced-name.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await orphan.delete();
      // This local-only evidence row references the same filename, but the
      // archive did not contain the corresponding evidence identity.
      await referenceEvidence('local-only-evidence', 'same-name.bin');

      final merged = await RawMergeService(
        database,
        backups,
        restores,
      ).restoreMerge(archive, password: 'correct horse battery staple');
      expect(merged.attachmentCount, 0);
      expect(await orphan.exists(), isFalse);
      final rows = await database.database.query(
        'evidence_items',
        where: 'id = ?',
        whereArgs: ['local-only-evidence'],
      );
      expect(rows.single['local_file_name'], 'same-name.bin');
    },
  );

  test(
    'Merge counts imported rows and all preexisting local domain rows',
    () async {
      await setProbe('backup-value');
      await database.database.insert('restore_probe', {
        'id': 'import-only',
        'value': 'backup-row',
      });
      final file = File(path.join(evidence.path, 'imported-receipt.bin'));
      await file.writeAsBytes([1, 2, 3]);
      await referenceEvidence('counts', 'imported-receipt.bin');
      final archive = File(path.join(root.path, 'counts.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.delete(
        'restore_probe',
        where: 'id = ?',
        whereArgs: ['import-only'],
      );
      await database.database.insert('restore_probe', {
        'id': 'local-only',
        'value': 'keep-row',
      });
      await file.delete();

      final allTables = await database.database.rawQuery(
        'SELECT name FROM sqlite_master WHERE type = ? '
        "AND name NOT LIKE 'sqlite_%'",
        ['table'],
      );
      const nonDomain = {
        'restore_context',
        'restore_commits',
        'entity_tombstones',
      };
      var expectedKept = 0;
      for (final row in allTables) {
        final table = row['name'] as String;
        if (nonDomain.contains(table)) continue;
        final query = await database.database.rawQuery(
          'SELECT COUNT(*) AS total FROM "$table"',
        );
        expectedKept += query.single['total'] as int;
      }

      final manager = LocalBackupManager(
        database,
        LocalDataManager(database, localEvidenceDirectory: evidence),
      );
      final gateway = LocalWorkspaceDataGateway(
        manager,
        LocalDataManager(database, localEvidenceDirectory: evidence),
      );
      final result = await gateway.restore(
        archive.path,
        mode: LocalRestoreMode.merge,
        password: 'correct horse battery staple',
        postActivationRefresh: () async {},
      );
      expect(result.restoredRows, greaterThan(0));
      expect(result.keptNewerLocalRows, expectedKept);
      expect(result.restoredEvidence, 1);
      expect(await getProbe(), 'backup-value');
      final ids = (await database.database.query(
        'restore_probe',
      )).map((row) => row['id']).toSet();
      expect(ids, containsAll(['local-only', 'import-only']));
    },
  );

  test(
    'Merge refuses to attach imported children to conflicting local parents',
    () async {
      await database.database.execute(
        'CREATE TABLE merge_parent (id TEXT PRIMARY KEY, label TEXT NOT NULL)',
      );
      await database.database.execute(
        'CREATE TABLE merge_child (id TEXT PRIMARY KEY, '
        'parent_id TEXT NOT NULL REFERENCES merge_parent(id))',
      );
      await database.database.insert('merge_parent', {
        'id': 'same-parent-id',
        'label': 'original-category',
      });
      await database.database.insert('merge_child', {
        'id': 'backup-only-child',
        'parent_id': 'same-parent-id',
      });
      final archive = File(path.join(root.path, 'parent-conflict.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.update(
        'merge_parent',
        {'label': 'different-local-category'},
        where: 'id = ?',
        whereArgs: ['same-parent-id'],
      );
      await database.database.delete('merge_child');

      await expectLater(
        RawMergeService(
          database,
          backups,
          restores,
        ).restoreMerge(archive, password: 'correct horse battery staple'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('referenced merge_parent identity differs'),
          ),
        ),
      );
      final parents = await database.database.query('merge_parent');
      expect(parents.single['label'], 'different-local-category');
      expect(await database.database.query('merge_child'), isEmpty);
    },
  );

  test(
    'Merge rejects an orphaned backup child instead of adopting local parent',
    () async {
      await database.database.execute(
        'CREATE TABLE orphan_parent (id TEXT PRIMARY KEY, label TEXT NOT NULL)',
      );
      await database.database.execute(
        'CREATE TABLE orphan_child (id TEXT PRIMARY KEY, '
        'parent_id TEXT NOT NULL REFERENCES orphan_parent(id))',
      );
      await database.database.insert('orphan_parent', {
        'id': 'shared-id',
        'label': 'local-parent',
      });

      // Build a deliberately damaged backup that contains a child whose
      // original parent is absent. Target SQLite has a parent with the same
      // identifier, so target-only FK checks would incorrectly pass.
      final sourceFile = File(path.join(root.path, 'orphan-source.sqlite'));
      final quoted = sourceFile.path.replaceAll("'", "''");
      await database.database.execute("VACUUM INTO '$quoted'");
      final source = await databaseFactoryFfi.openDatabase(sourceFile.path);
      try {
        await source.execute('PRAGMA foreign_keys = OFF');
        await source.insert('orphan_child', {
          'id': 'orphan-in-source',
          'parent_id': 'shared-id',
        });
        await source.delete(
          'orphan_parent',
          where: 'id = ?',
          whereArgs: ['shared-id'],
        );
        final orphans = await source.rawQuery('PRAGMA foreign_key_check');
        expect(orphans, isNotEmpty);
      } finally {
        await source.close();
      }
      final plain = File(path.join(root.path, 'orphan-source.raw'));
      await const RawBackupArchive().write(
        sqliteSnapshot: sourceFile,
        evidenceDirectory: evidence,
        referencedEvidencePaths: const [],
        destination: plain,
        recordCount: 1,
      );
      final encrypted = File(path.join(root.path, 'orphan-source.butlerly'));
      await const BackupEncryption().encrypt(
        plain,
        encrypted,
        password: 'correct horse battery staple',
        innerFormat: 'butlerly-raw-backup',
      );
      await expectLater(
        RawMergeService(
          database,
          backups,
          restores,
        ).restoreMerge(encrypted, password: 'correct horse battery staple'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('unresolved foreign-key references'),
          ),
        ),
      );
      expect(
        (await database.database.query('orphan_parent')).single['label'],
        'local-parent',
      );
      expect(await database.database.query('orphan_child'), isEmpty);
    },
  );

  test(
    'Merge aborts when a direct SQLite write arrives during staging',
    () async {
      await setProbe('archived-value');
      final archive = File(path.join(root.path, 'live-write.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.update(
        'restore_probe',
        {'value': 'local-value'},
        where: 'id = ?',
        whereArgs: ['original'],
      );

      await expectLater(
        RawMergeService(database, backups, restores).restoreMerge(
          archive,
          password: 'correct horse battery staple',
          onStage: (stage) async {
            if (stage == 'attachment staging') {
              await database.database.insert('restore_probe', {
                'id': 'late-local-write',
                'value': 'keep-this-value',
              });
            }
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(await getProbe(), 'local-value');
      final late = await database.database.query(
        'restore_probe',
        where: 'id = ?',
        whereArgs: ['late-local-write'],
      );
      expect(late.single['value'], 'keep-this-value');
      expect(
        await File(
          path.join(databaseDirectory.path, '.raw-restore-journal.json'),
        ).exists(),
        isFalse,
      );
    },
  );

  test(
    'Merge preserves a committed write from a retained connection after fence',
    () async {
      await setProbe('archived-state');
      final archive = File(path.join(root.path, 'late-after-fence.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.update(
        'restore_probe',
        {'value': 'newer-local'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      // Simulates code that had retained a direct sqflite connection before
      // the Restore maintenance fence was enabled.
      final retained = database.database;
      var injected = false;
      await expectLater(
        RawMergeService(database, backups, restores).restoreMerge(
          archive,
          password: 'correct horse battery staple',
          onStage: (stage) async {
            if (stage == 'before transactional merge') {
              injected = true;
              await retained.insert('restore_probe', {
                'id': 'committed-after-final-revision',
                'value': 'must-not-be-lost',
              });
            }
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(injected, isTrue);
      expect(await getProbe(), 'newer-local');
      final late = await database.database.query(
        'restore_probe',
        where: 'id = ?',
        whereArgs: ['committed-after-final-revision'],
      );
      expect(late.single['value'], 'must-not-be-lost');
      expect(
        await File(
          path.join(databaseDirectory.path, '.raw-restore-journal.json'),
        ).exists(),
        isFalse,
      );
    },
  );

  test(
    'Merge SQLite transaction excludes a competing independent writer',
    () async {
      if (!Platform.isLinux) return; // CI provides python3 + POSIX SQLite.
      await setProbe('backup-value');
      final archive = File(path.join(root.path, 'external-writer.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.update(
        'restore_probe',
        {'value': 'local-wins'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      var attempted = false;
      var pathStayedPresent = false;
      final backupFile = File(database.persistenceDatabase.path);
      await RawMergeService(database, backups, restores).restoreMerge(
        archive,
        password: 'correct horse battery staple',
        onStage: (stage) async {
          if (stage == 'original SQLite preserved') {
            pathStayedPresent = await backupFile.exists();
          }
          if (stage == 'transactional merge write lock acquired') {
            attempted = true;
            const writer =
                'import sqlite3,sys\n'
                'db=sqlite3.connect(sys.argv[1],timeout=0.1)\n'
                'db.execute("BEGIN IMMEDIATE")\n'
                'db.execute("INSERT INTO restore_probe (id,value) VALUES '
                '(?,?)",("external-late","must-not-be-lost"))\n'
                'db.commit()\n';
            final process = await Process.run('python3', [
              '-c',
              writer,
              backupFile.path,
            ]);
            expect(
              process.exitCode,
              isNot(0),
              reason:
                  'An external SQLite writer committed during the '
                  'transactionally locked Merge write window.',
            );
          }
        },
      );
      expect(attempted, isTrue);
      expect(pathStayedPresent, isTrue);
      expect(await getProbe(), 'local-wins');
      expect(
        await database.database.query(
          'restore_probe',
          where: 'id = ?',
          whereArgs: ['external-late'],
        ),
        isEmpty,
      );
    },
  );

  test('retired physical Merge entry point fails closed', () async {
    await setProbe('must-remain');
    await expectLater(
      restores.restoreReplace(
        File(path.join(root.path, 'unused-archive.butlerly')),
        password: 'unused password',
        prepareStaging: (staging, inspection) async => inspection,
      ),
      throwsA(isA<UnsupportedError>()),
    );
    expect(await getProbe(), 'must-remain');
  });

  test(
    'idle external SQLite connection resumes safely after in-place Merge',
    () async {
      if (!Platform.isLinux) return; // CI includes Python SQLite.
      await setProbe('archived-value');
      await database.database.insert('restore_probe', {
        'id': 'backup-only',
        'value': 'imported',
      });
      final archive = File(path.join(root.path, 'idle-reader.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.delete(
        'restore_probe',
        where: 'id = ?',
        whereArgs: ['backup-only'],
      );
      // Keep a separate process's connection open across Merge. With the
      // previous rename protocol it would retain an obsolete database inode.
      const worker =
          'import sqlite3,sys\n'
          'db=sqlite3.connect(sys.argv[1],timeout=5)\n'
          'db.execute("SELECT count(*) FROM restore_probe").fetchone()\n'
          'print("READY",flush=True)\n'
          'sys.stdin.readline()\n'
          'db.execute("INSERT INTO restore_probe(id,value) VALUES(?,?)",'
          '("external-after","committed-after-merge"))\n'
          'db.commit()\n'
          'print("DONE",flush=True)\n'
          'db.close()\n';
      final process = await Process.start('python3', [
        '-u',
        '-c',
        worker,
        database.persistenceDatabase.path,
      ]);
      addTearDown(() => process.kill());
      final output = process.stdout
          .transform(const SystemEncoding().decoder)
          .asBroadcastStream();
      await expectLater(output.first, completion(contains('READY')));
      await RawMergeService(
        database,
        backups,
        restores,
      ).restoreMerge(archive, password: 'correct horse battery staple');
      process.stdin.writeln('CONTINUE');
      await process.stdin.flush();
      expect(await process.exitCode, 0);
      final ids = (await database.database.query(
        'restore_probe',
      )).map((row) => row['id']).toSet();
      expect(ids, containsAll(['backup-only', 'external-after']));
    },
  );

  test(
    'Merge interruption rolls back SQL without replacing live DB file',
    () async {
      await setProbe('archived-value');
      final archive = File(path.join(root.path, 'atomic-rollback.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.update(
        'restore_probe',
        {'value': 'must-stay-live'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      var preserved = false;
      await expectLater(
        RawMergeService(database, backups, restores).restoreMerge(
          archive,
          password: 'correct horse battery staple',
          onStage: (stage) async {
            if (stage == 'original SQLite preserved') {
              preserved = true;
              expect(
                await File(database.persistenceDatabase.path).exists(),
                isTrue,
              );
              throw StateError(
                'injected failure before transactional Merge commit',
              );
            }
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(preserved, isTrue);
      expect(await getProbe(), 'must-stay-live');
      expect(
        await File(
          path.join(databaseDirectory.path, '.raw-restore-journal.json'),
        ).exists(),
        isFalse,
      );
    },
  );

  test('Merge respects local deletion tombstones', () async {
    await setProbe('archived-value');
    await database.database.insert('restore_probe', {
      'id': 'deleted-locally',
      'value': 'do-not-resurrect',
    });
    final archive = File(path.join(root.path, 'merge-tombstone.butlerly'));
    await backups.createBackup(
      archive,
      password: 'correct horse battery staple',
    );
    await database.database.delete(
      'restore_probe',
      where: 'id = ?',
      whereArgs: ['deleted-locally'],
    );
    await database.database.insert('entity_tombstones', {
      'entity_type': 'restore_probe',
      'entity_id': 'deleted-locally',
      'deleted_at': DateTime.now().toUtc().toIso8601String(),
    });

    await RawMergeService(
      database,
      backups,
      restores,
    ).restoreMerge(archive, password: 'correct horse battery staple');
    final rows = await database.database.query(
      'restore_probe',
      where: 'id = ?',
      whereArgs: ['deleted-locally'],
    );
    expect(rows, isEmpty);
  });

  test(
    'Replace upgrades prior schema in staging without changing archive',
    () async {
      await setProbe('older-backup-value');
      final oldArchive = await archivedSchema(
        version: 18,
        label: 'older-replace',
      );
      // Historical backups remain previewable, and migration only runs
      // after the user confirms Replace or Merge.
      final inspection = await backups.inspect(
        oldArchive,
        password: 'correct horse battery staple',
      );
      expect(inspection.recordCount, 1);
      final originalArchiveBytes = await oldArchive.readAsBytes();
      await database.database.update(
        'restore_probe',
        {'value': 'live-newer'},
        where: 'id = ?',
        whereArgs: ['original'],
      );

      await restores.restoreReplace(
        oldArchive,
        password: 'correct horse battery staple',
        onStage: (stage) async {
          if (stage == 'database connection close') {
            // Migration occurs before the first live database is closed.
            expect(await getProbe(), 'live-newer');
          }
        },
      );

      expect(await getProbe(), 'older-backup-value');
      final version = await database.database.rawQuery('PRAGMA user_version');
      expect(version.single.values.single, ButlerlyDatabase.databaseVersion);
      final profileTables = await database.database.rawQuery(
        "SELECT name FROM sqlite_master WHERE name = 'financial_profiles'",
      );
      expect(profileTables, hasLength(1));
      expect(await oldArchive.readAsBytes(), originalArchiveBytes);
    },
  );

  test(
    'Merge upgrades prior schema while retaining newer local records',
    () async {
      await setProbe('old-value');
      await database.database.insert('restore_probe', {
        'id': 'backup-only',
        'value': 'import-me',
      });
      final oldArchive = await archivedSchema(
        version: 18,
        label: 'older-merge',
      );
      await database.database.update(
        'restore_probe',
        {'value': 'local-kept'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      await database.database.delete(
        'restore_probe',
        where: 'id = ?',
        whereArgs: ['backup-only'],
      );

      await RawMergeService(
        database,
        backups,
        restores,
      ).restoreMerge(oldArchive, password: 'correct horse battery staple');
      expect(await getProbe(), 'local-kept');
      final imported = await database.database.query(
        'restore_probe',
        where: 'id = ?',
        whereArgs: ['backup-only'],
      );
      expect(imported.single['value'], 'import-me');
      final version = await database.database.rawQuery('PRAGMA user_version');
      expect(version.single.values.single, ButlerlyDatabase.databaseVersion);
    },
  );

  test('Replace applies consecutive historical schema migrations', () async {
    await setProbe('historical');
    final archive = await archivedSchema(
      version: 17,
      label: 'older-multiple-migrations',
    );
    await database.database.update(
      'restore_probe',
      {'value': 'changed-after-backup'},
      where: 'id = ?',
      whereArgs: ['original'],
    );

    await restores.restoreReplace(
      archive,
      password: 'correct horse battery staple',
    );
    expect(await getProbe(), 'historical');
    expect(
      (await database.database.rawQuery(
        'PRAGMA user_version',
      )).single.values.single,
      ButlerlyDatabase.databaseVersion,
    );
    final tables = await database.database.rawQuery(
      "SELECT name FROM sqlite_master "
      "WHERE name IN ('budgets', 'financial_profiles')",
    );
    expect(tables.map((table) => table['name']).toSet(), {
      'budgets',
      'financial_profiles',
    });
  });

  test('newer unsupported schema rejects without mutating live data', () async {
    await setProbe('never-change-live');
    final archive = await archivedSchema(
      version: ButlerlyDatabase.databaseVersion + 1,
      label: 'future-schema',
    );
    final originalArchiveBytes = await archive.readAsBytes();

    // The user sees an update-required prompt during the read-only preview,
    // before any Replace or Merge confirmation and before activation.
    await expectLater(
      backups.inspect(archive, password: 'correct horse battery staple'),
      throwsA(
        isA<NewerBackupSchemaException>()
            .having(
              (error) => error.backupVersion,
              'backupVersion',
              ButlerlyDatabase.databaseVersion + 1,
            )
            .having(
              (error) => error.supportedVersion,
              'supportedVersion',
              ButlerlyDatabase.databaseVersion,
            ),
      ),
    );
    await expectLater(
      restores.restoreReplace(
        archive,
        password: 'correct horse battery staple',
      ),
      throwsA(isA<NewerBackupSchemaException>()),
    );
    expect(await getProbe(), 'never-change-live');
    final version = await database.database.rawQuery('PRAGMA user_version');
    expect(version.single.values.single, ButlerlyDatabase.databaseVersion);
    expect(await archive.readAsBytes(), originalArchiveBytes);
  });

  test(
    'staging storage failure does not move original SQLite or evidence',
    () async {
      await setProbe('archived-value');
      final receipt = File(path.join(evidence.path, 'keep-local.bin'));
      await receipt.writeAsBytes([1, 2, 3]);
      final archive = File(path.join(root.path, 'storage-failure.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.update(
        'restore_probe',
        {'value': 'live-after-backup'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      await receipt.writeAsBytes([9, 8, 7]);

      await expectLater(
        restores.restoreReplace(
          archive,
          password: 'correct horse battery staple',
          onStage: (stage) async {
            if (stage == 'attachment staging') {
              throw const FileSystemException(
                'Not enough space to stage evidence',
                '',
                OSError('No space left on device', 28),
              );
            }
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await getProbe(), 'live-after-backup');
      expect(await receipt.readAsBytes(), [9, 8, 7]);
      expect(
        await File(
          path.join(databaseDirectory.path, '.raw-restore-journal.json'),
        ).exists(),
        isFalse,
      );
    },
  );

  test(
    'uncertain physical rollback locks the workspace until restart recovery',
    () async {
      await setProbe('archived');
      final archive = File(path.join(root.path, 'rollback-gate.butlerly'));
      await backups.createBackup(
        archive,
        password: 'correct horse battery staple',
      );
      await database.database.update(
        'restore_probe',
        {'value': 'original-must-survive'},
        where: 'id = ?',
        whereArgs: ['original'],
      );
      final data = LocalDataManager(database, localEvidenceDirectory: evidence);
      final manager = LocalBackupManager(database, data);
      final journal = File(
        path.join(databaseDirectory.path, '.raw-restore-journal.json'),
      );
      String? validJournal;
      var failRecoveryCloseOnce = true;
      var connectionConfirmedClosed = false;
      final gateway = LocalWorkspaceDataGateway(
        manager,
        data,
        restoreDiagnosticStage: (stage) async {
          if (stage == 'recovery connection close' && failRecoveryCloseOnce) {
            failRecoveryCloseOnce = false;
            throw StateError('injected SQLite close failure');
          }
          if (stage == 'recovery connection closed') {
            connectionConfirmedClosed = true;
            expect(
              () => database.persistenceDatabase.connection,
              throwsA(isA<Exception>()),
            );
          }
          if (stage == 'replacement files activated') {
            validJournal = await journal.readAsString();
            await journal.writeAsString(
              '{invalid journal for injected recovery failure',
              flush: true,
            );
            throw StateError('force rollback while journal is corrupt');
          }
        },
      );
      await expectLater(
        gateway.restore(
          archive.path,
          mode: LocalRestoreMode.replace,
          password: 'correct horse battery staple',
          postActivationRefresh: () async {},
        ),
        throwsA(isA<RestoreRecoveryRequiredException>()),
      );
      expect(manager.recoveryState.isRecoveryRequired, isTrue);
      expect(await journal.exists(), isTrue);
      expect(
        () => database.persistenceDatabase.connection,
        throwsA(isA<Exception>()),
      );

      // A user-facing recovery retry can finish rollback after the transient
      // journal failure is corrected; it must not use the old restore engine.
      expect(validJournal, isNotNull);
      await journal.writeAsString(validJournal!, flush: true);
      await expectLater(
        gateway.recoverControlledState(postActivationRefresh: () async {}),
        throwsA(isA<StateError>()),
      );
      expect(manager.recoveryState.isRecoveryRequired, isTrue);
      expect(await journal.exists(), isTrue);
      expect(
        () => database.persistenceDatabase.connection,
        throwsA(isA<Exception>()),
      );
      await gateway.recoverControlledState(postActivationRefresh: () async {});
      expect(connectionConfirmedClosed, isTrue);
      expect(await getProbe(), 'original-must-survive');
      expect(manager.recoveryState.isRecoveryRequired, isFalse);
      expect(await journal.exists(), isFalse);

      // Simulate a fresh process to confirm recovery remained durable.
      await database.close();
      await database.initialize();
      expect(await getProbe(), 'original-must-survive');
    },
  );

  test('wrong password leaves live database and files untouched', () async {
    await setProbe('local');
    final archive = File(path.join(root.path, 'original.butlerly'));
    await backups.createBackup(
      archive,
      password: 'correct horse battery staple',
    );
    await expectLater(
      restores.restoreReplace(archive, password: 'wrong password'),
      throwsA(isA<Exception>()),
    );
    expect(await getProbe(), 'local');
  });

  test(
    'startup recovery restores previous SQLite after interrupted switch',
    () async {
      await setProbe('existing');
      final receipt = File(path.join(evidence.path, 'receipt.bin'));
      await receipt.writeAsBytes([3, 1, 4]);
      final currentDb = File(database.persistenceDatabase.path);
      await database.close();

      const id = '1700000000000000';
      final previous = File('${currentDb.path}.raw-restore-previous-$id');
      final previousEvidence = Directory(
        '${evidence.path}.raw-restore-previous-$id',
      );
      await currentDb.rename(previous.path);
      await evidence.rename(previousEvidence.path);
      await currentDb.writeAsBytes([0, 0, 0, 0], flush: true);
      await evidence.create();
      await File(path.join(evidence.path, 'receipt.bin')).writeAsBytes([99]);

      final journal = File(
        path.join(databaseDirectory.path, '.raw-restore-journal.json'),
      );
      await journal.writeAsString(
        jsonEncode({
          'format': 'butlerly-raw-restore',
          'operationId': id,
          'hadEvidence': true,
        }),
        flush: true,
      );
      await RawRestoreService.recoverInterruptedReplace(
        liveDatabase: currentDb,
        evidenceDirectory: evidence,
      );
      await database.initialize();
      expect(await getProbe(), 'existing');
      expect(await receipt.readAsBytes(), [3, 1, 4]);
      expect(await journal.exists(), isFalse);
    },
  );
}
