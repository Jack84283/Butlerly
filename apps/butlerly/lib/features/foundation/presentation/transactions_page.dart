import 'dart:async';

import 'package:butlerly/app/locale/locale_provider.dart';
import 'package:butlerly/app/session/app_lock_handoffs.dart';
import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/core/audio/butlerly_sound_feedback.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/evidence/local_evidence_store.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_desktop_panel_footer.dart';
import 'package:butlerly/design_system/components/butlerly_financial_input.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_payment_source_icon.dart';
import 'package:butlerly/design_system/components/butlerly_responsive_body.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_controls.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/desktop/presentation/desktop_transaction_detail_split_view.dart';
import 'package:butlerly/features/foundation/presentation/payment_source_display.dart';
import 'package:butlerly/features/foundation/presentation/transaction_change_notifier.dart';
import 'package:butlerly/features/foundation/presentation/transaction_count_label.dart';
import 'package:butlerly/features/foundation/presentation/transaction_date_label.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/features/foundation/presentation/transaction_record_list.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/finance_formatters.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({
    super.key,
    this.query = const ListTransactionsQuery(),
  });
  final ListTransactionsQuery query;

  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  late Future<_TransactionsData> _transactions;
  final TextEditingController _search = TextEditingController();
  String? _currency;
  TransactionDirection? _direction;
  TransactionStatus? _status;
  String? _categoryId;
  String? _paymentSourceId;
  bool? _needsReview;
  bool _includeUndated = false;
  late DateTime? _from;
  late DateTime? _to;
  late Future<TransactionMasterDataSnapshot> _filterMasterData;
  late Future<List<String>> _currencies;
  String? _loadedLanguageCode;
  int _loadGeneration = 0;
  bool _hasLoadedTransactions = false;
  bool _defaultPeriodResolved = false;
  String? _selectedTransactionId;

  FinanceServices? get _finance => services.isRegistered<FinanceServices>()
      ? services<FinanceServices>()
      : null;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    final hasAuthoritativeTransactionIds =
        widget.query.transactionIds?.isNotEmpty ?? false;
    _currency = widget.query.currency;
    _direction = widget.query.direction;
    _status = widget.query.status;
    _categoryId = widget.query.categoryId;
    _paymentSourceId = widget.query.paymentSourceId;
    _needsReview = widget.query.needsReview;
    _from = hasAuthoritativeTransactionIds
        ? null
        : widget.query.from ?? DateTime.utc(now.year, now.month - 3, 1);
    _to = hasAuthoritativeTransactionIds
        ? null
        : widget.query.to ?? DateTime.utc(now.year, now.month, now.day);
    _includeUndated = widget.query.includeUndated;
    _transactions = Future.value(const _TransactionsData([]));
    transactionChanges.addListener(_handleTransactionChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = Localizations.localeOf(context).languageCode;
    if (_loadedLanguageCode == languageCode) return;
    _loadedLanguageCode = languageCode;
    _filterMasterData = _loadFilterMasterData(languageCode);
    final generation = ++_loadGeneration;
    _transactions = _load(languageCode: languageCode).then((data) {
      if (generation == _loadGeneration) {
        _hasLoadedTransactions = true;
      }
      return data;
    });
    _currencies = _transactions.then((data) {
      final currencies = data.transactions
          .map((transaction) => transaction.currency)
          .toSet()
          .toList();
      currencies.sort();
      return currencies;
    });
  }

  @override
  void dispose() {
    transactionChanges.removeListener(_handleTransactionChange);
    _search.dispose();
    super.dispose();
  }

  void _handleTransactionChange() {
    if (mounted) _refresh();
  }

  Future<_TransactionsData> _load({String? languageCode}) async {
    final finance = _finance;
    if (finance == null) return const _TransactionsData([]);
    final activeLanguageCode =
        languageCode ??
        _loadedLanguageCode ??
        Localizations.localeOf(context).languageCode;
    await _ensureDefaultPeriod(finance);
    // Duplicate-group visibility may query active transactions to hide
    // archived history. Load it before the scoped list so the page's primary
    // query remains the final repository read and preserves its date bounds.
    final possibleDuplicateIds = await _possibleDuplicateIds(finance);
    final result = await finance.listTransactions(_repositoryQuery());
    final values = switch (result) {
      ApplicationSuccess<List<TransactionDto>>(:final value) => value,
      ApplicationFailure<List<TransactionDto>>() => throw StateError(
        'Transactions could not be loaded.',
      ),
    };
    return _TransactionsData(
      values,
      masterData: await TransactionMasterData.load(
        finance,
        languageCode: activeLanguageCode,
      ),
      paymentSourceNames: await _paymentSourceNames(finance),
      possibleDuplicateIds: possibleDuplicateIds,
    );
  }

  Future<void> _ensureDefaultPeriod(FinanceServices finance) async {
    if (_defaultPeriodResolved) return;
    _defaultPeriodResolved = true;
    if (widget.query.transactionIds?.isNotEmpty ?? false) return;
    if (widget.query.from != null || widget.query.to != null) return;

    final result = await finance.resolveHomePeriod(instant: DateTime.now());
    if (result case ApplicationSuccess<HomePeriodResolution>(:final value)) {
      final end = DateTime.parse(value.period.endDate);
      _from = DateTime.utc(end.year, end.month - 3, 1);
      _to = DateTime.utc(end.year, end.month, end.day);
    }
  }

  Future<TransactionMasterDataSnapshot> _loadFilterMasterData(
    String languageCode,
  ) async {
    final finance = _finance;
    if (finance == null) {
      return const TransactionMasterDataSnapshot(
        presentation: TransactionMasterData(),
        merchants: [],
        categories: [],
        tags: [],
        paymentSources: [],
      );
    }
    return TransactionMasterDataProvider(
      finance,
    ).load(languageCode: languageCode);
  }

  Future<Map<String, String>> _paymentSourceNames(
    FinanceServices finance,
  ) async {
    final result = await finance.listPaymentSources();
    return switch (result) {
      ApplicationSuccess<List<PaymentSource>>(:final value) => {
        for (final source in value)
          source.id.value: paymentSourceDisplayLabel(source),
      },
      _ => const {},
    };
  }

  Future<Set<String>> _possibleDuplicateIds(FinanceServices finance) async {
    final list = finance.listDuplicateCandidateGroups;
    if (list == null) return const {};
    final result = await list();
    return switch (result) {
      ApplicationSuccess<List<DuplicateCandidateGroup>>(:final value) => {
        for (final group in value.where((group) => group.isUnresolved))
          for (final id in group.transactionIds) id.value,
      },
      ApplicationFailure<List<DuplicateCandidateGroup>>() => const {},
    };
  }

  Future<void> _refresh() async {
    final generation = ++_loadGeneration;
    final reloaded = _load();
    if (!_hasLoadedTransactions) {
      final tracked = reloaded.then((data) {
        if (generation == _loadGeneration) {
          _hasLoadedTransactions = true;
        }
        return data;
      });
      setState(() {
        _transactions = tracked;
      });
      try {
        await tracked;
      } catch (_) {
        // FutureBuilder owns the initial-load error presentation.
      }
      return;
    }
    try {
      final data = await reloaded;
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _transactions = Future.value(data);
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
    }
  }

  ListTransactionsQuery _repositoryQuery() => ListTransactionsQuery(
    text: widget.query.text,
    transactionIds: widget.query.transactionIds,
    from: _from,
    to: _to,
    timeZoneId: widget.query.timeZoneId,
    categoryId: _categoryId,
    paymentSourceId: _paymentSourceId,
    currency: _currency,
    direction: _direction,
    status: _status,
    needsReview: _needsReview,
    uncategorized: widget.query.uncategorized,
    includeUndated: _includeUndated,
  );

  bool _matchesFilters(TransactionDto transaction, _TransactionsData data) {
    final query = _search.text.trim().toLowerCase();
    final date = _calendarDate(
      transactionCalendarDate(transaction, fallback: DateTime.utc(1970)),
    );
    final from = _from == null ? null : _calendarDate(_from!);
    final to = _to == null ? null : _calendarDate(_to!);
    final isTrulyUndated =
        (transaction.transactionDate == null ||
            transaction.transactionDate!.trim().isEmpty) &&
        transaction.occurredAt == null;
    if (!(_includeUndated && isTrulyUndated)) {
      if (from != null && date.isBefore(from)) return false;
      if (to != null && date.isAfter(to)) return false;
    }
    if (_currency != null && transaction.currency != _currency) return false;
    if (_direction != null && transaction.direction != _direction!.name) {
      return false;
    }
    if (_status != null && transaction.status != _status!.name) return false;
    if (_categoryId != null && transaction.categoryId != _categoryId) {
      return false;
    }
    if (_paymentSourceId != null &&
        transaction.paymentSourceId != _paymentSourceId) {
      return false;
    }
    if (_needsReview == true &&
        transaction.reviewState != TransactionReviewState.needsReview.name) {
      return false;
    }
    if (query.isEmpty) return true;

    final searchable = <String?>[
      transaction.description,
      transaction.rawCounterparty,
      transaction.amount,
      transaction.currency,
      transaction.transactionDate,
      data.masterData.merchantName(transaction.merchantId),
      data.masterData.categoryName(transaction.categoryId),
      data.masterData.subcategoryName(transaction.subcategoryId),
      data.masterData.paymentSourceName(transaction.paymentSourceId),
      data.paymentSourceNames[transaction.paymentSourceId],
      ...transaction.tagIds.map(data.masterData.tagName),
    ];
    return searchable.whereType<String>().any(
      (value) => value.toLowerCase().contains(query),
    );
  }

  DateTime _calendarDate(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  int get _activeFilterCount => [
    _currency,
    _direction,
    _status,
    _categoryId,
    _paymentSourceId,
    _needsReview,
    if (_includeUndated) true,
    _from,
    _to,
  ].where((value) => value != null).length;

  void _clearFilters() {
    setState(() {
      _currency = null;
      _direction = null;
      _status = null;
      _categoryId = null;
      _paymentSourceId = null;
      _needsReview = null;
      _includeUndated = false;
      _from = null;
      _to = null;
      _selectedTransactionId = null;
    });
    unawaited(_refresh());
  }

  Future<void> _openFilters() async {
    await showButlerlyBottomSheet<void>(
      context: context,
      builder: (sheetContext) => ButlerlyTransactionFilterSheet(
        value: ButlerlyTransactionFilterValue(
          currency: _currency,
          direction: _direction,
          status: _status,
          categoryId: _categoryId,
          paymentSourceId: _paymentSourceId,
          needsReview: _needsReview,
          includeUndated: _includeUndated,
          from: _from,
          to: _to,
        ),
        currencies: _currencies,
        masterData: _filterMasterData,
        formatDate: _transactionFilterDate,
        onApply: (value) {
          setState(() {
            _currency = value.currency;
            _direction = value.direction;
            _status = value.status;
            _categoryId = value.categoryId;
            _paymentSourceId = value.paymentSourceId;
            _needsReview = value.needsReview;
            _includeUndated = value.includeUndated;
            _from = value.from;
            _to = value.to;
            _selectedTransactionId = null;
          });
          unawaited(_refresh());
          Navigator.pop(sheetContext);
        },
        onClear: () {
          Navigator.pop(sheetContext);
          _clearFilters();
        },
        cancelLabel: context.l10n.text('cancel'),
        onCancel: () => Navigator.pop(sheetContext),
      ),
    );
  }

  Widget _transactionSearchControls(BuildContext context) =>
      ButlerlyTransactionSearchControls(
        controlsKey: const ValueKey('transactions-pinned-controls'),
        searchFieldKey: const ValueKey('transactions-search-field'),
        controller: _search,
        activeFilterCount: _activeFilterCount,
        onSearch: () => setState(() => _selectedTransactionId = null),
        onChanged: (_) => setState(() => _selectedTransactionId = null),
        onClear: () {
          _search.clear();
          setState(() => _selectedTransactionId = null);
        },
        onFilter: _openFilters,
      );

  Future<void> _openDetail(TransactionDto transaction) async {
    final finance = _finance;
    if (finance == null) return;
    if (effectiveButlerlyLayoutMode(
          context,
          MediaQuery.sizeOf(context).width,
        ) ==
        ButlerlyLayoutMode.wide) {
      setState(() => _selectedTransactionId = transaction.id);
      return;
    }
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            TransactionDetailPage(finance: finance, transaction: transaction),
      ),
    );
    if (changed == true) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_finance == null) {
      return ButlerlyEmptyState(
        icon: Icons.storage_outlined,
        title: context.l10n.text('loadTransactionsError'),
        message: context.l10n.text('dataPreserved'),
      );
    }
    return FutureBuilder<_TransactionsData>(
      future: _transactions,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const ButlerlyLoadingState();
        }
        if (snapshot.hasError) {
          return ButlerlyErrorState(
            title: context.l10n.text('loadTransactionsError'),
            message: context.l10n.text('tryAgain'),
            preserved: context.l10n.text('dataPreserved'),
            actionLabel: context.l10n.text('tryAgain'),
            onAction: _refresh,
          );
        }
        final data = snapshot.requireData;
        final values = data.transactions;
        final visible = values
            .where((value) => _matchesFilters(value, data))
            .toList(growable: false);
        final selectedTransaction = visible
            .where((value) => value.id == _selectedTransactionId)
            .firstOrNull;
        final desktop =
            effectiveButlerlyLayoutMode(
              context,
              MediaQuery.sizeOf(context).width,
            ) ==
            ButlerlyLayoutMode.wide;
        final resultsPage = ButlerlyPage(
          title: context.l10n.text('transactions'),
          onRefresh: _refresh,
          refreshKey: const ValueKey('transactions-pull-to-refresh'),
          pinnedSpacing: ButlerlyPinnedPageSpacing.tightHeader,
          fullWidth: desktop,
          pinnedHeaderExtent: ButlerlySize.searchPinnedHeaderHeight,
          pinnedHeader: _transactionSearchControls(context),
          children: [
            if (_activeFilterCount > 0 || _search.text.trim().isNotEmpty) ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 240;
                  return Row(
                    key: const ValueKey('transactions-active-filter-summary'),
                    children: [
                      if (!compact) ...[
                        Icon(
                          Icons.filter_alt_outlined,
                          size: 18,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: ButlerlySpacing.micro),
                      ],
                      Expanded(
                        child: Text(
                          context.l10n
                              .text('transactionsActiveFilterSummary')
                              .replaceAll('{count}', '$_activeFilterCount')
                              .replaceAll(
                                '{dates}',
                                _from != null || _to != null
                                    ? '${_from == null ? "…" : _transactionFilterDate(_from!)} – '
                                          '${_to == null ? "…" : _transactionFilterDate(_to!)}'
                                    : context.l10n.text('transactionsAllDates'),
                              ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      if (!compact)
                        TextButton(
                          onPressed: _openFilters,
                          child: Text(context.l10n.text('filters')),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: ButlerlySpacing.small),
            ],
            if (values.isEmpty)
              ButlerlyEmptyState(
                icon: Icons.receipt_long_outlined,
                title: context.l10n.text('noTransactions'),
                message: context.l10n.text('noTransactionsBody'),
                actionLabel: context.l10n.text('addData'),
                onAction: () => GoRouter.of(context).push('/add'),
              )
            else ...[
              if (visible.isEmpty)
                ButlerlyEmptyState(
                  icon: Icons.search_off_rounded,
                  title: context.l10n.text('noResults'),
                  message: context.l10n.text('noResultsBody'),
                  actionLabel: _search.text.trim().isNotEmpty
                      ? context.l10n.text('clearSearch')
                      : context.l10n.text('clearFilters'),
                  onAction: () {
                    if (_search.text.trim().isNotEmpty) {
                      _search.clear();
                      setState(() {});
                    } else {
                      _clearFilters();
                    }
                  },
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        TransactionCountText(count: visible.length),
                        const SizedBox(width: ButlerlySpacing.compact),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(
                              _transactionsTotalAmount(context, visible),
                              textAlign: TextAlign.end,
                              style:
                                  ButlerlyTypography.supportingFinancialValue(
                                    Theme.of(context).textTheme.bodySmall ??
                                        const TextStyle(),
                                  ).copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: ButlerlySpacing.compact),
                    TransactionRecordList(
                      transactions: visible,
                      masterData: data.masterData,
                      paymentSourceNames: data.paymentSourceNames,
                      groupByFinancialDate: true,
                      collapsibleMonthSections: true,
                      monthSectionsAsCards: true,
                      dashboardRowStyle: true,
                      desktopHomeInnerCardStyle: desktop,
                      desktopTableMode: desktop,
                      missingCategoryLabel: context.l10n.text('uncategorized'),
                      possibleDuplicateIds: data.possibleDuplicateIds,
                      possibleDuplicateLabel: context.l10n.text(
                        'possibleDuplicate',
                      ),
                      onPossibleDuplicateTap: () =>
                          GoRouter.of(context).push('/review?view=duplicates'),
                      onTap: _openDetail,
                      navigates: true,
                    ),
                  ],
                ),
            ],
            const SizedBox(height: ButlerlySpacing.structural),
          ],
        );
        return DesktopTransactionDetailSplitView(
          results: resultsPage,
          detail: desktop && selectedTransaction != null
              ? DesktopTransactionPanel(
                  key: ValueKey('desktop-panel-${selectedTransaction.id}'),
                  finance: _finance!,
                  transaction: selectedTransaction,
                  onChanged: _refresh,
                  onClose: (changed) {
                    setState(() => _selectedTransactionId = null);
                    if (changed) _refresh();
                  },
                )
              : null,
        );
      },
    );
  }
}

