import 'dart:async';

import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/import/butlerly_csv_template.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';

typedef TransactionDraftValues = ({
  String amount,
  String currency,
  String description,
  String notes,
  DateTime date,
  bool dateChanged,
  TransactionDirection direction,
  String? merchantId,
  String? categoryId,
  String? subcategoryId,
  String? paymentSourceId,
  Set<String> tagIds,
  bool classificationOverridden,
  bool merchantExplicitlySelected,
});

typedef TransactionEditorDraft = ({
  TransactionDto? existing,
  TransactionDraftValues values,
  TransactionSaveHandoff? save,
});

/// Carries the outcome of one submitted write across editor recreation.
/// The recreated editor cannot invoke or replay the original command.
final class TransactionSaveHandoff {
  TransactionSaveHandoff(this.submitted);

  final TransactionDraftValues submitted;
  final _result = Completer<TransactionDto?>();

  Future<TransactionDto?> get result => _result.future;

  void settle(TransactionDto? saved) => _result.complete(saved);
}

typedef SelectedCsv = ({XFile file, ButlerlyCsvKind kind, String languageCode});
typedef SelectedBackup = ({String path, LocalRestoreMode mode});
typedef CsvSelectionRequest = ({Object identity, Duration startedAt});

/// Process-local data for recreating interrupted workflows. No widget,
/// confirmation callback, or write command survives in this object.
final class AppLockHandoffs extends ChangeNotifier {
  AppLockHandoffs(this.session);

  static const csvSelectionLifetime = Duration(minutes: 5);
  final AppLockSession session;

  TransactionEditorDraft? _draft;
  CsvSelectionRequest? _request;
  SelectedCsv? _selection;
  Timer? _expiry;
  bool _disposed = false;
  late final _backup = _FileSelection<SelectedBackup>(session);
  late final _recoveryExport = _FileSelection<String>(session);

  TransactionEditorDraft? get transactionDraft => _draft;

  void setTransactionDraft(TransactionEditorDraft? draft) {
    if (_disposed || _draft == draft) return;
    _draft = draft;
    notifyListeners();
  }

  CsvSelectionRequest? beginCsvSelection() {
    if (_disposed || !session.canShowWorkspace) return null;
    _clearCsvSelection();
    final now = session.elapsedTime;
    if (now == null) return null;
    final request = (identity: Object(), startedAt: now);
    _request = request;
    _expiry = Timer(csvSelectionLifetime, _clearCsvSelection);
    return request;
  }

  bool isCurrentCsvSelection(CsvSelectionRequest request) {
    final now = session.elapsedTime;
    return !_disposed &&
        _request == request &&
        now != null &&
        now >= request.startedAt &&
        now - request.startedAt < csvSelectionLifetime;
  }

  void holdCsvSelection(CsvSelectionRequest request, SelectedCsv selection) {
    if (!isCurrentCsvSelection(request)) return;
    _selection = selection;
    notifyListeners();
  }

  bool get hasCsvSelection {
    final request = _request;
    return _selection != null &&
        request != null &&
        isCurrentCsvSelection(request);
  }

  SelectedCsv? get csvSelection =>
      session.canShowWorkspace && hasCsvSelection ? _selection : null;

  bool takeCsvSelection(SelectedCsv expected) {
    if (csvSelection != expected) return false;
    _clearCsvSelection();
    return true;
  }

  void finishCsvSelection(CsvSelectionRequest request) {
    if (_request == request) _clearCsvSelection();
  }

  void _clearCsvSelection() {
    _expiry?.cancel();
    _request = null;
    final hadSelection = _selection != null;
    _selection = null;
    if (hadSelection && !_disposed) notifyListeners();
  }

  Object? beginBackupSelection() => _disposed ? null : _backup.begin();

  void finishBackupSelection(Object request, {SelectedBackup? selection}) {
    if (!_disposed && _backup.finish(request, selection)) notifyListeners();
  }

  SelectedBackup? get backupSelection => _backup.selection;
  SelectedBackup? takeBackupSelection() => _backup.take();

  Object? beginRecoveryExport() => _disposed ? null : _recoveryExport.begin();

  void finishRecoveryExport(Object request, {String? directory}) {
    if (!_disposed && _recoveryExport.finish(request, directory)) {
      notifyListeners();
    }
  }

  String? get recoveryExportDirectory => _recoveryExport.selection;
  String? takeRecoveryExportDirectory() => _recoveryExport.take();

  @override
  void dispose() {
    _disposed = true;
    _draft = null;
    _clearCsvSelection();
    _backup.clear();
    _recoveryExport.clear();
    super.dispose();
  }
}

/// Holds only a picker result across lock. Read-time elapsed checks also cover
/// a suspended app whose expiry timer has not fired yet.
final class _FileSelection<T extends Object> {
  _FileSelection(this.session);

  static const _lifetime = Duration(minutes: 5);
  final AppLockSession session;
  ({Object token, Duration startedAt})? _request;
  T? _value;
  Timer? _expiry;

  Object? begin() {
    if (!session.canShowWorkspace) return null;
    clear();
    final now = session.elapsedTime;
    if (now == null) return null;
    final token = Object();
    _request = (token: token, startedAt: now);
    _expiry = Timer(_lifetime, clear);
    return token;
  }

  bool get _isCurrent {
    final request = _request;
    final now = session.elapsedTime;
    return request != null &&
        now != null &&
        now >= request.startedAt &&
        now - request.startedAt < _lifetime;
  }

  bool finish(Object token, T? value) {
    if (_request?.token != token) return false;
    if (value == null || !_isCurrent) {
      clear();
      return false;
    }
    _value = value;
    return true;
  }

  T? get selection => session.canShowWorkspace && _isCurrent ? _value : null;

  T? take() {
    final value = selection;
    if (value != null) clear();
    return value;
  }

  void clear() {
    _expiry?.cancel();
    _request = null;
    _value = null;
  }
}
