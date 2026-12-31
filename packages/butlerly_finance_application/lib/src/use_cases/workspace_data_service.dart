import '../dto/local_data_dto.dart';
import '../analysis/invalidation.dart';

/// Storage port. File handles, SQLite executors, and platform SDKs stay in the
/// adapter; presentation exchanges selected paths and immutable result values.
abstract interface class LocalDataGateway {
  bool get hasRecoverySafetyCopy;
  Future<BackupCreationResult> createPortableBackup(
    String destination, {
    required String password,
  });
  Future<void> recoverPortableBackupPublication(
    String destination, {
    bool Function()? authorize,
  });
  Future<TemporaryBackupCreationResult> createTemporaryBackup(
    String fileName, {
    required String password,
  });
  Future<void> discardTemporaryBackup(String filePath);
  Future<bool> isEncryptedBackup(String filePath);
  Future<BackupInspection> inspect(String filePath, {String? password});
  Future<LocalRestoreResult> restore(
    String filePath, {
    required LocalRestoreMode mode,
    String? password,
    required Future<void> Function() postActivationRefresh,
    bool Function()? authorize,
  });
  Future<LocalDataExportResult> exportAll({bool Function()? authorize});
  Future<void> eraseAll({bool Function()? authorize});
  Future<void> recoverControlledState({
    bool Function()? authorize,
    required Future<void> Function() postActivationRefresh,
  });
  Future<void> resetControlledRecovery({
    bool Function()? authorize,
    required Future<void> Function() postResetRefresh,
  });
}

final class WorkspaceActionInterrupted implements Exception {
  const WorkspaceActionInterrupted();
}

/// Application orchestration shared by normal privacy controls and recovery.
/// System-data refresh must complete inside the adapter's restore safety gate.
/// UI invalidation must wait until restore commits and closes its recovery gate.
final class WorkspaceDataService {
  const WorkspaceDataService(
    this.gateway, {
    required this.refreshSystemData,
    this.consistencyGate,
  });
  final LocalDataGateway gateway;
  final Future<void> Function() refreshSystemData;
  final AnalysisConsistencyGate? consistencyGate;

  bool get hasRecoverySafetyCopy => gateway.hasRecoverySafetyCopy;

  Future<BackupCreationResult> createPortableBackup(
    String destination, {
    required String password,
  }) => gateway.createPortableBackup(destination, password: password);
  Future<void> recoverPortableBackupPublication(
    String destination, {
    bool Function()? authorize,
  }) => gateway.recoverPortableBackupPublication(
    destination,
    authorize: authorize,
  );
  Future<TemporaryBackupCreationResult> createTemporaryBackup(
    String fileName, {
    required String password,
  }) => gateway.createTemporaryBackup(fileName, password: password);
  Future<void> discardTemporaryBackup(String filePath) =>
      gateway.discardTemporaryBackup(filePath);
  Future<bool> isEncryptedBackup(String filePath) =>
      gateway.isEncryptedBackup(filePath);
  Future<BackupInspection> inspect(String filePath, {String? password}) =>
      gateway.inspect(filePath, password: password);
  Future<LocalDataExportResult> exportAll({bool Function()? authorize}) =>
      gateway.exportAll(authorize: authorize);

  Future<void> _refresh(Future<void> Function()? refreshPresentation) async {
    await refreshSystemData();
    await refreshPresentation?.call();
  }

  Future<LocalRestoreResult> restore(
    String filePath, {
    required LocalRestoreMode mode,
    String? password,
    Future<void> Function()? refreshPresentation,
    bool Function()? authorize,
  }) => _runConsistently(() async {
    if (authorize?.call() == false) throw const WorkspaceActionInterrupted();
    final result = await gateway.restore(
      filePath,
      mode: mode,
      password: password,
      authorize: authorize,
      // Keep validation/reseeding inside the restore safety gate, but do not
      // invalidate mounted screens while activation/cleanup is still running.
      postActivationRefresh: () => _refresh(null),
    );
    try {
      await refreshPresentation?.call();
      return result;
    } catch (_) {
      // Persistence has already committed. The caller must not interpret a
      // presentation refresh failure as a failed backup restore.
      return LocalRestoreResult(
        mode: result.mode,
        restoredRows: result.restoredRows,
        keptNewerLocalRows: result.keptNewerLocalRows,
        restoredEvidence: result.restoredEvidence,
        presentationRefreshFailed: true,
      );
    }
  });

  Future<void> eraseAll({
    Future<void> Function()? refreshPresentation,
    bool Function()? authorize,
  }) => _runConsistently(() async {
    if (authorize?.call() == false) throw const WorkspaceActionInterrupted();
    await gateway.eraseAll(authorize: authorize);
    await _refresh(refreshPresentation);
  });

  Future<void> recoverControlledState({
    bool Function()? authorize,
    Future<void> Function()? refreshPresentation,
  }) => _runConsistently(
    () => gateway.recoverControlledState(
      authorize: authorize,
      postActivationRefresh: () => _refresh(refreshPresentation),
    ),
  );

  Future<void> resetControlledRecovery({
    bool Function()? authorize,
    Future<void> Function()? refreshPresentation,
  }) => _runConsistently(
    () => gateway.resetControlledRecovery(
      authorize: authorize,
      postResetRefresh: () => _refresh(refreshPresentation),
    ),
  );

  Future<T> _runConsistently<T>(Future<T> Function() operation) {
    final gate = consistencyGate;
    return gate == null ? operation() : gate.runExclusive(operation);
  }
}