String _transactionFilterDate(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

String _transactionsTotalAmount(
  BuildContext context,
  List<TransactionDto> transactions,
) {
  final totals = <String, List<DecimalValue>>{};
  for (final transaction in transactions) {
    final currency = transaction.currency.trim().toUpperCase();
    if (currency.isEmpty) continue;
    final amount = DecimalValue.parse(
      transaction.amount.replaceFirst(RegExp(r'^[+-]'), ''),
    );
    totals.putIfAbsent(currency, () => []).add(amount);
  }

  final entries = totals.entries.toList(growable: false)
    ..sort((a, b) => a.key.compareTo(b.key));
  return entries
      .map(
        (entry) => localizedCompactMoney(
          context,
          DecimalValue.sum(entry.value).toString(),
          entry.key,
        ),
      )
      .join(' · ');
}

final class _TransactionsData {
  const _TransactionsData(
    this.transactions, {
    this.masterData = const TransactionMasterData(),
    this.paymentSourceNames = const {},
    this.possibleDuplicateIds = const {},
  });

  final List<TransactionDto> transactions;
  final TransactionMasterData masterData;
  final Map<String, String> paymentSourceNames;
  final Set<String> possibleDuplicateIds;
}

/// Shows the existing detail and editor screens in the same desktop panel.
class DesktopTransactionPanel extends StatefulWidget {
  const DesktopTransactionPanel({
    required this.finance,
    required this.transaction,
    required this.onClose,
    required this.onChanged,
    this.onEditingChanged,
    super.key,
  });

  final FinanceServices finance;
  final TransactionDto transaction;
  final ValueChanged<bool> onClose;
  final VoidCallback onChanged;

  /// Optional host notification to prevent changing a parent selection while
  /// the embedded transaction editor has an unsaved draft.
  final ValueChanged<bool>? onEditingChanged;

  @override
  State<DesktopTransactionPanel> createState() =>
      _DesktopTransactionPanelState();
}

class _DesktopTransactionPanelState extends State<DesktopTransactionPanel> {
  bool _editing = false;
  bool _changed = false;
  TransactionDto? _savedTransaction;

  @override
  void didUpdateWidget(covariant DesktopTransactionPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transaction.id != widget.transaction.id) {
      _editing = false;
      _changed = false;
      _savedTransaction = null;
    } else if (oldWidget.transaction.updatedAt !=
        widget.transaction.updatedAt) {
      _savedTransaction = widget.transaction;
    }
  }

  void _completeEdit(TransactionEditorResult result) {
    if (!mounted) return;
    widget.onEditingChanged?.call(false);
    switch (result) {
      case TransactionEditorSaved(:final transaction):
        setState(() {
          _savedTransaction = transaction;
          _changed = true;
          _editing = false;
        });
        widget.onChanged();
      case TransactionEditorUseExisting():
        setState(() {
          _editing = false;
          _changed = true;
        });
        widget.onChanged();
      case TransactionEditorCancelled():
        setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final transaction = _savedTransaction ?? widget.transaction;
    if (_editing) {
      return TransactionEditorPage(
        key: ValueKey('desktop-editor-${transaction.id}'),
        finance: widget.finance,
        existing: transaction,
        onComplete: _completeEdit,
      );
    }
    return TransactionDetailPage(
      key: ValueKey('desktop-detail-${transaction.id}'),
      finance: widget.finance,
      transaction: transaction,
      onEditRequested: () {
        setState(() => _editing = true);
        widget.onEditingChanged?.call(true);
      },
      onChanged: widget.onChanged,
      onClose: (changed) => widget.onClose(changed || _changed),
    );
  }
}

sealed class TransactionEditorResult {
  const TransactionEditorResult();
  const factory TransactionEditorResult.saved(TransactionDto transaction) =
      TransactionEditorSaved;
  const factory TransactionEditorResult.cancelled() =
      TransactionEditorCancelled;
  const factory TransactionEditorResult.useExisting(String transactionId) =
      TransactionEditorUseExisting;
}

final class TransactionEditorSaved extends TransactionEditorResult {
  const TransactionEditorSaved(this.transaction);
  final TransactionDto transaction;
}

final class TransactionEditorCancelled extends TransactionEditorResult {
  const TransactionEditorCancelled();
}

final class TransactionEditorUseExisting extends TransactionEditorResult {
  const TransactionEditorUseExisting(this.transactionId);
  final String transactionId;
}

class TransactionEditorPage extends StatefulWidget {
  const TransactionEditorPage({
    required this.finance,
    this.existing,
    this.draft,
    this.interruptedSave,
    this.onComplete,
    super.key,
  });

  final FinanceServices finance;
  final TransactionDto? existing;
  final TransactionDraftValues? draft;
  final TransactionSaveHandoff? interruptedSave;

  /// Completes editing in place when embedded in the desktop panel.
  final ValueChanged<TransactionEditorResult>? onComplete;

  @override
  State<TransactionEditorPage> createState() => _TransactionEditorPageState();
}

class _TransactionEditorPageState extends State<TransactionEditorPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _currency;
  late final TextEditingController _description;
  late final TextEditingController _notes;
  late DateTime _date;
  late TransactionDirection _direction;
  late String? _merchantId;
  late String? _categoryId;
  late String? _subcategoryId;
  late String? _paymentSourceId;
  late Set<String> _tagIds;
  late Future<_EditorMasterData> _masterData;
  String _loadedLanguageCode = 'en';
  bool _dateChanged = false;
  bool _saving = false;
  bool _committed = false;
  TransactionSaveHandoff? _pendingSave;
  TransactionDto? _savedBase;
  AppLockHandoffs? _handoffs;
  Object? _editorGeneration;
  StreamSubscription<void>? _lockChanges;
  late final TransactionDraftValues _initialValues;
  bool _classificationOverridden = false;
  bool _merchantExplicitlySelected = false;
  int _classificationRequest = 0;

  TransactionDto? get _existing => _savedBase ?? widget.existing;
  bool get _saveInProgress => _saving || _pendingSave != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _classificationOverridden = existing != null;
    _amount = TextEditingController(text: existing?.amount ?? '');
    _currency = TextEditingController(text: existing?.currency ?? 'USD');
    _description = TextEditingController(text: existing?.description ?? '');
    _notes = TextEditingController(text: existing?.notes ?? '');
    _date = existing == null
        ? DateTime.now()
        : transactionCalendarDate(existing, fallback: DateTime.now());
    _direction = TransactionDirection.values.byName(
      existing?.direction ?? TransactionDirection.expense.name,
    );
    _merchantId = existing?.merchantId;
    _categoryId = existing?.categoryId;
    _subcategoryId = existing?.subcategoryId;
    _paymentSourceId = existing?.paymentSourceId;
    _tagIds = {...?existing?.tagIds};
    if (widget.draft case final draft?) {
      _amount.text = draft.amount;
      _currency.text = draft.currency;
      _description.text = draft.description;
      _notes.text = draft.notes;
      _date = draft.date;
      _dateChanged = draft.dateChanged;
      _direction = draft.direction;
      _merchantId = draft.merchantId;
      _categoryId = draft.categoryId;
      _subcategoryId = draft.subcategoryId;
      _paymentSourceId = draft.paymentSourceId;
      _tagIds = {...draft.tagIds};
      _classificationOverridden = draft.classificationOverridden;
      _merchantExplicitlySelected = draft.merchantExplicitlySelected;
    }
    _initialValues = _draftValues();
    _pendingSave = widget.interruptedSave;
    _description.addListener(_handleDescriptionChanged);
    _masterData = _loadMasterData(_loadedLanguageCode);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final handoffs = AppLockWorkspace.handoffsOf(context);
    if (_handoffs != handoffs) {
      unawaited(_lockChanges?.cancel());
      _handoffs = handoffs;
      _editorGeneration = handoffs?.session.workspaceGeneration;
      _lockChanges = handoffs?.session.changes.listen((_) {
        if (_editorGeneration == handoffs.session.workspaceGeneration) return;
        unawaited(_lockChanges?.cancel());
        if (_committed) {
          if (widget.draft != null) handoffs.setTransactionDraft(null);
          return;
        }
        final values = _draftValues(baselineTags: _initialValues.tagIds);
        if (widget.draft != null ||
            values != _initialValues ||
            _pendingSave != null) {
          handoffs.setTransactionDraft((
            existing: _existing,
            values: values,
            save: _pendingSave,
          ));
        }
      });
      if (widget.interruptedSave case final save?) {
        unawaited(_restoreSaveResult(save));
      }
    }
    final languageCode = Localizations.localeOf(context).languageCode;
    if (languageCode != _loadedLanguageCode) {
      _loadedLanguageCode = languageCode;
      _masterData = _loadMasterData(languageCode);
    }
  }

  TransactionDraftValues _draftValues({Set<String>? baselineTags}) => (
    amount: _amount.text,
    currency: _currency.text,
    description: _description.text,
    notes: _notes.text,
    date: _date,
    dateChanged: _dateChanged,
    direction: _direction,
    merchantId: _merchantId,
    categoryId: _categoryId,
    subcategoryId: _subcategoryId,
    paymentSourceId: _paymentSourceId,
    tagIds: baselineTags != null && setEquals(baselineTags, _tagIds)
        ? baselineTags
        : Set.unmodifiable(_tagIds),
    classificationOverridden: _classificationOverridden,
    merchantExplicitlySelected: _merchantExplicitlySelected,
  );

  bool get _canAct {
    final session = _handoffs?.session;
    return mounted &&
        (session == null ||
            (session.canShowWorkspace &&
                _editorGeneration == session.workspaceGeneration));
  }

  Future<void> _restoreSaveResult(TransactionSaveHandoff save) async {
    final saved = await save.result;
    final handoffs = _handoffs!;
    if (!await handoffs.session.waitForWorkspace(_editorGeneration!) ||
        !mounted ||
        !_canAct) {
      return;
    }
    setState(() => _pendingSave = null);
    if (saved == null) {
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
      return;
    }
    if (_keepEditsAfterSave(save.submitted, saved)) return;
    _committed = true;
    _complete(TransactionEditorResult.saved(saved));
  }

  bool _keepEditsAfterSave(
    TransactionDraftValues submitted,
    TransactionDto saved,
  ) {
    if (_draftValues(baselineTags: submitted.tagIds) == submitted) return false;
    setState(() {
      _savedBase = saved;
      _classificationOverridden = true;
      // Carry forward classifications applied by the completed write unless
      // the user changed that control after submitting it.
      if (_merchantId == submitted.merchantId) _merchantId = saved.merchantId;
      if (_categoryId == submitted.categoryId &&
          _subcategoryId == submitted.subcategoryId) {
        _categoryId = saved.categoryId;
        _subcategoryId = saved.subcategoryId;
      }
      if (_paymentSourceId == submitted.paymentSourceId) {
        _paymentSourceId = saved.paymentSourceId;
      }
      if (setEquals(_tagIds, submitted.tagIds)) _tagIds = saved.tagIds.toSet();
    });
    return true;
  }

  Future<_EditorMasterData> _loadMasterData(String languageCode) async {
    final snapshot = await TransactionMasterDataProvider(
      widget.finance,
    ).load(languageCode: languageCode);
    final data = _EditorMasterData.fromSnapshot(snapshot);
    _normalizeClassification(data);
    return data;
  }

  void _normalizeClassification(_EditorMasterData data) {
    if (_existing == null) return;

    if (_subcategoryId == null) {
      if (_categoryId == null) return;
      final category = data.categories
          .where((value) => value.id.value == _categoryId)
          .firstOrNull;
      final parentId = category?.parentId?.value;
      if (parentId == null) return;
      _subcategoryId = _categoryId;
      _categoryId = parentId;
      return;
    }

    final subcategory = data.categories
        .where((value) => value.id.value == _subcategoryId)
        .firstOrNull;
    if (subcategory == null) return;

    final parentId = subcategory.parentId?.value;
    if (parentId == null) {
      _subcategoryId = null;
      return;
    }
    if (_categoryId == null) {
      _categoryId = parentId;
      return;
    }
    if (parentId != _categoryId) {
      _subcategoryId = null;
    }
  }

  @override
  void dispose() {
    unawaited(_lockChanges?.cancel());
    _amount.dispose();
    _currency.dispose();
    _description.removeListener(_handleDescriptionChanged);
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _handleDescriptionChanged() {
    if (_classificationOverridden) return;
    unawaited(_refreshClassification());
  }

  Future<void> _refreshClassification() async {
    final request = ++_classificationRequest;
    final result = await widget.finance.proposeTransactionClassification(
      merchantId: !_merchantExplicitlySelected || _merchantId == null
          ? null
          : MerchantId(_merchantId!),
      paymentSourceId: _paymentSourceId == null
          ? null
          : PaymentSourceId(_paymentSourceId!),
      description: _description.text.trim(),
      excludeTransactionId: _existing == null
          ? null
          : TransactionId(_existing!.id),
    );
    if (!mounted ||
        request != _classificationRequest ||
        _classificationOverridden) {
      return;
    }
    if (result case ApplicationSuccess<ClassificationProposal>(
      value: final proposal,
    )) {
      setState(() {
        if (!_merchantExplicitlySelected) {
          _merchantId = proposal.merchantId?.value;
        }
        _categoryId = proposal.categoryId?.value;
        _subcategoryId = proposal.subcategoryId?.value;
      });
    }
  }

  Future<void> _selectMerchant(String? value) async {
    setState(() {
      _merchantExplicitlySelected = true;
      _merchantId = value;
    });
    if (!_classificationOverridden) await _refreshClassification();
  }

  void _complete(TransactionEditorResult result) {
    if (!_canAct) return;
    if (widget.onComplete case final onComplete?) {
      onComplete(result);
    } else {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _save() async {
    if (!_canAct || _saveInProgress || !_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _saving = true);
    try {
      await _saveValidated();
    } finally {
      if (mounted &&
          (_handoffs == null ||
              _editorGeneration == _handoffs!.session.workspaceGeneration)) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _saveValidated() async {
    final submitted = _draftValues();
    final money = Money(
      amount: DecimalValue.parse(_amount.text.trim()),
      currency: CurrencyCode(_currency.text.trim()),
    );
    final existing = _existing;
    if (existing != null && (widget.draft != null || _savedBase != null)) {
      final latest = await widget.finance.getTransaction(existing.id);
      if (!mounted || !_canAct) return;
      if (latest is! ApplicationSuccess<TransactionDto> ||
          latest.value.updatedAt != existing.updatedAt) {
        ButlerlyToast.transientError(
          context,
          context.l10n.text('appLockDraftTransactionChanged'),
        );
        return;
      }
    }
    final description = _description.text.trim().isEmpty
        ? null
        : _description.text.trim();
    final notes = _notes.text.trim().isEmpty ? null : _notes.text.trim();
    final transactionDate = _shortDate(_date);
    final timingUnchanged =
        existing != null && (!_dateChanged || existing.occurredAt == _date);
    if (existing != null &&
        Money(
              amount: DecimalValue.parse(existing.amount),
              currency: CurrencyCode(existing.currency),
            ) ==
            money &&
        existing.direction == _direction.name &&
        existing.transactionDate == transactionDate &&
        timingUnchanged &&
        existing.description == description &&
        existing.notes == notes &&
        existing.merchantId == _merchantId &&
        existing.categoryId == _categoryId &&
        existing.subcategoryId == _subcategoryId &&
        existing.paymentSourceId == _paymentSourceId &&
        existing.tagIds.length == _tagIds.length &&
        _tagIds.containsAll(existing.tagIds)) {
      _complete(const TransactionEditorResult.cancelled());
      return;
    }
    final proposed = TransactionDto(
      id: existing?.id ?? '__proposed__',
      amount: money.amount.toString(),
      currency: money.currency.value,
      direction: _direction.name,
      status: TransactionStatus.active.name,
      reviewState: TransactionReviewState.clear.name,
      transactionDate: transactionDate,
      createdAt: existing?.createdAt ?? DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      description: description,
      paymentSourceId: _paymentSourceId,
      merchantId: _merchantId,
      categoryId: _categoryId,
      subcategoryId: _subcategoryId,
      tagIds: _tagIds.toList(growable: false),
    );
    final duplicate = await widget.finance.duplicateTransactionChecker.call(
      DuplicateTransactionCheckCommand(
        transactionDate: proposed.transactionDate!,
        amount: proposed.amount,
        currency: proposed.currency,
        direction: _direction,
        excludeTransactionId: existing?.id,
        paymentSourceId: _paymentSourceId,
        merchantId: _merchantId,
      ),
    );
    if (!_canAct) return;
    if (duplicate case ApplicationSuccess<DuplicateTransactionCheckResult>(
      value: final check,
    ) when check.requiresConfirmation) {
      final editorData = await _masterData;
      if (!mounted || !_canAct) return;
      final decision =
          await showButlerlyBottomSheet<ButlerlyDuplicateConfirmationResult>(
            context: context,
            builder: (dialogContext) =>
                ButlerlyDuplicateTransactionConfirmation(
                  proposed: proposed,
                  candidates: check.candidates,
                  paymentSourceLabels: {
                    for (final source in editorData.paymentSources)
                      source.id.value: paymentSourceDisplayLabel(source),
                  },
                  onDecision: (value) => Navigator.pop(dialogContext, value),
                ),
          );
      if (!_canAct || decision == null) {
        return;
      }
      if (decision.decision == ButlerlyDuplicateDecision.useExisting) {
        final selectedId = decision.selectedTransactionId;
        if (selectedId != null) {
          _complete(TransactionEditorResult.useExisting(selectedId));
        }
        return;
      }
      if (decision.decision == ButlerlyDuplicateDecision.cancel) return;
    }
    if (_draftValues(baselineTags: submitted.tagIds) != submitted) return;
    final save = _handoffs == null ? null : TransactionSaveHandoff(submitted);
    _pendingSave = save;
    final timing =
        existing != null && !_dateChanged && existing.occurredAt != null
        ? KnownTransactionTime(existing.occurredAt!)
        : KnownTransactionTime(_date);
    ApplicationResult<TransactionDto>? result;
    try {
      result = existing == null
          ? await widget.finance.createTransaction(
              CreateTransactionCommand(
                id: 'transaction-${DateTime.now().microsecondsSinceEpoch}',
                provenanceId: 'manual-${DateTime.now().microsecondsSinceEpoch}',
                timing: timing,
                money: money,
                direction: _direction,
                transactionDate: transactionDate,
                description: description,
                notes: notes,
                merchantId: _merchantId,
                categoryId: _categoryId,
                subcategoryId: _subcategoryId,
                paymentSourceId: _paymentSourceId,
                tagIds: _tagIds.toList(growable: false),
              ),
            )
          : await widget.finance.updateTransaction(
              UpdateTransactionCommand(
                id: existing.id,
                timing: timing,
                money: money,
                direction: _direction,
                transactionDate: transactionDate,
                description: description,
                notes: notes,
                merchantId: _merchantId,
                categoryId: _categoryId,
                subcategoryId: _subcategoryId,
                paymentSourceId: _paymentSourceId,
                tagIds: _tagIds.toList(growable: false),
                replaceMerchant: true,
                replaceCategory: true,
                replacePaymentSource: true,
                replaceTags: true,
              ),
            );
    } finally {
      save?.settle(
        result is ApplicationSuccess<TransactionDto> ? result.value : null,
      );
      if (result == null && _canAct) _pendingSave = null;
    }
    if (result is ApplicationSuccess<TransactionDto>) {
      notifyTransactionChanged();
    }
    final handoffs = _handoffs;
    if (handoffs != null &&
        !await handoffs.session.waitForWorkspace(_editorGeneration!)) {
      return;
    }
    if (!_canAct || !mounted) return;
    _pendingSave = null;
    if (result is ApplicationFailure<TransactionDto>) {
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
      return;
    }
    if (result case ApplicationSuccess<TransactionDto>(value: final saved)) {
      if (save != null && _keepEditsAfterSave(submitted, saved)) return;
      _committed = true;
      final messenger = ScaffoldMessenger.of(context);
      final successMessage = context.l10n.text(
        existing == null
            ? 'transactionCreatedSuccess'
            : 'transactionUpdatedSuccess',
      );
      // Standalone editor tests and embedded hosts may not install a
      // ProviderScope. Treat feedback as optional, never a save dependency.
      // Do not play feedback until an enabled preference has actually loaded.
      // A missing ProviderScope, pending load, or read failure must be silent.
      var soundEnabled = false;
      try {
        soundEnabled =
            ProviderScope.containerOf(
              context,
              listen: false,
            ).read(userPreferenceProvider).value?.transactionSaveSoundEnabled ??
            false;
      } catch (_) {
        // The transaction has already been saved successfully.
      }
      if (soundEnabled) {
        // Feedback is noncritical and never changes the committed result.
        unawaited(
          existing == null
              ? ButlerlySoundFeedback.playCreated()
              : ButlerlySoundFeedback.playUpdated(),
        );
      }
      _complete(TransactionEditorResult.saved(saved));
      ButlerlyToast.successOnNextFrame(messenger, successMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktopWide =
        _existing == null &&
        widget.onComplete == null &&
        effectiveButlerlyLayoutMode(
              context,
              MediaQuery.sizeOf(context).width,
            ) ==
            ButlerlyLayoutMode.wide;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: ButlerlySize.pageToolbarHeight,
        leading: widget.onComplete == null
            ? ModalRoute.of(context)?.impliesAppBarDismissal == true
                  ? ButlerlyTransparentIconButton(
                      icon: Icons.arrow_back_ios_new,
                      iconSize: ButlerlySize.formFieldIconSize,
                      semanticLabel: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      onPressed: () => Navigator.maybePop(context),
                    )
                  : null
            : ButlerlyPanelCloseButton(
                buttonKey: const ValueKey('transaction-editor-cancel-panel'),
                onPressed: _saveInProgress
                    ? null
                    : () =>
                          _complete(const TransactionEditorResult.cancelled()),
              ),
        title: Text(
          _existing == null
              ? context.l10n.text('addTransaction')
              : context.l10n.text('editTransaction'),
        ),
        actions: const [ButlerlyContextHelpButton(articleId: 'ch-5')],
      ),
      // The embedded desktop editor lives inside a retained split view.
      // Reserve its save action in Scaffold chrome rather than allowing the
      // nested body/IndexedStack viewport to clip or intercept the footer.
      bottomNavigationBar: widget.onComplete == null
          ? null
          : FutureBuilder<_EditorMasterData>(
              future: _masterData,
              builder: (context, snapshot) => ButlerlyDesktopPanelFooter(
                child: _buildSaveAction(
                  context,
                  desktopWide: false,
                  enabled: snapshot.hasData,
                  embeddedPanel: true,
                ),
              ),
            ),
      body: ButlerlyResponsiveBody(
        fullWidth: desktopWide,
        contentKey: const ValueKey('transaction-editor-content'),
        child: FutureBuilder<_EditorMasterData>(
          future: _masterData,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const ButlerlyLoadingState();
            }
            if (snapshot.hasError) {
              return ButlerlyErrorState(
                title: context.l10n.text('loadTransactionsError'),
                message: context.l10n.text('tryAgain'),
                preserved: context.l10n.text('dataPreserved'),
                actionLabel: context.l10n.text('tryAgain'),
                onAction: () => setState(() {
                  _masterData = _loadMasterData(_loadedLanguageCode);
                }),
              );
            }
            final data = snapshot.requireData;
            final selectedCategory = data.categories
                .where((value) => value.id.value == _categoryId)
                .firstOrNull;
            final selectedParentId =
                selectedCategory?.parentId?.value ??
                (selectedCategory != null && selectedCategory.parentId == null
                    ? selectedCategory.id.value
                    : null);
            final fieldSpacing = desktopWide
                ? ButlerlySpacing.small
                : ButlerlySpacing.standard;
            final financialCard = ButlerlyCard(
              key: const ValueKey('transaction-editor-financial-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TransactionCardHeader(
                    icon: Icons.payments_outlined,
                    title: context.l10n.text('amount'),
                  ),
                  const SizedBox(height: ButlerlySpacing.standard),
                  ButlerlyMoneyField(
                    amountField: ButlerlyAmountField(
                      fieldKey: const ValueKey('transaction-amount-field'),
                      controller: _amount,
                      style: Theme.of(context).textTheme.headlineMedium,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('amount'),
                        prefixIcon: const Icon(Icons.payments_outlined),
                      ),
                      validator: (value) {
                        try {
                          DecimalValue.parse(value?.trim() ?? '');
                          return null;
                        } on DomainValidationException {
                          return context.l10n.text('invalidAmount');
                        }
                      },
                    ),
                    currencyField: ButlerlyCurrencyField(
                      fieldKey: const ValueKey('transaction-currency-field'),
                      controller: _currency,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('currency'),
                      ),
                      validator: (value) {
                        try {
                          CurrencyCode(value?.trim() ?? '');
                          return null;
                        } on DomainValidationException {
                          return context.l10n.text('invalidCurrency');
                        }
                      },
                    ),
                  ),
                  SizedBox(height: fieldSpacing),
                  ButlerlyDirectionSelector(
                    value: _direction,
                    expenseLabel: context.l10n.text('expense'),
                    incomeLabel: context.l10n.text('income'),
                    onChanged: (value) => setState(() => _direction = value),
                  ),
                ],
              ),
            );

            final organizationCard = ButlerlyCard(
              key: const ValueKey('transaction-editor-organization-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TransactionCardHeader(
                    icon: Icons.receipt_long_outlined,
                    title: context.l10n.text('transactionDetail'),
                  ),
                  const SizedBox(height: ButlerlySpacing.standard),
                  ButlerlyMerchantSelector(
                    key: const ValueKey('transaction-merchant-selector'),
                    label: context.l10n.text('merchant'),
                    clearLabel: context.l10n.text('clear'),
                    merchants: data.merchants,
                    value: _merchantId,
                    onChanged: _selectMerchant,
                    onCreate: () => _createMerchant(data),
                    createTooltip: context.l10n.text('merchant'),
                  ),
                  SizedBox(height: fieldSpacing),
                  ButlerlyCategorySelector(
                    key: const ValueKey('transaction-category-selector'),
                    label: context.l10n.text('category'),
                    clearLabel: context.l10n.text('clear'),
                    categories: data.categories,
                    masterData: TransactionMasterData(
                      categoryNames: data.categoryLabels,
                      tagNames: data.tagLabels,
                    ),
                    value: selectedParentId,
                    onChanged: (value) => setState(() {
                      _classificationOverridden = true;
                      _categoryId = value;
                      _subcategoryId = null;
                    }),
                  ),
                  SizedBox(height: fieldSpacing),
                  ButlerlySubcategorySelector(
                    key: const ValueKey('transaction-subcategory-selector'),
                    label: context.l10n.text('subcategory'),
                    clearLabel: context.l10n.text('clear'),
                    categories: data.categories,
                    masterData: TransactionMasterData(
                      categoryNames: data.categoryLabels,
                      tagNames: data.tagLabels,
                    ),
                    parentId: selectedParentId,
                    value: _subcategoryId,
                    onChanged: (value) => setState(() {
                      _classificationOverridden = true;
                      _subcategoryId = value;
                      _categoryId = selectedParentId;
                    }),
                  ),
                  SizedBox(height: fieldSpacing),
                  ButlerlyPaymentSourceSelector(
                    key: const ValueKey('transaction-payment-source-selector'),
                    label: context.l10n.text('paymentSource'),
                    clearLabel: context.l10n.text('clear'),
                    sources: data.paymentSources,
                    value: _paymentSourceId,
                    onChanged: (value) {
                      setState(() => _paymentSourceId = value);
                      if (!_classificationOverridden) {
                        unawaited(_refreshClassification());
                      }
                    },
                  ),
                ],
              ),
            );

            final dateCard = ButlerlyCard(
              key: const ValueKey('transaction-editor-date-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TransactionCardHeader(
                    icon: Icons.calendar_month_outlined,
                    title: context.l10n.text('date'),
                  ),
                  const SizedBox(height: ButlerlySpacing.compact),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      MaterialLocalizations.of(context).formatFullDate(_date),
                      textAlign: TextAlign.start,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          color: _transactionCardIconColor(context),
                        ),
                      ],
                    ),
                    onTap: () async {
                      final selected = await showButlerlyDatePicker(
                        context: context,
                        title: context.l10n.text('date'),
                        cancelLabel: context.l10n.text('cancel'),
                        doneLabel: context.l10n.text('done'),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        initialDate: _date,
                      );
                      if (selected != null) {
                        setState(() {
                          _date = selected;
                          _dateChanged = true;
                        });
                      }
                    },
                  ),
                ],
              ),
            );

            final notesCard = ButlerlyCard(
              key: const ValueKey('transaction-editor-description-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TransactionCardHeader(
                    icon: Icons.notes_rounded,
                    title: context.l10n.text('notes'),
                  ),
                  const SizedBox(height: ButlerlySpacing.standard),
                  TextFormField(
                    inputFormatters: AppLockWorkspace.textInputFormatters(
                      context,
                    ),
                    key: const ValueKey('transaction-description-field'),
                    controller: _description,
                    decoration: InputDecoration(
                      labelText: context.l10n.text('descriptionOptional'),
                      prefixIcon: const Icon(Icons.notes_rounded),
                    ),
                    maxLines: 2,
                  ),
                  SizedBox(height: fieldSpacing),
                  TextFormField(
                    inputFormatters: AppLockWorkspace.textInputFormatters(
                      context,
                    ),
                    key: const ValueKey('transaction-notes-field'),
                    controller: _notes,
                    decoration: InputDecoration(
                      labelText: context.l10n.text('notesOptional'),
                      prefixIcon: const Icon(Icons.sticky_note_2_outlined),
                    ),
                    maxLines: 3,
                  ),
                  SizedBox(height: fieldSpacing),
                  Text(
                    context.l10n.text('tags'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  ButlerlyTagPicker(
                    searchLabel: context.l10n.text('searchTags'),
                    createLabel: context.l10n.text('addTag'),
                    tags: data.tags,
                    masterData: TransactionMasterData(
                      categoryNames: data.categoryLabels,
                      tagNames: data.tagLabels,
                    ),
                    selected: _tagIds,
                    onChanged: (value) => setState(() => _tagIds = value),
                    onCreate: () => _createTag(data),
                  ),
                ],
              ),
            );
            return Form(
              key: _formKey,
              child: Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final twoColumns =
                            desktopWide &&
                            constraints.maxWidth >= 760 &&
                            !ButlerlyTypography.largeText(context);
                        const gap = SizedBox(height: ButlerlySpacing.cardGap);
                        return ListView(
                          key: const ValueKey('transaction-editor-list'),
                          // Keep the final field clear of the persistent action.
                          padding: const EdgeInsets.fromLTRB(
                            ButlerlySpacing.pagePadding,
                            ButlerlySpacing.compact,
                            ButlerlySpacing.pagePadding,
                            ButlerlySpacing.bottomActionSpacing,
                          ),
                          children: [
                            if (twoColumns)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      children: [
                                        financialCard,
                                        gap,
                                        organizationCard,
                                      ],
                                    ),
                                  ),
                                  const SizedBox(
                                    width: ButlerlySpacing.cardGap,
                                  ),
                                  Expanded(
                                    child: Column(
                                      children: [dateCard, gap, notesCard],
                                    ),
                                  ),
                                ],
                              )
                            else ...[
                              financialCard,
                              gap,
                              organizationCard,
                              gap,
                              dateCard,
                              gap,
                              notesCard,
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                  if (widget.onComplete == null)
                    _buildSaveAction(context, desktopWide: desktopWide),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSaveAction(
    BuildContext context, {
    required bool desktopWide,
    bool enabled = true,
    bool embeddedPanel = false,
  }) {
    final saveButton = FilledButton(
      key: const ValueKey('transaction-save-locally'),
      onPressed: _saveInProgress || !enabled ? null : _save,
      child: Text(
        _saveInProgress
            ? context.l10n.text('saving')
            : context.l10n.text('saveLocally'),
      ),
    );
    if (embeddedPanel) {
      return Align(
        alignment: Alignment.centerRight,
        heightFactor: 1,
        child: saveButton,
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ButlerlySpacing.pagePadding,
          0,
          ButlerlySpacing.pagePadding,
          ButlerlySpacing.standard,
        ),
        child: Align(
          alignment: desktopWide ? Alignment.centerRight : Alignment.center,
          heightFactor: 1,
          child: SizedBox(
            width: desktopWide ? 240 : double.infinity,
            child: saveButton,
          ),
        ),
      ),
    );
  }

  Future<void> _createMerchant(_EditorMasterData data) async {
    final name = await _prompt(context, 'New merchant');
    if (name == null || !_canAct) return;
    final existing = data.merchants
        .where(
          (merchant) =>
              merchant.status == MerchantStatus.active &&
              merchant.name.trim().toLowerCase() == name.trim().toLowerCase(),
        )
        .firstOrNull;
    if (existing != null) {
      setState(() {
        _merchantExplicitlySelected = true;
        _merchantId = existing.id.value;
      });
      return;
    }
    final value = Merchant(
      id: MerchantId('merchant-${DateTime.now().microsecondsSinceEpoch}'),
      name: name,
      rawName: name,
    );
    try {
      final result = await widget.finance.saveMerchant(value);
      if (!mounted) return;
      if (result is ApplicationSuccess<Merchant>) {
        setState(() {
          _merchantExplicitlySelected = true;
          _merchantId = value.id.value;
          _masterData = _loadMasterData(_loadedLanguageCode);
        });
      } else {
        _showMasterDataError();
      }
    } catch (_) {
      if (mounted) _showMasterDataError();
    }
  }

  Future<void> _createTag(_EditorMasterData data) async {
    final name = await _prompt(context, 'New tag');
    if (name == null || !_canAct) return;
    final value = Tag(
      id: TagId('tag-${DateTime.now().microsecondsSinceEpoch}'),
      name: name,
    );
    try {
      final result = await widget.finance.saveTag(value);
      if (!mounted) return;
      if (result is ApplicationSuccess<Tag>) {
        setState(() {
          _tagIds.add(value.id.value);
          _masterData = _loadMasterData(_loadedLanguageCode);
        });
      } else {
        _showMasterDataError();
      }
    } catch (_) {
      if (mounted) _showMasterDataError();
    }
  }

  void _showMasterDataError() {
    ButlerlyToast.transientError(context, context.l10n.text('tagSaveFailed'));
  }
}

