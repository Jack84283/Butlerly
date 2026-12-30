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
});

typedef SelectedCsv = ({XFile file, ButlerlyCsvKind kind, String languageCode});
typedef CsvSelectionRequest = ({Object identity, Duration startedAt});

/// Process-local data for recreating interrupted workflows. No widget,
/// confirmation callback, or pending write survives in this object.
final class AppLockHandoffs extends ChangeNotifier {
  AppLockHandoffs(this.session);

  static const csvSelectionLifetime = Duration(minutes: 5);
  final AppLockSession session;

  TransactionEditorDraft? _draft;
  Object? _latestEditor;
  CsvSelectionRequest? _request;
  SelectedCsv? _selection;
  Timer? _expiry;
  bool _disposed = false;

  TransactionEditorDraft? get transactionDraft => _draft;

  Object registerTransactionEditor() => _latestEditor = Object();

  bool ownsTransactionEditor(Object? editor) =>
      !_disposed && _latestEditor == editor;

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

  @override
  void dispose() {
    _disposed = true;
    _draft = null;
    _latestEditor = null;
    _clearCsvSelection();
    super.dispose();
  }
}