Color _transactionCardIconColor(BuildContext context) =>
    Theme.of(context).colorScheme.primary;

class _TransactionCardHeader extends StatelessWidget {
  const _TransactionCardHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 22, color: _transactionCardIconColor(context)),
      const SizedBox(width: ButlerlySpacing.compact),
      Expanded(
        child: Text(
          title,
          style: ButlerlyTypography.cardTitle(
            Theme.of(context).textTheme.titleMedium ?? const TextStyle(),
          ),
        ),
      ),
    ],
  );
}

class _EditorMasterData {
  const _EditorMasterData({
    required this.merchants,
    required this.categories,
    required this.tags,
    required this.paymentSources,
    required this.categoryLabels,
    required this.tagLabels,
  });

  factory _EditorMasterData.fromSnapshot(
    TransactionMasterDataSnapshot snapshot,
  ) => _EditorMasterData(
    merchants: snapshot.merchants,
    categories: snapshot.categories,
    tags: snapshot.tags,
    paymentSources: snapshot.paymentSources,
    categoryLabels: snapshot.presentation.categoryNames,
    tagLabels: snapshot.presentation.tagNames,
  );

  final List<Merchant> merchants;
  final List<Category> categories;
  final List<Tag> tags;
  final List<PaymentSource> paymentSources;
  final Map<String, String> categoryLabels;
  final Map<String, String> tagLabels;
}

Future<String?> _prompt(BuildContext context, String title) async {
  final value = await showButlerlyBottomSheet<String>(
    context: context,
    builder: (context) => _PromptSheet(title: title),
  );
  return value?.trim().isEmpty == true ? null : value?.trim();
}

class _PromptSheet extends StatefulWidget {
  const _PromptSheet({required this.title});

  final String title;

  @override
  State<_PromptSheet> createState() => _PromptSheetState();
}

class _PromptSheetState extends State<_PromptSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ButlerlySheet(
    title: Text(widget.title),
    content: TextField(
      inputFormatters: AppLockWorkspace.textInputFormatters(context),
      controller: _controller,
      autofocus: true,
    ),
    actions: [
      ButlerlyCancelButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.text('cancel')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: Text(context.l10n.text('save')),
      ),
    ],
  );
}

class TransactionDetailPage extends StatefulWidget {
  const TransactionDetailPage({
    required this.finance,
    required this.transaction,
    this.onClose,
    this.onChanged,
    this.onEditRequested,
    super.key,
  });

  final FinanceServices finance;
  final TransactionDto transaction;
  final VoidCallback? onEditRequested;

  /// When supplied, embed the existing detail page in a desktop side panel
  /// instead of popping the primary navigation route.
  final ValueChanged<bool>? onClose;
  final VoidCallback? onChanged;

  @override
  State<TransactionDetailPage> createState() => _TransactionDetailPageState();
}

class _TransactionDetailPageState extends State<TransactionDetailPage> {
  late TransactionDto transaction;
  bool _changed = false;

  FinanceServices get finance => widget.finance;

  @override
  void initState() {
    super.initState();
    transaction = widget.transaction;
  }

  @override
  void didUpdateWidget(covariant TransactionDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transaction.id != widget.transaction.id ||
        oldWidget.transaction.updatedAt != widget.transaction.updatedAt) {
      transaction = widget.transaction;
    }
  }

  void _close({bool? changed}) {
    final didChange = changed ?? _changed;
    if (widget.onClose case final onClose?) {
      onClose(didChange);
    } else {
      Navigator.of(context).pop(didChange);
    }
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await _confirm(
      context,
      context.l10n.text('deleteTitle'),
      context.l10n.text('deleteBody'),
      destructive: true,
    );
    if (confirmed != true || !context.mounted) return;
    final result = await finance.deleteTransactionPermanently(transaction.id);
    if (!context.mounted) return;
    if (result is ApplicationSuccess<void>) {
      final messenger = ScaffoldMessenger.of(context);
      final message = context.l10n.text('transactionDeletedSuccess');
      _close(changed: true);
      ButlerlyToast.successOnNextFrame(messenger, message);
    } else if (result is ApplicationFailure<void> &&
        result.failure.detail != null &&
        result.failure.detail!.startsWith(evidenceCleanupRecoveryPrefix)) {
      final pendingIds = result.failure.detail!
          .substring(evidenceCleanupRecoveryPrefix.length)
          .split(',')
          .where((value) => value.isNotEmpty)
          .toList(growable: false);
      final messenger = ScaffoldMessenger.of(context);
      final message = context.l10n.text(
        'transactionDeletedEvidenceCleanupPending',
      );
      final retryLabel = pendingIds.isEmpty ? null : context.l10n.text('retry');
      _close(changed: true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!messenger.mounted) return;
        ButlerlyToast.warningOn(
          messenger,
          message,
          duration: const Duration(seconds: 4),
          actionLabel: retryLabel,
          onAction: pendingIds.isEmpty
              ? null
              : () => unawaited(
                  _retryEvidenceCleanupAfterTransaction(pendingIds, messenger),
                ),
        );
      });
    } else {
      _showEvidenceCleanupFailure(context);
    }
  }

  void _showEvidenceCleanupFailure(BuildContext context) {
    ButlerlyToast.transientError(
      context,
      context.l10n.text('evidenceCleanupFailed'),
    );
  }

  Future<void> _retryEvidenceCleanupAfterTransaction(
    List<String> evidenceIds,
    ScaffoldMessengerState messenger,
  ) async {
    final store = services<LocalEvidenceStore>();
    var allCleaned = true;
    for (final evidenceId in evidenceIds) {
      final cleaned = await store.retryEvidenceCleanup(evidenceId);
      allCleaned = allCleaned && cleaned;
    }
    if (!messenger.mounted) return;
    final l10n = AppLocalizations.of(messenger.context);
    final message = l10n.text(
      allCleaned
          ? 'evidenceCleanupCompleted'
          : 'transactionDeletedEvidenceCleanupPending',
    );
    final retryLabel = allCleaned ? null : l10n.text('retry');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!messenger.mounted) return;
      if (allCleaned) {
        ButlerlyToast.successOn(messenger, message);
        return;
      }
      ButlerlyToast.warningOn(
        messenger,
        message,
        duration: const Duration(seconds: 4),
        actionLabel: retryLabel,
        onAction: () => unawaited(
          _retryEvidenceCleanupAfterTransaction(evidenceIds, messenger),
        ),
      );
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _editTransaction() async {
    if (widget.onEditRequested case final onEditRequested?) {
      onEditRequested();
      return;
    }
    final changed = await Navigator.of(context).push<TransactionEditorResult>(
      MaterialPageRoute(
        builder: (_) =>
            TransactionEditorPage(finance: finance, existing: transaction),
      ),
    );
    if ((changed is TransactionEditorSaved ||
            changed is TransactionEditorUseExisting) &&
        mounted) {
      _changed = true;
      final refreshed = await finance.getTransaction(transaction.id);
      if (!mounted) return;
      if (refreshed case ApplicationSuccess<TransactionDto>(:final value)) {
        setState(() {
          transaction = value;
          _changed = true;
        });
      }
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = Scaffold(
      appBar: AppBar(
        leading: widget.onClose == null
            ? null
            : ButlerlyPanelCloseButton(
                buttonKey: const ValueKey('transaction-detail-close-panel'),
                onPressed: () => _close(),
              ),
        title: Text(context.l10n.text('transactionDetail')),
        actions: [
          if (widget.onClose == null)
            IconButton(
              key: const ValueKey('transaction-detail-edit-action'),
              tooltip: context.l10n.text('edit'),
              onPressed: _editTransaction,
              icon: const Icon(Icons.edit_outlined),
            ),
          const ButlerlyContextHelpButton(articleId: 'ch-5'),
        ],
      ),
      bottomNavigationBar: widget.onClose == null
          ? null
          : ButlerlyDesktopPanelFooter(child: _detailActions(context)),
      body: ButlerlyResponsiveBody(
        contentKey: const ValueKey('transaction-detail-content'),
        child: ListView(
          key: const ValueKey('transaction-detail-list'),
          padding: const EdgeInsets.fromLTRB(
            ButlerlySpacing.pagePadding,
            ButlerlySpacing.compact,
            ButlerlySpacing.pagePadding,
            ButlerlySpacing.pagePadding,
          ),
          children: [
            ButlerlyCard(
              key: const ValueKey('transaction-detail-summary-card'),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stackSummary =
                      constraints.maxWidth < 320 ||
                      ButlerlyTypography.largeText(context);
                  final identity = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        transaction.description ??
                            context.l10n.text('untitledTransaction'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ButlerlyTypography.transactionDetailTitle(
                          Theme.of(context).textTheme.titleLarge ??
                              const TextStyle(),
                        ),
                      ),
                      const SizedBox(height: ButlerlySpacing.micro),
                      Text(
                        _transactionDate(transaction, context),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  );
                  final amount = Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            localizedTransactionAmount(
                              context,
                              transaction.amount,
                            ),
                            style: ButlerlyTypography.metricValue(
                              Theme.of(context).textTheme.headlineSmall ??
                                  const TextStyle(),
                            ),
                          ),
                        ),
                      ),
                      Text(
                        transaction.currency,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  );
                  final icon = Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.50),
                      borderRadius: BorderRadius.circular(
                        ButlerlyRadius.standard,
                      ),
                    ),
                    child: Icon(
                      Icons.receipt_long_outlined,
                      color: _transactionCardIconColor(context),
                    ),
                  );
                  if (stackSummary) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            icon,
                            const SizedBox(width: ButlerlySpacing.standard),
                            Expanded(child: identity),
                          ],
                        ),
                        const SizedBox(height: ButlerlySpacing.standard),
                        Align(
                          alignment: Alignment.centerRight,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 220),
                            child: amount,
                          ),
                        ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      icon,
                      const SizedBox(width: ButlerlySpacing.standard),
                      Expanded(flex: 3, child: identity),
                      const SizedBox(width: ButlerlySpacing.standard),
                      Expanded(flex: 2, child: amount),
                    ],
                  );
                },
              ),
            ),
            if (transaction.merchantId != null ||
                transaction.categoryId != null ||
                transaction.subcategoryId != null ||
                transaction.paymentSourceId != null) ...[
              const SizedBox(height: ButlerlySpacing.cardGap),
              ButlerlyCard(
                key: const ValueKey('transaction-detail-classification-card'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TransactionCardHeader(
                      icon: Icons.credit_card_outlined,
                      title: context.l10n.text('transactionDetail'),
                    ),
                    const SizedBox(height: ButlerlySpacing.compact),
                    _DetailItemGroup(
                      children: [
                        if (transaction.merchantId != null ||
                            transaction.categoryId != null ||
                            transaction.subcategoryId != null)
                          _TransactionMasterDataRows(
                            key: ValueKey(
                              'detail-${transaction.updatedAt.microsecondsSinceEpoch}-${transaction.tagIds.join(',')}',
                            ),
                            finance: finance,
                            transaction: transaction,
                            showTags: false,
                            showDividers: true,
                          ),
                        if (transaction.paymentSourceId != null)
                          _PaymentSourceRow(
                            finance: finance,
                            paymentSourceId: transaction.paymentSourceId!,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: ButlerlySpacing.cardGap),
            ButlerlyCard(
              key: const ValueKey('transaction-detail-amount-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TransactionCardHeader(
                    icon: Icons.payments_outlined,
                    title: context.l10n.text('amount'),
                  ),
                  const SizedBox(height: ButlerlySpacing.compact),
                  _DetailItemGroup(
                    children: [
                      _DetailRow(
                        icon: Icons.payments_outlined,
                        label: context.l10n.text('amount'),
                        financialAmount: true,
                        value: localizedTransactionAmount(
                          context,
                          transaction.amount,
                        ),
                      ),
                      _DetailRow(
                        icon: Icons.currency_exchange_outlined,
                        label: context.l10n.text('currency'),
                        value: transaction.currency,
                      ),
                      _DetailRow(
                        icon: Icons.swap_vert_rounded,
                        label: context.l10n.text('direction'),
                        value: context.l10n.text(transaction.direction),
                      ),
                      ...transaction.normalizedMoney.map(
                        (value) => _DetailRow(
                          financialAmount: true,
                          label: context.l10n.text('referenceCurrency', {
                            'currency': value.currency,
                          }),
                          value:
                              '${localizedTransactionAmount(context, value.amount)} ${value.currency}',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: ButlerlySpacing.cardGap),
            ButlerlyCard(
              key: const ValueKey('transaction-detail-date-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TransactionCardHeader(
                    icon: Icons.calendar_month_outlined,
                    title: context.l10n.text('date'),
                  ),
                  const SizedBox(height: ButlerlySpacing.compact),
                  _DetailItemGroup(
                    children: [
                      _DetailRow(
                        icon: Icons.calendar_today_outlined,
                        label: context.l10n.text('date'),
                        value: _transactionDate(transaction, context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: ButlerlySpacing.cardGap),
            ButlerlyCard(
              key: const ValueKey('transaction-detail-notes-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TransactionCardHeader(
                    icon: Icons.notes_rounded,
                    title: context.l10n.text('notesAndTags'),
                  ),
                  const SizedBox(height: ButlerlySpacing.compact),
                  _DetailItemGroup(
                    children: [
                      _DetailRow(
                        icon: Icons.sticky_note_2_outlined,
                        label: context.l10n.text('notes'),
                        value: transaction.notes?.trim().isNotEmpty == true
                            ? transaction.notes!
                            : context.l10n.text('notSet'),
                      ),
                      _TransactionTagsDetailRow(
                        key: ValueKey(
                          'tags-${transaction.updatedAt.microsecondsSinceEpoch}-${transaction.tagIds.join(',')}',
                        ),
                        finance: finance,
                        transaction: transaction,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: ButlerlySpacing.cardGap),
            _EvidenceSection(finance: finance, transactionId: transaction.id),
            const SizedBox(height: ButlerlySpacing.cardGap),
            ButlerlyCard(
              key: const ValueKey('transaction-detail-record-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TransactionCardHeader(
                    icon: Icons.info_outline_rounded,
                    title: context.l10n.text('status'),
                  ),
                  const SizedBox(height: ButlerlySpacing.compact),
                  _DetailItemGroup(
                    children: [
                      _DetailRow(
                        icon: Icons.inventory_2_outlined,
                        label: context.l10n.text('status'),
                        value: context.l10n.text(transaction.status),
                      ),
                      _DetailRow(
                        icon: Icons.fact_check_outlined,
                        label: context.l10n.text('reviewState'),
                        value: transaction.reviewState == 'needsReview'
                            ? context.l10n.text('needsReview')
                            : context.l10n.text('clear'),
                      ),
                      ...transaction.provenance.map(
                        (value) => _DetailRow(
                          icon: Icons.history_rounded,
                          label: context.l10n.text('origin'),
                          value: _provenanceLabel(context, value.sourceType),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (widget.onClose == null) ...[
              const SizedBox(height: ButlerlySpacing.section),
              _detailActions(context),
              const SizedBox(height: ButlerlySpacing.structural),
            ],
          ],
        ),
      ),
    );
    if (widget.onClose != null) return detail;
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && context.mounted) _close();
      },
      child: detail,
    );
  }

  Widget _detailActions(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stackActions =
          constraints.maxWidth < 360 || ButlerlyTypography.largeText(context);
      final editButton = OutlinedButton.icon(
        key: const ValueKey('transaction-detail-edit-button'),
        onPressed: _editTransaction,
        icon: const Icon(Icons.edit_outlined),
        label: Text(context.l10n.text('edit')),
      );
      final deleteButton = ButlerlyDestructiveButton(
        key: const ValueKey('transaction-detail-delete-button'),
        onPressed: () => _delete(context),
        icon: const Icon(Icons.delete_forever_outlined),
        child: Text(context.l10n.text('delete')),
      );
      if (stackActions) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            editButton,
            const SizedBox(height: ButlerlySpacing.small),
            deleteButton,
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: editButton),
          const SizedBox(width: ButlerlySpacing.small),
          Expanded(child: deleteButton),
        ],
      );
    },
  );
}

class _EvidenceSection extends StatefulWidget {
  const _EvidenceSection({required this.finance, required this.transactionId});

  final FinanceServices finance;
  final String transactionId;

  @override
  State<_EvidenceSection> createState() => _EvidenceSectionState();
}

class _EvidenceSectionState extends State<_EvidenceSection> {
  late Future<List<EvidenceItem>> _evidence = _load();
  ButlerlyToastHandle? _ownedActionToast;

  @override
  void initState() {
    super.initState();
    transactionChanges.addListener(_refreshFromTransactionChange);
  }

  @override
  void dispose() {
    transactionChanges.removeListener(_refreshFromTransactionChange);
    _ownedActionToast?.dismissAfterFrame();
    super.dispose();
  }

  void _refreshFromTransactionChange() {
    if (!mounted) return;
    setState(() {
      _evidence = _load();
    });
  }

  Future<List<EvidenceItem>> _load() => widget.finance
      .listEvidenceForTransaction(widget.transactionId)
      .then(
        (result) => switch (result) {
          ApplicationSuccess<List<EvidenceItem>>(:final value) => value,
          ApplicationFailure<List<EvidenceItem>>() => throw StateError(
            'Evidence metadata could not be loaded.',
          ),
        },
      );

  Future<void> _remove(EvidenceItem evidence) async {
    final confirmed = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(context.l10n.text('removeEvidenceTitle')),
        content: Text(context.l10n.text('removeEvidenceBody')),
        actions: [
          ButlerlyCancelButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.text('remove')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final store = services<LocalEvidenceStore>();
    final transactionId = widget.transactionId;
    final evidenceId = evidence.id.value;
    final result = await store.removeEvidenceFromTransaction(
      transactionId,
      evidenceId,
    );
    if (!mounted) return;
    if (result is ApplicationSuccess<bool>) {
      setState(() {
        _evidence = _load();
      });
    } else if (result is ApplicationFailure<bool> &&
        result.failure.detail != null &&
        result.failure.detail!.startsWith(evidenceCleanupRecoveryPrefix)) {
      _ownedActionToast = ButlerlyToast.ownedTransient(
        context,
        context.l10n.text('transactionDeletedEvidenceCleanupPending'),
        status: ButlerlyToastStatus.warning,
        duration: const Duration(seconds: 4),
        actionLabel: context.l10n.text('retry'),
        onAction: () {
          if (!mounted) return;
          unawaited(
            _retryEvidenceRemoval(
              transactionId: transactionId,
              evidenceId: evidenceId,
              store: store,
            ),
          );
        },
      );
    } else {
      ButlerlyToast.transientError(
        context,
        context.l10n.text('evidenceRemoveFailed'),
      );
    }
  }

  Future<void> _retryEvidenceRemoval({
    required String transactionId,
    required String evidenceId,
    required LocalEvidenceStore store,
  }) async {
    if (!mounted) return;
    final result = await store.removeEvidenceFromTransaction(
      transactionId,
      evidenceId,
    );
    if (!mounted) return;
    if (result is ApplicationSuccess<bool>) {
      setState(() {
        _evidence = _load();
      });
      ButlerlyToast.success(
        context,
        context.l10n.text('evidenceCleanupCompleted'),
      );
      return;
    }
    _ownedActionToast = ButlerlyToast.ownedTransient(
      context,
      context.l10n.text('evidenceRemoveFailed'),
      status: ButlerlyToastStatus.error,
      duration: const Duration(seconds: 4),
      actionLabel: context.l10n.text('retry'),
      onAction: () {
        if (!mounted) return;
        unawaited(
          _retryEvidenceRemoval(
            transactionId: transactionId,
            evidenceId: evidenceId,
            store: store,
          ),
        );
      },
    );
  }

  Future<void> _preview(EvidenceItem evidence) async {
    final file = await services<LocalEvidenceStore>().fileFor(evidence);
    final extractionResult = await widget.finance.getExtractionForEvidence(
      evidence.id.value,
    );
    final extraction = switch (extractionResult) {
      ApplicationSuccess<Extraction?>(:final value) => value,
      ApplicationFailure<Extraction?>() => null,
    };
    final exists = file != null && await file.exists();
    if (!mounted) return;
    if (!exists) {
      ButlerlyToast.warning(context, context.l10n.text('evidenceFileMissing'));
      return;
    }
    final availableFile = file;
    final isImage = evidence.mediaType.startsWith('image/');
    final rawText =
        extraction?.values['rawText'] ??
        extraction?.provenance.originalRepresentation;
    await showButlerlyBottomSheet<void>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(evidence.originalName),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
          child: ListView(
            shrinkWrap: true,
            children: [
              SizedBox(
                height: 360,
                child: isImage
                    ? InteractiveViewer(
                        minScale: 0.5,
                        maxScale: 4,
                        child: Image.file(
                          availableFile,
                          semanticLabel: context.l10n.text('evidencePreview'),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              _EvidenceFileSummary(evidence: evidence),
                        ),
                      )
                    : _EvidenceFileSummary(evidence: evidence),
              ),
              const SizedBox(height: ButlerlySpacing.standard),
              Text(
                'Extracted text',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: ButlerlySpacing.compact),
              if (rawText?.trim().isNotEmpty == true)
                SelectableText(rawText!)
              else
                Text(context.l10n.text('extractedTextUnavailable')),
              if (extraction != null) ...[
                const SizedBox(height: ButlerlySpacing.standard),
                Text(
                  'Confirmed extraction',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: ButlerlySpacing.compact),
                for (final entry in extraction.values.entries.where(
                  (entry) => entry.key != 'rawText',
                ))
                  _DetailRow(label: entry.key, value: entry.value),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.text('done')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<EvidenceItem>>(
    future: _evidence,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Text(context.l10n.text('evidenceLoadError'));
      }
      final evidence = snapshot.data;
      if (evidence == null) return const SizedBox.shrink();
      return ButlerlyCard(
        key: const ValueKey('transaction-detail-evidence-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TransactionCardHeader(
              icon: Icons.image_outlined,
              title: context.l10n.text('evidence'),
            ),
            const SizedBox(height: ButlerlySpacing.compact),
            if (evidence.isEmpty)
              Text(
                context.l10n.text('noEvidence'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            else
              _DetailItemGroup(
                children: [
                  ...evidence.map(
                    (value) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        value.mediaType.startsWith('image/')
                            ? Icons.image_outlined
                            : Icons.attach_file_outlined,
                      ),
                      title: Text(
                        value.mediaType.startsWith('image/')
                            ? context.l10n.text('viewImage')
                            : context.l10n.text('evidence'),
                      ),
                      onTap: () => _preview(value),
                      trailing: IconButton(
                        tooltip: context.l10n.text('remove'),
                        onPressed: () => _remove(value),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    },
  );
}

class _EvidenceFileSummary extends StatelessWidget {
  const _EvidenceFileSummary({required this.evidence});

  final EvidenceItem evidence;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.text('evidencePreview'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.description_outlined, size: 64),
        const SizedBox(height: ButlerlySpacing.small),
        Text(evidence.originalName, textAlign: TextAlign.center),
        const SizedBox(height: ButlerlySpacing.small),
        Text(
          context.l10n.text('evidenceStoredLocally'),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

class _TransactionMasterDataRows extends StatefulWidget {
  const _TransactionMasterDataRows({
    required this.finance,
    required this.transaction,
    this.showTags = true,
    this.showDividers = false,
    super.key,
  });

  final FinanceServices finance;
  final TransactionDto transaction;
  final bool showTags;
  final bool showDividers;

  @override
  State<_TransactionMasterDataRows> createState() =>
      _TransactionMasterDataRowsState();
}

class _TransactionMasterDataRowsState
    extends State<_TransactionMasterDataRows> {
  late Future<TransactionMasterData> _masterData;
  String? _languageCode;

  @override
  void initState() {
    super.initState();
    _masterData = Future.value(const TransactionMasterData());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = Localizations.localeOf(context).languageCode;
    if (_languageCode == languageCode) return;
    _languageCode = languageCode;
    _masterData = TransactionMasterData.load(
      widget.finance,
      languageCode: languageCode,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TransactionMasterData>(
    future: _masterData,
    builder: (context, snapshot) {
      final transaction = widget.transaction;
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: ButlerlySpacing.compact),
          child: LinearProgressIndicator(),
        );
      }
      final data = snapshot.data ?? const TransactionMasterData();
      final rows = <Widget>[
        if (transaction.merchantId != null)
          _DetailRow(
            icon: Icons.storefront_outlined,
            label: context.l10n.text('merchant'),
            value:
                data.merchantName(transaction.merchantId) ??
                context.l10n.text('unavailableMerchant'),
          ),
        if (transaction.categoryId != null || transaction.subcategoryId != null)
          ..._categoryRows(
            context,
            data,
            transaction.categoryId,
            transaction.subcategoryId,
          ),
        if (widget.showTags && transaction.tagIds.isNotEmpty)
          ButlerlyReadOnlyTagList(
            tagIds: transaction.tagIds.map((id) => id),
            masterData: data,
            label: context.l10n.text('tags'),
            unavailableLabel: context.l10n.text('unavailableTag'),
            compact: true,
          ),
      ];
      return widget.showDividers
          ? _DetailItemStack(children: rows)
          : Column(children: rows);
    },
  );
}

List<Widget> _categoryRows(
  BuildContext context,
  TransactionMasterData data,
  String? categoryId,
  String? subcategoryId,
) {
  final legacyParentId = subcategoryId == null
      ? data.categoryParentId(categoryId)
      : null;
  final effectiveCategoryId = legacyParentId ?? categoryId;
  final effectiveSubcategoryId =
      subcategoryId ?? (legacyParentId == null ? null : categoryId);
  return [
    if (effectiveCategoryId != null)
      _DetailRow(
        icon: Icons.sell_outlined,
        label: context.l10n.text('category'),
        value:
            data.categoryName(effectiveCategoryId) ??
            context.l10n.text('unavailableCategory'),
      ),
    if (effectiveSubcategoryId != null)
      _DetailRow(
        icon: Icons.label_outline_rounded,
        label: context.l10n.text('subcategory'),
        value:
            data.categoryName(effectiveSubcategoryId) ??
            context.l10n.text('unavailableCategory'),
      ),
  ];
}

class _TransactionTagsDetailRow extends StatefulWidget {
  const _TransactionTagsDetailRow({
    required this.finance,
    required this.transaction,
    super.key,
  });

  final FinanceServices finance;
  final TransactionDto transaction;

  @override
  State<_TransactionTagsDetailRow> createState() =>
      _TransactionTagsDetailRowState();
}

class _TransactionTagsDetailRowState extends State<_TransactionTagsDetailRow> {
  late Future<TransactionMasterData> _masterData;
  String? _languageCode;

  @override
  void initState() {
    super.initState();
    _masterData = Future.value(const TransactionMasterData());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = Localizations.localeOf(context).languageCode;
    if (_languageCode == languageCode) return;
    _languageCode = languageCode;
    _masterData = TransactionMasterData.load(
      widget.finance,
      languageCode: languageCode,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TransactionMasterData>(
    future: _masterData,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: ButlerlySpacing.compact),
          child: LinearProgressIndicator(),
        );
      }
      final data = snapshot.data ?? const TransactionMasterData();
      final labels = widget.transaction.tagIds
          .map((id) => data.tagName(id) ?? context.l10n.text('unavailableTag'))
          .toList(growable: false);
      return _DetailRow(
        icon: Icons.label_outline_rounded,
        label: context.l10n.text('tags'),
        value: labels.isEmpty ? context.l10n.text('notSet') : labels.join(', '),
      );
    },
  );
}

class _PaymentSourceRow extends StatelessWidget {
  const _PaymentSourceRow({
    required this.finance,
    required this.paymentSourceId,
  });

  final FinanceServices finance;
  final String paymentSourceId;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<PaymentSource>>(
    future: finance.listPaymentSources().then(
      (result) => switch (result) {
        ApplicationSuccess<List<PaymentSource>>(:final value) => value,
        ApplicationFailure<List<PaymentSource>>() => const [],
      },
    ),
    builder: (context, snapshot) {
      final source = snapshot.data
          ?.where((value) => value.id.value == paymentSourceId)
          .firstOrNull;
      return _DetailRow(
        icon: source == null ? Icons.credit_card_outlined : null,
        leading: source == null
            ? null
            : ButlerlyPaymentSourceIcon(source: source, size: 20),
        label: context.l10n.text('paymentSource'),
        value: source == null
            ? context.l10n.text('unavailablePaymentSource')
            : paymentSourceDisplayLabel(source),
      );
    },
  );
}

String _provenanceLabel(BuildContext context, String sourceType) =>
    switch (sourceType) {
      'userEntry' => context.l10n.text('enteredLocally'),
      'import' => context.l10n.text('imported'),
      'scan' => context.l10n.text('scanned'),
      'evidenceExtraction' => context.l10n.text('evidenceExtraction'),
      'integration' => context.l10n.text('integration'),
      'deterministicCalculation' => context.l10n.text('calculation'),
      'localAi' => context.l10n.text('localAi'),
      'externalAi' => context.l10n.text('externalAi'),
      'migration' => context.l10n.text('migration'),
      _ => context.l10n.text('recordOrigin'),
    };

class _DetailItemGroup extends StatelessWidget {
  const _DetailItemGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: ButlerlySpacing.standard),
      child: _DetailItemStack(children: children),
    ),
  );
}

class _DetailItemStack extends StatelessWidget {
  const _DetailItemStack({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var index = 0; index < children.length; index++) ...[
        children[index],
        if (index < children.length - 1)
          Divider(
            height: 1,
            thickness: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
      ],
    ],
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.icon,
    this.leading,
    this.financialAmount = false,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Widget? leading;
  final bool financialAmount;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: ButlerlySpacing.compact),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null || leading != null) ...[
          if (leading case final widget?)
            widget
          else
            Icon(
              icon,
              size: 20,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          const SizedBox(width: ButlerlySpacing.standard),
        ],
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        const SizedBox(width: ButlerlySpacing.standard),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: ButlerlyTypography.detailFieldValue(
                Theme.of(context).textTheme.bodyMedium ?? const TextStyle(),
                financial: financialAmount,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

Future<bool?> _confirm(
  BuildContext context,
  String title,
  String message, {
  bool destructive = false,
}) => showButlerlyBottomSheet<bool>(
  context: context,
  builder: (context) => ButlerlySheet(
    title: Text(title),
    content: Text(message),
    actions: [
      ButlerlyCancelButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(context.l10n.text('cancel')),
      ),
      destructive
          ? ButlerlyDestructiveButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.text('deletePermanently')),
            )
          : FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.text('archive')),
            ),
    ],
  ),
);

String _transactionDate(TransactionDto value, BuildContext context) =>
    transactionDateLabel(
      value,
      pendingLabel: context.l10n.text('datePending'),
      locale: Localizations.localeOf(context).toLanguageTag(),
    );

String _shortDate(DateTime value) => shortDateLabel(value);
