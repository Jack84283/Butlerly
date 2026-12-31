import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/components/butlerly_compact_section_selector.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_desktop_transaction_table.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_inner_card.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_button.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_transaction_item.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/desktop/presentation/desktop_transaction_detail_split_view.dart';
import 'package:butlerly/features/foundation/presentation/transaction_change_notifier.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/features/foundation/presentation/transaction_record_list.dart';
import 'package:butlerly/features/foundation/presentation/transaction_row.dart';
import 'package:butlerly/features/foundation/presentation/transactions_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/finance_formatters.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class ReviewPage extends StatefulWidget {
  const ReviewPage({
    this.showPossibleDuplicates = false,
    this.showUncategorized = false,
    this.showNeedsReview = false,
    this.showReviewOverview = false,
    this.reviewScope = const ReviewPeriodScope.unscoped(),
    this.reviewReason,
    this.invalidReviewReason = false,
    super.key,
  });

  final bool showPossibleDuplicates;
  final bool showUncategorized;
  final bool showNeedsReview;
  final bool showReviewOverview;
  final ReviewPeriodScope reviewScope;
  final ReviewIssueReason? reviewReason;
  final bool invalidReviewReason;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late Future<List<_ReviewEntry>> _items;
  late Future<List<StatementReviewException>> _statementExceptions;
  late Future<List<TransactionDto>> _uncategorized;
  late Future<List<DuplicateCandidateGroup>> _duplicateGroups;
  late Future<TransactionMasterDataSnapshot> _masterData;
  _ReviewView _view = _ReviewView.needsReview;
  _ReviewEntry? _selectedReview;
  ReviewItemDto? _editingReviewItem;
  String? _loadedLanguageCode;

  FinanceServices? get _finance => services.isRegistered<FinanceServices>()
      ? services<FinanceServices>()
      : null;

  bool get _hasReviewScope =>
      widget.reviewScope.status != ReviewPeriodScopeStatus.unscoped ||
      widget.invalidReviewReason;

  bool get _reviewScopeIsValid =>
      !widget.reviewScope.isInvalid && !widget.invalidReviewReason;

  _ReviewView get _initialView => _hasReviewScope
      ? widget.showPossibleDuplicates
            ? _ReviewView.duplicates
            : widget.showUncategorized
            ? _ReviewView.uncategorized
            : _ReviewView.needsReview
      : widget.showPossibleDuplicates
      ? _ReviewView.duplicates
      : widget.showNeedsReview
      ? _ReviewView.needsReview
      : _ReviewView.uncategorized;

  @override
  void initState() {
    super.initState();
    _view = _initialView;
    _items = _reviewScopeIsValid ? _load() : Future.value(const []);
    _statementExceptions = _hasReviewScope
        ? Future.value(const [])
        : _loadStatementExceptions();
    _uncategorized = _loadUncategorized();
    _duplicateGroups = _statementExceptions.then((_) => _loadDuplicateGroups());
    transactionChanges.addListener(_handleTransactionChange);
  }

  @override
  void dispose() {
    transactionChanges.removeListener(_handleTransactionChange);
    super.dispose();
  }

  void _handleTransactionChange() {
    if (mounted) _refresh();
  }

  @override
  void didUpdateWidget(covariant ReviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showPossibleDuplicates == widget.showPossibleDuplicates &&
        oldWidget.showUncategorized == widget.showUncategorized &&
        oldWidget.showNeedsReview == widget.showNeedsReview &&
        oldWidget.showReviewOverview == widget.showReviewOverview &&
        oldWidget.reviewScope == widget.reviewScope &&
        oldWidget.reviewReason == widget.reviewReason &&
        oldWidget.invalidReviewReason == widget.invalidReviewReason) {
      return;
    }
    setState(() {
      _view = _initialView;
      _items = _reviewScopeIsValid ? _load() : Future.value(const []);
      _statementExceptions = _hasReviewScope
          ? Future.value(const [])
          : _loadStatementExceptions();
      _uncategorized = _loadUncategorized();
      _duplicateGroups = _statementExceptions.then(
        (_) => _loadDuplicateGroups(),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = Localizations.localeOf(context).languageCode;
    if (_loadedLanguageCode == languageCode) return;
    _loadedLanguageCode = languageCode;
    _masterData = _loadMasterData(languageCode);
  }

  Future<TransactionMasterDataSnapshot> _loadMasterData(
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

  Future<List<_ReviewEntry>> _load() async {
    final finance = _finance;
    if (finance == null) return const [];
    final result = await finance.listReviewItems(
      ListReviewItemsQuery(
        scope: widget.reviewScope,
        reason: widget.reviewReason,
      ),
    );
    if (result is! ApplicationSuccess<List<ReviewItemDto>>) {
      throw StateError('Review items could not be loaded.');
    }
    final grouped = <String, List<ReviewItemDto>>{};
    for (final item in result.value) {
      grouped.putIfAbsent(item.transactionId, () => []).add(item);
    }
    return Future.wait(
      grouped.entries.map((entry) async {
        final loaded = await finance.getTransaction(entry.key);
        if (loaded is! ApplicationSuccess<TransactionDto>) {
          throw StateError('Review transaction could not be loaded.');
        }
        return _ReviewEntry(loaded.value, entry.value);
      }),
    );
  }

  Future<void> _refresh() async {
    if (_hasReviewScope && !_reviewScopeIsValid) return;
    final items = _load();
    final statementExceptions = _hasReviewScope
        ? Future.value(const <StatementReviewException>[])
        : _loadStatementExceptions();
    final uncategorized = _loadUncategorized();
    final duplicateGroups = statementExceptions.then(
      (_) => _loadDuplicateGroups(),
    );
    setState(() {
      _items = items;
      _statementExceptions = statementExceptions;
      _uncategorized = uncategorized;
      _duplicateGroups = duplicateGroups;
    });
    await Future.wait<Object?>([
      items,
      statementExceptions,
      uncategorized,
      duplicateGroups,
    ]);
  }

  Future<void> _pullToRefresh() async {
    if (_view == _ReviewView.duplicates) {
      final scan = _finance?.scanExistingTransactionsForDuplicates;
      if (scan != null) await scan();
    }
    await _refresh();
  }

  Future<List<StatementReviewException>> _loadStatementExceptions() async {
    final service = _finance?.statementServices;
    if (service == null) return const [];
    final result = await service.reviewExceptions();
    return switch (result) {
      ApplicationSuccess<List<StatementReviewException>>(:final value) => value,
      ApplicationFailure<List<StatementReviewException>>() => throw StateError(
        'Statement review exceptions could not be loaded.',
      ),
    };
  }

  Future<List<TransactionDto>> _loadUncategorized() async {
    final finance = _finance;
    if (finance == null || !_reviewScopeIsValid) return const [];
    final result = await finance.listTransactions(
      ListTransactionsQuery(
        from: widget.reviewScope.isScoped
            ? DateTime.parse(widget.reviewScope.period!.startDate)
            : null,
        to: widget.reviewScope.isScoped
            ? DateTime.parse(widget.reviewScope.period!.endDate)
            : null,
        timeZoneId: widget.reviewScope.isScoped
            ? widget.reviewScope.period!.timeZoneId
            : null,
        uncategorized: true,
        status: TransactionStatus.active,
      ),
    );
    return switch (result) {
      ApplicationSuccess<List<TransactionDto>>(:final value) => value,
      ApplicationFailure<List<TransactionDto>>() => throw StateError(
        'Uncategorized transactions could not be loaded.',
      ),
    };
  }

  Future<List<DuplicateCandidateGroup>> _loadDuplicateGroups() async {
    final finance = _finance;
    if (finance == null ||
        finance.listDuplicateCandidateGroups == null ||
        !_reviewScopeIsValid) {
      return const [];
    }
    final result = await finance.listDuplicateCandidateGroups!(
      scope: widget.reviewScope,
    );
    return switch (result) {
      ApplicationSuccess<List<DuplicateCandidateGroup>>(:final value) => value,
      ApplicationFailure<List<DuplicateCandidateGroup>>() => throw StateError(
        'Possible duplicates could not be loaded.',
      ),
    };
  }

  Future<void> _resolveDuplicate(
    DuplicateCandidateGroup group,
    DuplicateCandidateGroupStatus status, {
    TransactionId? selectedTransactionId,
  }) async {
    final authorized = AppLockWorkspace.authorizeCommand(context);
    final finance = _finance!;
    final result = await AppLockWorkspace.runAuthorized(
      authorized,
      finance.consistencyGate,
      () => finance.resolveDuplicateCandidateGroup!(
        group.id,
        status,
        selectedTransactionId: selectedTransactionId,
      ),
    );
    if (!mounted || !authorized() || result == null) return;
    if (result is ApplicationFailure<void>) {
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
      return;
    }
    notifyTransactionChanged();
    _refresh();
  }

  Future<void> _resolveStatementDuplicate(
    StatementRow row,
    _StatementDuplicateResolution resolution,
    TransactionId? selectedTransactionId,
  ) async {
    final authorized = AppLockWorkspace.authorizeCommand(context);
    final finance = _finance;
    final service = finance?.statementServices;
    if (service == null || !authorized()) return;
    final Future<ApplicationResult<dynamic>> Function() command;
    switch (resolution) {
      case _StatementDuplicateResolution.link:
        if (selectedTransactionId == null) return;
        command = () => service.link(row, selectedTransactionId.value);
      case _StatementDuplicateResolution.create:
        var paymentSourceId = row.paymentSourceId;
        if (paymentSourceId == null) {
          final source = await service.paymentSourceId(row.statementId);
          paymentSourceId = source is ApplicationSuccess<String?>
              ? source.value
              : null;
        }
        if (!mounted || !authorized()) return;
        final sourceId = paymentSourceId;
        if (sourceId == null) {
          ButlerlyToast.warning(
            context,
            context.l10n.text('statementPaymentSourceRequired'),
          );
          return;
        }
        command = () => service.save(row, sourceId, allowCreateNew: true);
      case _StatementDuplicateResolution.defer:
        command = () =>
            service.setDisposition(row, StatementRowStatus.deferred);
      case _StatementDuplicateResolution.skip:
        command = () => service.setDisposition(row, StatementRowStatus.skipped);
    }
    final result = await AppLockWorkspace.runAuthorized(
      authorized,
      finance?.consistencyGate,
      command,
    );
    if (!mounted || !authorized() || result == null) return;
    if (result is ApplicationFailure) {
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
      return;
    }
    if (resolution != _StatementDuplicateResolution.defer &&
        resolution != _StatementDuplicateResolution.skip) {
      notifyTransactionChanged();
    }
    await _refresh();
  }

  Future<void> _repairStatementDuplicateGroup(
    DuplicateCandidateGroup group,
  ) async {
    final authorized = AppLockWorkspace.authorizeCommand(context);
    final finance = _finance;
    final repair = finance?.repairDuplicateCandidateGroup;
    if (repair == null) return;
    final result = await AppLockWorkspace.runAuthorized(
      authorized,
      finance?.consistencyGate,
      () => repair(group.id),
    );
    if (!mounted || !authorized() || result == null) return;
    if (result is ApplicationFailure) {
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
      return;
    }
    await _refresh();
    if (mounted) {
      ButlerlyToast.success(
        context,
        context.l10n.text('repairCompletedSuccess'),
      );
    }
  }

  Future<bool> _close(ReviewItemDto item, {required bool dismiss}) async {
    final authorized = AppLockWorkspace.authorizeCommand(context);
    final finance = _finance;
    if (finance == null || !authorized()) return false;
    final Future<ApplicationResult<dynamic>> Function() command;
    if (item.issueId.startsWith('reconciliation-')) {
      final candidates = await finance.listReconciliationCandidates();
      final candidate =
          candidates is ApplicationSuccess<List<ReconciliationCandidate>>
          ? candidates.value
                .where((value) => 'reconciliation-${value.id}' == item.issueId)
                .firstOrNull
          : null;
      if (candidate == null) return false;
      command = dismiss
          ? () => finance.rejectReconciliation(candidate)
          : () => finance.confirmReconciliation(candidate);
    } else {
      command = dismiss
          ? () => finance.dismissReviewIssue(item.transactionId, item.issueId)
          : () => finance.resolveReviewIssue(item.transactionId, item.issueId);
    }
    final result = await AppLockWorkspace.runAuthorized(
      authorized,
      finance.consistencyGate,
      command,
    );
    if (!mounted || !authorized() || result == null) return false;
    if (result is ApplicationFailure) {
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
      return false;
    }
    notifyTransactionChanged();
    _refresh();
    return true;
  }

  Future<void> _openTransaction(ReviewItemDto item) async {
    final finance = _finance;
    if (finance == null) return;
    final result = await finance.getTransaction(item.transactionId);
    if (!mounted) return;
    if (result case ApplicationSuccess<TransactionDto>(:final value)) {
      final changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) =>
              TransactionDetailPage(finance: finance, transaction: value),
        ),
      );
      if (changed == true) _refresh();
    }
  }

  void _selectReview(_ReviewEntry entry) {
    if (effectiveButlerlyLayoutMode(
          context,
          MediaQuery.sizeOf(context).width,
        ) ==
        ButlerlyLayoutMode.wide) {
      setState(() {
        _selectedReview = entry;
        _editingReviewItem = null;
      });
    } else {
      _openReview(entry);
    }
  }

  Widget _desktopReviewPanel(_ReviewEntry entry) {
    if (_editingReviewItem case final editing?) {
      return FutureBuilder<ApplicationResult<TransactionDto>>(
        future: _finance!.getTransaction(editing.transactionId),
        builder: (context, snapshot) {
          if (snapshot.data case ApplicationSuccess<TransactionDto>(
            :final value,
          )) {
            return TransactionEditorPage(
              key: ValueKey('desktop-review-editor-${editing.transactionId}'),
              finance: _finance!,
              existing: value,
              onComplete: (result) {
                if (!mounted) return;
                setState(() => _editingReviewItem = null);
                if (result is TransactionEditorSaved ||
                    result is TransactionEditorUseExisting) {
                  _refresh();
                }
              },
            );
          }
          if (snapshot.hasError || snapshot.hasData) {
            return Center(child: Text(context.l10n.text('dataPreserved')));
          }
          return const Center(child: CircularProgressIndicator());
        },
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.text('needsReview')),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            key: const ValueKey('desktop-needs-review-close'),
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _selectedReview = null),
          ),
          const ButlerlyContextHelpButton(articleId: 'ch-11'),
        ],
      ),
      body: ButlerlyPage(
        children: [
          for (final item in entry.items)
            if (item.reason == ReviewIssueReason.normalizationMissing.name)
              _NormalizationReviewCard(
                item: item,
                finance: _finance!,
                onDone: () {
                  if (mounted) {
                    setState(() => _selectedReview = null);
                    _refresh();
                  }
                },
              )
            else
              _ReviewTransactionCard(
                item: item,
                finance: _finance!,
                masterData: _masterData,
                reason: _localizedReviewDetail(item, context),
                recommendation: context.l10n.text('reviewRecommendation'),
                primaryLabel: context.l10n.text(
                  item.reason == ReviewIssueReason.merchantNeedsReview.name
                      ? 'dismiss'
                      : 'resolve',
                ),
                onPrimary: () async {
                  final closed = await _close(
                    item,
                    dismiss:
                        item.reason ==
                        ReviewIssueReason.merchantNeedsReview.name,
                  );
                  if (closed && mounted) {
                    setState(() => _selectedReview = null);
                  }
                },
                editLabel: context.l10n.text('edit'),
                onEdit: () => setState(() => _editingReviewItem = item),
                dismissLabel:
                    item.reason == ReviewIssueReason.merchantNeedsReview.name
                    ? null
                    : context.l10n.text('dismiss'),
                onDismiss: () async {
                  final closed = await _close(item, dismiss: true);
                  if (closed && mounted) {
                    setState(() => _selectedReview = null);
                  }
                },
              ),
        ],
      ),
    );
  }

  Future<void> _openReview(_ReviewEntry entry) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (detailContext) => Scaffold(
          appBar: AppBar(
            title: Text(context.l10n.text('needsReview')),
            actions: const [ButlerlyContextHelpButton(articleId: 'ch-11')],
          ),
          body: ButlerlyPage(
            children: [
              for (final item in entry.items)
                if (item.reason == ReviewIssueReason.normalizationMissing.name)
                  _NormalizationReviewCard(
                    item: item,
                    finance: _finance!,
                    onDone: () {
                      if (detailContext.mounted) {
                        Navigator.of(detailContext).pop();
                      }
                    },
                  )
                else
                  _ReviewTransactionCard(
                    item: item,
                    finance: _finance!,
                    masterData: _masterData,
                    reason: _localizedReviewDetail(item, context),
                    recommendation: context.l10n.text('reviewRecommendation'),
                    primaryLabel: context.l10n.text(
                      item.reason == ReviewIssueReason.merchantNeedsReview.name
                          ? 'dismiss'
                          : 'resolve',
                    ),
                    onPrimary: () async {
                      final closed = await _close(
                        item,
                        dismiss:
                            item.reason ==
                            ReviewIssueReason.merchantNeedsReview.name,
                      );
                      if (closed && detailContext.mounted) {
                        Navigator.of(detailContext).pop();
                      }
                    },
                    editLabel: context.l10n.text('edit'),
                    onEdit: () {
                      Navigator.of(detailContext).pop();
                      _openTransaction(item);
                    },
                    dismissLabel:
                        item.reason ==
                            ReviewIssueReason.merchantNeedsReview.name
                        ? null
                        : context.l10n.text('dismiss'),
                    onDismiss: () async {
                      final closed = await _close(item, dismiss: true);
                      if (closed && detailContext.mounted) {
                        Navigator.of(detailContext).pop();
                      }
                    },
                  ),
            ],
          ),
        ),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _openUncategorized(TransactionDto transaction) async {
    final finance = _finance;
    if (finance == null || !mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            TransactionDetailPage(finance: finance, transaction: transaction),
      ),
    );
    if (changed == true && mounted) _refresh();
  }

  String _emptyReviewDescription(BuildContext context) {
    final period = widget.reviewScope.isScoped
        ? widget.reviewScope.period
        : null;
    final scope = period == null
        ? context.l10n.text('reviewAllEligibleScope')
        : '${period.startDate} – ${period.endDate}';
    return '${context.l10n.text('reviewEmptyBody')} '
        '${context.l10n.text('reviewScopeLabel')}: $scope. '
        '${context.l10n.text('reviewRefreshHint')}';
  }

  @override
  Widget build(BuildContext context) {
    final desktop =
        effectiveButlerlyLayoutMode(
          context,
          MediaQuery.sizeOf(context).width,
        ) ==
        ButlerlyLayoutMode.wide;
    if (_finance == null) {
      return ButlerlyPage(
        title: context.l10n.text('review'),
        leading: _reviewBackButton(context),
        pinnedSpacing: ButlerlyPinnedPageSpacing.primary,
        fullWidth: desktop,
        children: [
          ButlerlyEmptyState(
            icon: Icons.fact_check_outlined,
            title: context.l10n.text('reviewEmpty'),
            message: _emptyReviewDescription(context),
          ),
        ],
      );
    }
    if (_hasReviewScope && !_reviewScopeIsValid) {
      return ButlerlyPage(
        title: context.l10n.text('review'),
        pinnedSpacing: ButlerlyPinnedPageSpacing.primary,
        fullWidth: desktop,
        leading: _reviewBackButton(context),
        children: [
          ButlerlyEmptyState(
            icon: Icons.error_outline_rounded,
            title: context.l10n.text('reviewLoadError'),
            message: context.l10n.text('dataPreserved'),
          ),
        ],
      );
    }
    final page = ButlerlyPage(
      title: context.l10n.text('review'),
      leading: _reviewBackButton(context),
      onRefresh: _pullToRefresh,
      refreshKey: ValueKey('review-pull-to-refresh-${_view.name}'),
      pinnedSpacing: ButlerlyPinnedPageSpacing.primary,
      fullWidth: desktop,
      pinnedHeader: _hasReviewScope && !widget.showReviewOverview
          ? null
          : FutureBuilder<List<DuplicateCandidateGroup>>(
              future: _duplicateGroups,
              builder: (context, snapshot) {
                final count = snapshot.data?.length;
                final duplicates = context.l10n.text('possibleDuplicates');
                return ButlerlyCompactSectionSelector(
                  labels: [
                    context.l10n.text('uncategorized'),
                    count == null ? duplicates : '$duplicates ($count)',
                    context.l10n.text('needsReview'),
                  ],
                  selectedIndex: _tabIndex(_view),
                  onSelected: (index) =>
                      setState(() => _view = _reviewTabs[index]),
                );
              },
            ),
      children: [
        if (_view == _ReviewView.duplicates)
          FutureBuilder<List<DuplicateCandidateGroup>>(
            future: _duplicateGroups,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const ButlerlyLoadingState();
              }
              if (snapshot.hasError) {
                return ButlerlyErrorState(
                  title: context.l10n.text('reviewLoadError'),
                  message: context.l10n.text('tryAgain'),
                  preserved: context.l10n.text('dataPreserved'),
                  actionLabel: context.l10n.text('tryAgain'),
                  onAction: _refresh,
                );
              }
              final groups = snapshot.data ?? const [];
              if (groups.isEmpty) {
                return ButlerlyEmptyState(
                  icon: Icons.copy_all_outlined,
                  title: context.l10n.text('noPossibleDuplicates'),
                  message: _emptyReviewDescription(context),
                );
              }
              return Column(
                children: [
                  for (final group in groups)
                    if (group.hasStatementCandidates)
                      _StatementDuplicateGroupCard(
                        group: group,
                        finance: _finance!,
                        masterData: _masterData,
                        onResolve: _resolveStatementDuplicate,
                        onRepair: _repairStatementDuplicateGroup,
                      )
                    else
                      _DuplicateGroupCard(
                        group: group,
                        finance: _finance!,
                        masterData: _masterData,
                        onRepair: _repairStatementDuplicateGroup,
                        onKeepBoth: () => _resolveDuplicate(
                          group,
                          DuplicateCandidateGroupStatus.keepBoth,
                        ),
                        onConsolidate: (id) => _resolveDuplicate(
                          group,
                          DuplicateCandidateGroupStatus.consolidated,
                          selectedTransactionId: id,
                        ),
                      ),
                ],
              );
            },
          )
        else if (_view == _ReviewView.uncategorized)
          FutureBuilder<List<TransactionDto>>(
            future: _uncategorized,
            builder: (context, snapshot) {
              final values = snapshot.data ?? const <TransactionDto>[];
              if (snapshot.connectionState != ConnectionState.done) {
                return const ButlerlyLoadingState();
              }
              if (snapshot.hasError) {
                return ButlerlyErrorState(
                  title: context.l10n.text('reviewLoadError'),
                  message: context.l10n.text('tryAgain'),
                  preserved: context.l10n.text('dataPreserved'),
                  actionLabel: context.l10n.text('tryAgain'),
                  onAction: _refresh,
                );
              }
              if (values.isEmpty) {
                return ButlerlyEmptyState(
                  icon: Icons.sell_outlined,
                  title: context.l10n.text('reviewEmpty'),
                  message: _emptyReviewDescription(context),
                );
              }
              return FutureBuilder<TransactionMasterDataSnapshot>(
                future: _masterData,
                builder: (context, masterSnapshot) => desktop
                    ? ButlerlyDesktopTransactionSection(
                        title: context.l10n.text('uncategorized'),
                        transactions: values,
                        masterData:
                            masterSnapshot.data?.presentation ??
                            const TransactionMasterData(),
                        paymentSourceNames: {
                          for (final source
                              in masterSnapshot.data?.paymentSources ??
                                  <PaymentSource>[])
                            source.id.value: source.name,
                        },
                        missingCategoryLabel: context.l10n.text(
                          'uncategorized',
                        ),
                        onTap: _openUncategorized,
                      )
                    : TransactionRecordList(
                        transactions: values,
                        masterData:
                            masterSnapshot.data?.presentation ??
                            const TransactionMasterData(),
                        paymentSourceNames: {
                          for (final source
                              in masterSnapshot.data?.paymentSources ??
                                  <PaymentSource>[])
                            source.id.value: source.name,
                        },
                        groupByFinancialDate: true,
                        collapsibleMonthSections: true,
                        monthSectionsAsCards: true,
                        dashboardRowStyle: true,
                        missingCategoryLabel: context.l10n.text(
                          'uncategorized',
                        ),
                        supportingContentBuilder: (context, transaction) =>
                            Text(
                              context.l10n.text(
                                transaction.subcategoryId == null
                                    ? 'classificationMissing'
                                    : 'categoryMissing',
                              ),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: context.colors.secondaryText,
                                  ),
                            ),
                        onTap: _openUncategorized,
                        navigates: true,
                      ),
              );
            },
          )
        else if (_view != _ReviewView.needsReview)
          ButlerlyEmptyState(
            icon: _view == _ReviewView.uncategorized
                ? Icons.sell_outlined
                : Icons.copy_all_outlined,
            title: context.l10n.text('reviewEmpty'),
            message: _emptyReviewDescription(context),
          )
        else
          FutureBuilder<List<_ReviewEntry>>(
            future: _items,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const ButlerlyLoadingState();
              }
              if (snapshot.hasError) {
                return ButlerlyErrorState(
                  title: context.l10n.text('reviewLoadError'),
                  message: context.l10n.text('tryAgain'),
                  preserved: context.l10n.text('dataPreserved'),
                  actionLabel: context.l10n.text('tryAgain'),
                  onAction: _refresh,
                );
              }
              return FutureBuilder<List<StatementReviewException>>(
                future: _statementExceptions,
                builder: (context, statementSnapshot) {
                  if (statementSnapshot.connectionState !=
                      ConnectionState.done) {
                    return const ButlerlyLoadingState();
                  }
                  if (statementSnapshot.hasError) {
                    return ButlerlyErrorState(
                      title: context.l10n.text('reviewLoadError'),
                      message: context.l10n.text('tryAgain'),
                      preserved: context.l10n.text('dataPreserved'),
                      actionLabel: context.l10n.text('tryAgain'),
                      onAction: _refresh,
                    );
                  }
                  final items = snapshot.requireData;
                  final statementIssues =
                      statementSnapshot.data ??
                      const <StatementReviewException>[];
                  if (items.isEmpty && statementIssues.isEmpty) {
                    return ButlerlyEmptyState(
                      icon: Icons.check_circle_outline_rounded,
                      title: context.l10n.text('reviewEmpty'),
                      message: _emptyReviewDescription(context),
                    );
                  }
                  final byId = {
                    for (final entry in items) entry.transaction.id: entry,
                  };
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final issue in statementIssues)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: ButlerlySpacing.cardGap,
                          ),
                          child: ButlerlyCard(
                            padding: EdgeInsets.zero,
                            child: ListTile(
                              leading: Icon(
                                Icons.warning_amber_rounded,
                                color: context.transactionItemWarningIcon,
                              ),
                              title: Text(
                                issue.description?.trim().isNotEmpty == true
                                    ? issue.description!
                                    : issue.originalText,
                              ),
                              subtitle: Text(
                                issue.reason?.trim().isNotEmpty == true
                                    ? _statementReviewReasonLabel(
                                        context,
                                        issue.reason!,
                                      )
                                    : context.l10n.text('unresolvedRows'),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => context.push(
                                '/statements?statementId=${Uri.encodeQueryComponent(issue.statementId)}',
                              ),
                            ),
                          ),
                        ),
                      if (items.isNotEmpty)
                        FutureBuilder<TransactionMasterDataSnapshot>(
                          future: _masterData,
                          builder: (context, masterSnapshot) => desktop
                              ? ButlerlyDesktopTransactionSection(
                                  title: context.l10n.text('needsReview'),
                                  transactions: items
                                      .map((entry) => entry.transaction)
                                      .toList(),
                                  masterData:
                                      masterSnapshot.data?.presentation ??
                                      const TransactionMasterData(),
                                  paymentSourceNames: {
                                    for (final source
                                        in masterSnapshot
                                                .data
                                                ?.paymentSources ??
                                            <PaymentSource>[])
                                      source.id.value: source.name,
                                  },
                                  missingCategoryLabel: context.l10n.text(
                                    'uncategorized',
                                  ),
                                  prioritizeAmount: true,
                                  onTap: (transaction) =>
                                      _selectReview(byId[transaction.id]!),
                                )
                              : TransactionRecordList(
                                  transactions: items
                                      .map((entry) => entry.transaction)
                                      .toList(),
                                  masterData:
                                      masterSnapshot.data?.presentation ??
                                      const TransactionMasterData(),
                                  paymentSourceNames: {
                                    for (final source
                                        in masterSnapshot
                                                .data
                                                ?.paymentSources ??
                                            <PaymentSource>[])
                                      source.id.value: source.name,
                                  },
                                  groupByFinancialDate: true,
                                  collapsibleMonthSections: true,
                                  monthSectionsAsCards: true,
                                  dashboardRowStyle: true,
                                  missingCategoryLabel: context.l10n.text(
                                    'uncategorized',
                                  ),
                                  supportingContentBuilder:
                                      (context, transaction) {
                                        final item =
                                            byId[transaction.id]!.items.first;
                                        return Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            ExcludeSemantics(
                                              child: Icon(
                                                Icons.warning_amber_rounded,
                                                size:
                                                    ButlerlyTransactionItemTokens
                                                        .warningIconSize,
                                                color: context
                                                    .transactionItemWarningIcon,
                                              ),
                                            ),
                                            const SizedBox(
                                              width: ButlerlySpacing.micro,
                                            ),
                                            Expanded(
                                              child: Text(
                                                _localizedReviewDetail(
                                                  item,
                                                  context,
                                                ),
                                                style: context
                                                    .transactionItemMetadata,
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                  onTap: (transaction) =>
                                      _selectReview(byId[transaction.id]!),
                                ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        const SizedBox(height: ButlerlySpacing.structural),
      ],
    );
    if (!desktop || _view != _ReviewView.needsReview) return page;
    return DesktopTransactionDetailSplitView(
      results: page,
      detail: _selectedReview == null
          ? null
          : _desktopReviewPanel(_selectedReview!),
    );
  }

  Widget _reviewBackButton(BuildContext context) => IconButton(
    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
    icon: const Icon(Icons.arrow_back_rounded),
    onPressed: () => context.canPop() ? context.pop() : context.go('/'),
  );
}

class _ReviewTransactionCard extends StatefulWidget {
  const _ReviewTransactionCard({
    required this.item,
    required this.finance,
    required this.masterData,
    required this.reason,
    required this.recommendation,
    required this.primaryLabel,
    required this.onPrimary,
    required this.editLabel,
    required this.dismissLabel,
    required this.onEdit,
    required this.onDismiss,
  });

  final ReviewItemDto item;
  final FinanceServices finance;
  final Future<TransactionMasterDataSnapshot> masterData;
  final String reason;
  final String recommendation;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String editLabel;
  final String? dismissLabel;
  final VoidCallback onEdit;
  final VoidCallback onDismiss;

  @override
  State<_ReviewTransactionCard> createState() => _ReviewTransactionCardState();
}

class _ReviewTransactionCardState extends State<_ReviewTransactionCard> {
  late Future<ApplicationResult<TransactionDto>> _transaction = widget.finance
      .getTransaction(widget.item.transactionId);

  @override
  void didUpdateWidget(covariant _ReviewTransactionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.transactionId != widget.item.transactionId ||
        oldWidget.finance != widget.finance) {
      _transaction = widget.finance.getTransaction(widget.item.transactionId);
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<ApplicationResult<TransactionDto>>(
        future: _transaction,
        builder: (context, transactionSnapshot) {
          if (transactionSnapshot.connectionState != ConnectionState.done) {
            return const ButlerlyLoadingState();
          }
          final result = transactionSnapshot.data;
          if (result is! ApplicationSuccess<TransactionDto>) {
            return ButlerlyErrorState(
              title: context.l10n.text('reviewLoadError'),
              message: context.l10n.text('tryAgain'),
              preserved: context.l10n.text('dataPreserved'),
              actionLabel: context.l10n.text('tryAgain'),
              onAction: () => setState(
                () => _transaction = widget.finance.getTransaction(
                  widget.item.transactionId,
                ),
              ),
            );
          }
          final transaction = result.value;
          return FutureBuilder<TransactionMasterDataSnapshot>(
            future: widget.masterData,
            builder: (context, masterSnapshot) {
              final data = masterSnapshot.data;
              return ButlerlyCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ButlerlyInsetTransactionCard(
                      topInset: ButlerlySpacing.compact,
                      bottomInset: ButlerlySpacing.compact,
                      child: TransactionRow(
                        transaction: transaction,
                        masterData:
                            data?.presentation ?? const TransactionMasterData(),
                        paymentSourceNames: {
                          for (final source
                              in data?.paymentSources ?? <PaymentSource>[])
                            source.id.value: source.name,
                        },
                        showDate: true,
                        onTap: widget.onEdit,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(ButlerlySpacing.standard),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.reason),
                          const SizedBox(height: ButlerlySpacing.small),
                          Text(widget.recommendation),
                          const SizedBox(height: ButlerlySpacing.standard),
                          Align(
                            alignment: Alignment.centerRight,
                            child: ButlerlyButtonBar(
                              spacing: ButlerlyButtonBarSpacing.none,
                              children: [
                                FilledButton(
                                  onPressed: widget.onPrimary,
                                  child: Text(widget.primaryLabel),
                                ),
                                OutlinedButton(
                                  onPressed: widget.onEdit,
                                  child: Text(widget.editLabel),
                                ),
                                if (widget.dismissLabel != null)
                                  TextButton(
                                    onPressed: widget.onDismiss,
                                    child: Text(widget.dismissLabel!),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
}

enum _ReviewView { needsReview, uncategorized, duplicates }

const _reviewTabs = [
  _ReviewView.uncategorized,
  _ReviewView.duplicates,
  _ReviewView.needsReview,
];

int _tabIndex(_ReviewView view) => _reviewTabs.indexOf(view);

enum _StatementDuplicateResolution { link, create, defer, skip }

class _StatementDuplicateGroupCard extends StatefulWidget {
  const _StatementDuplicateGroupCard({
    required this.group,
    required this.finance,
    required this.masterData,
    required this.onResolve,
    required this.onRepair,
  });

  final DuplicateCandidateGroup group;
  final FinanceServices finance;
  final Future<TransactionMasterDataSnapshot> masterData;
  final Future<void> Function(
    StatementRow row,
    _StatementDuplicateResolution resolution,
    TransactionId? selectedTransactionId,
  )
  onResolve;
  final Future<void> Function(DuplicateCandidateGroup group) onRepair;

  @override
  State<_StatementDuplicateGroupCard> createState() =>
      _StatementDuplicateGroupCardState();
}

class _StatementDuplicateGroupCardState
    extends State<_StatementDuplicateGroupCard> {
  TransactionId? _selectedTransactionId;
  late Future<
    (
      List<TransactionDto>,
      List<StatementRow>,
      TransactionMasterDataSnapshot,
      Map<String, Set<String>>,
    )
  >
  _data;

  @override
  void initState() {
    super.initState();
    _selectedTransactionId = widget.group.transactionIds
        .map((value) => value)
        .firstOrNull;
    _data = _loadData();
  }

  @override
  void didUpdateWidget(covariant _StatementDuplicateGroupCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.id != widget.group.id ||
        oldWidget.group.statementRows != widget.group.statementRows ||
        oldWidget.group.transactionIds != widget.group.transactionIds) {
      _selectedTransactionId = widget.group.transactionIds.firstOrNull;
      _data = _loadData();
    } else if (oldWidget.masterData != widget.masterData) {
      _data = _loadData();
    }
  }

  Future<List<StatementRow>> _loadStatementRows() async {
    final service = widget.finance.statementServices;
    if (service == null && widget.group.statementRows.isNotEmpty) {
      throw StateError('Statement evidence unavailable');
    }
    if (service == null) return const [];
    final rows = <StatementRow>[];
    for (final reference in widget.group.statementRows) {
      final result = await service.rows(reference.statementId);
      if (result is! ApplicationSuccess<List<StatementRow>>) {
        throw StateError('Statement evidence unavailable');
      }
      final row = result.value
          .where((value) => value.id == reference.rowId)
          .firstOrNull;
      if (row == null) throw StateError('Statement evidence unavailable');
      rows.add(row);
    }
    return rows;
  }

  Future<
    (
      List<TransactionDto>,
      List<StatementRow>,
      TransactionMasterDataSnapshot,
      Map<String, Set<String>>,
    )
  >
  _loadData() async {
    final rows = await _loadStatementRows();
    final candidates = <String, TransactionDto>{};
    final eligibleByRow = <String, Set<String>>{};
    final service = widget.finance.statementServices;
    if (service != null) {
      for (final row in rows) {
        final result = await service.statementReviewCandidates(
          row,
          {
            ...widget.group.transactionIds,
            for (final reference in widget.group.statementRows)
              if (reference.statementId == row.statementId &&
                  reference.rowId == row.id)
                ...reference.candidateTransactionIds,
          }.toList(),
        );
        if (result is! ApplicationSuccess<List<TransactionDto>>) {
          throw StateError('Statement candidates unavailable');
        }
        eligibleByRow[row.id] = result.value
            .map((candidate) => candidate.id)
            .toSet();
        for (final candidate in result.value) {
          candidates[candidate.id] = candidate;
        }
      }
    }
    return (
      candidates.values.toList(),
      rows,
      await widget.masterData,
      eligibleByRow,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: ButlerlySpacing.small),
      child: ButlerlyCard(
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(ButlerlySpacing.compact),
          child:
              FutureBuilder<
                (
                  List<TransactionDto>,
                  List<StatementRow>,
                  TransactionMasterDataSnapshot,
                  Map<String, Set<String>>,
                )
              >(
                future: _data,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const ButlerlyLoadingState();
                  }
                  if (snapshot.hasError || snapshot.data == null) {
                    return _repairState(context);
                  }
                  final data = snapshot.requireData;
                  final transactions = data.$1;
                  final selectedId =
                      transactions.any(
                        (entry) => entry.id == _selectedTransactionId?.value,
                      )
                      ? _selectedTransactionId
                      : transactions.firstOrNull == null
                      ? null
                      : TransactionId(transactions.first.id);
                  final rows = data.$2;
                  final masterData = data.$3;
                  if (rows.isEmpty &&
                      widget.group.integrityIssue?.code ==
                          'malformedStatementDuplicateEvidence') {
                    return _repairState(context);
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: context.colors.warning,
                          ),
                          const SizedBox(width: ButlerlySpacing.small),
                          Expanded(
                            child: Text(
                              context.l10n.text('possibleDuplicateGroup'),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ButlerlySpacing.small),
                      Text(_duplicateKeyLabel(context)),
                      for (final row in rows) ...[
                        const SizedBox(height: ButlerlySpacing.small),
                        _statementEvidence(context, row),
                        const SizedBox(height: ButlerlySpacing.compact),
                        ButlerlyButtonBar(
                          alignment: ButlerlyButtonBarAlignment.end,
                          density: ButlerlyButtonBarDensity.standard,
                          spacing: ButlerlyButtonBarSpacing.none,
                          children: [
                            TextButton(
                              onPressed: () => widget.onResolve(
                                row,
                                _StatementDuplicateResolution.skip,
                                _selectedTransactionId,
                              ),
                              child: Text(context.l10n.text('skip')),
                            ),
                            TextButton(
                              onPressed: () => widget.onResolve(
                                row,
                                _StatementDuplicateResolution.defer,
                                _selectedTransactionId,
                              ),
                              child: Text(context.l10n.text('reviewLater')),
                            ),
                            OutlinedButton(
                              onPressed: () => widget.onResolve(
                                row,
                                _StatementDuplicateResolution.create,
                                _selectedTransactionId,
                              ),
                              child: Text(
                                context.l10n.text('statementCreateNew'),
                              ),
                            ),
                            if (data.$4[row.id]?.contains(selectedId?.value) ??
                                false)
                              FilledButton(
                                onPressed: () => widget.onResolve(
                                  row,
                                  _StatementDuplicateResolution.link,
                                  selectedId,
                                ),
                                child: Text(context.l10n.text('statementLink')),
                              ),
                          ],
                        ),
                      ],
                      if (transactions.isNotEmpty) ...[
                        const SizedBox(height: ButlerlySpacing.small),
                        Text(
                          context.l10n.text('existingTransactionFound'),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (effectiveButlerlyLayoutMode(
                              context,
                              MediaQuery.sizeOf(context).width,
                            ) ==
                            ButlerlyLayoutMode.wide)
                          ButlerlyDesktopTransactionTableCard(
                            transactions: transactions,
                            masterData: masterData.presentation,
                            paymentSourceNames: {
                              for (final source in masterData.paymentSources)
                                source.id.value: source.name,
                            },
                            onTap: (transaction) => setState(
                              () => _selectedTransactionId = TransactionId(
                                transaction.id,
                              ),
                            ),
                            selectedTransactionId: selectedId?.value,
                            onSelectionChanged: (id) => setState(
                              () => _selectedTransactionId = TransactionId(id),
                            ),
                          )
                        else
                          RadioGroup<TransactionId>(
                            groupValue: selectedId,
                            onChanged: (id) =>
                                setState(() => _selectedTransactionId = id),
                            child: ButlerlyTransactionList(
                              children: [
                                for (final transaction in transactions)
                                  TransactionRow(
                                    transaction: transaction,
                                    masterData: masterData.presentation,
                                    paymentSourceNames: {
                                      for (final source
                                          in masterData.paymentSources)
                                        source.id.value: source.name,
                                    },
                                    showDate: true,
                                    supportingContent:
                                        transaction.provenance.isEmpty
                                        ? null
                                        : Text(
                                            _transactionEvidenceLabel(
                                              context,
                                              transaction,
                                            ),
                                            style:
                                                context.transactionItemMetadata,
                                          ),
                                    selectionControl:
                                        ButlerlyTransactionSelectionControl<
                                          TransactionId
                                        >(value: TransactionId(transaction.id)),
                                    onTap: () => setState(
                                      () => _selectedTransactionId =
                                          TransactionId(transaction.id),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
        ),
      ),
    );
  }

  Widget _statementEvidence(BuildContext context, StatementRow row) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(ButlerlySpacing.small),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(ButlerlyRadius.small),
        ),
        child: Text(
          [
            if (row.description?.trim().isNotEmpty == true) row.description!,
            row.originalText,
            if (row.amount != null && row.currency != null)
              '${row.amount} ${row.currency}',
          ].join('\n'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );

  String _duplicateKeyLabel(BuildContext context) =>
      '${widget.group.duplicateKey.transactionDate} · '
      '${widget.group.duplicateKey.amount} '
      '${widget.group.duplicateKey.currency} · '
      '${_directionLabel(context, widget.group.duplicateKey.direction)}';

  Widget _repairState(BuildContext context) => ButlerlyErrorState(
    title: context.l10n.text('possibleDuplicateGroup'),
    message: context.l10n.text('duplicateEvidenceRepairBody'),
    preserved: context.l10n.text('dataPreserved'),
    actionLabel: context.l10n.text('repairDuplicateEvidence'),
    onAction: () => widget.onRepair(widget.group),
  );
}

class _DuplicateGroupCard extends StatefulWidget {
  const _DuplicateGroupCard({
    required this.group,
    required this.finance,
    required this.masterData,
    required this.onRepair,
    required this.onKeepBoth,
    required this.onConsolidate,
  });

  final DuplicateCandidateGroup group;
  final FinanceServices finance;
  final Future<TransactionMasterDataSnapshot> masterData;
  final Future<void> Function(DuplicateCandidateGroup group) onRepair;
  final VoidCallback onKeepBoth;
  final ValueChanged<TransactionId> onConsolidate;

  @override
  State<_DuplicateGroupCard> createState() => _DuplicateGroupCardState();
}

class _DuplicateGroupCardState extends State<_DuplicateGroupCard> {
  TransactionId? _selectedTransactionId;
  late Future<(List<TransactionDto>, TransactionMasterDataSnapshot)>
  _candidateData;

  @override
  void initState() {
    super.initState();
    _candidateData = _loadCandidateData();
  }

  @override
  void didUpdateWidget(covariant _DuplicateGroupCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.id != widget.group.id ||
        oldWidget.group.transactionIds != widget.group.transactionIds) {
      _selectedTransactionId = null;
      _candidateData = _loadCandidateData();
    } else if (oldWidget.masterData != widget.masterData) {
      _candidateData = _loadCandidateData();
    }
  }

  Future<List<TransactionDto>> _loadTransactions() => Future.wait(
    widget.group.transactionIds.map(
      (id) async => switch (await widget.finance.getTransaction(id.value)) {
        ApplicationSuccess<TransactionDto>(:final value) => value,
        ApplicationFailure<TransactionDto>() => throw StateError(
          'Transaction unavailable',
        ),
      },
    ),
  );

  Future<(List<TransactionDto>, TransactionMasterDataSnapshot)>
  _loadCandidateData() async =>
      (await _loadTransactions(), await widget.masterData);

  bool get _needsMetadataRepair => switch (widget.group.integrityIssue?.code) {
    'incompleteDuplicateGroup' ||
    'malformedDuplicateGroup' ||
    'staleDuplicateGroup' => true,
    _ => false,
  };

  bool get _needsStaleRelationshipRepair =>
      widget.group.integrityIssue?.code == 'staleDuplicateGroup';

  Widget _repairState(BuildContext context) => ButlerlyErrorState(
    title: context.l10n.text('possibleDuplicateGroup'),
    message: context.l10n.text(
      _needsStaleRelationshipRepair
          ? 'staleDuplicateGroupRepairBody'
          : 'duplicateGroupRepairBody',
    ),
    preserved: context.l10n.text('dataPreserved'),
    actionLabel: context.l10n.text(
      _needsStaleRelationshipRepair
          ? 'repairStaleDuplicateGroup'
          : 'repairDuplicateGroup',
    ),
    onAction: () => widget.onRepair(widget.group),
  );

  @override
  Widget build(BuildContext context) {
    if (_needsMetadataRepair) return _repairState(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: ButlerlySpacing.small),
      child: ButlerlyCard(
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(ButlerlySpacing.compact),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: context.colors.warning,
                  ),
                  const SizedBox(width: ButlerlySpacing.small),
                  Expanded(
                    child: Text(
                      context.l10n.text('possibleDuplicateGroup'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ButlerlySpacing.small),
              Text(_duplicateKeyLabel(context)),
              const SizedBox(height: ButlerlySpacing.small),
              FutureBuilder<
                (List<TransactionDto>, TransactionMasterDataSnapshot)
              >(
                future: _candidateData,
                builder: (context, snapshot) {
                  final transactions = snapshot.data?.$1 ?? const [];
                  final masterData = snapshot.data?.$2;
                  if (effectiveButlerlyLayoutMode(
                        context,
                        MediaQuery.sizeOf(context).width,
                      ) ==
                      ButlerlyLayoutMode.wide) {
                    return ButlerlyDesktopTransactionTableCard(
                      transactions: transactions,
                      masterData:
                          masterData?.presentation ??
                          const TransactionMasterData(),
                      paymentSourceNames: {
                        for (final source
                            in masterData?.paymentSources ?? <PaymentSource>[])
                          source.id.value: source.name,
                      },
                      onTap: (transaction) => setState(
                        () => _selectedTransactionId = TransactionId(
                          transaction.id,
                        ),
                      ),
                      selectedTransactionId: _selectedTransactionId?.value,
                      onSelectionChanged: (id) => setState(
                        () => _selectedTransactionId = TransactionId(id),
                      ),
                    );
                  }
                  return RadioGroup<TransactionId>(
                    groupValue: _selectedTransactionId,
                    onChanged: (id) =>
                        setState(() => _selectedTransactionId = id),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.zero,
                          child: ButlerlyTransactionInnerCard(
                            child: ButlerlyTransactionList(
                              children: [
                                for (final transaction in transactions)
                                  TransactionRow(
                                    transaction: transaction,
                                    masterData:
                                        masterData?.presentation ??
                                        const TransactionMasterData(),
                                    paymentSourceNames: {
                                      for (final source
                                          in masterData?.paymentSources ??
                                              <PaymentSource>[])
                                        source.id.value: source.name,
                                    },
                                    showDate: true,
                                    supportingContent:
                                        transaction.provenance.isEmpty
                                        ? null
                                        : Text(
                                            _transactionEvidenceLabel(
                                              context,
                                              transaction,
                                            ),
                                            style:
                                                context.transactionItemMetadata,
                                          ),
                                    selectionControl:
                                        ButlerlyTransactionSelectionControl<
                                          TransactionId
                                        >(value: TransactionId(transaction.id)),
                                    onTap: () => setState(
                                      () => _selectedTransactionId =
                                          TransactionId(transaction.id),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: ButlerlySpacing.cardGap),
              SizedBox(
                width: double.infinity,
                child: ButlerlyButtonBar(
                  alignment: ButlerlyButtonBarAlignment.end,
                  density: ButlerlyButtonBarDensity.standard,
                  spacing: ButlerlyButtonBarSpacing.none,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(
                          ButlerlyButtonTokens.standardWidth,
                          ButlerlyButtonTokens.height,
                        ),
                      ),
                      onPressed: widget.onKeepBoth,
                      child: Text(context.l10n.text('keepBoth')),
                    ),
                    Tooltip(
                      message: context.l10n.text('consolidateUseOneHint'),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(
                            ButlerlyButtonTokens.standardWidth,
                            ButlerlyButtonTokens.height,
                          ),
                        ),
                        onPressed: _selectedTransactionId == null
                            ? null
                            : () =>
                                  widget.onConsolidate(_selectedTransactionId!),
                        child: Text(context.l10n.text('consolidateUseOne')),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _duplicateKeyLabel(BuildContext context) =>
      '${widget.group.duplicateKey.transactionDate} · '
      '${widget.group.duplicateKey.amount} '
      '${widget.group.duplicateKey.currency} · '
      '${_directionLabel(context, widget.group.duplicateKey.direction)}';
}

String _transactionEvidenceLabel(
  BuildContext context,
  TransactionDto transaction,
) {
  if (transaction.provenance.isEmpty) return '';
  return _reviewProvenanceLabel(
    context,
    transaction.provenance.first.sourceType,
  );
}

String _directionLabel(BuildContext context, String direction) =>
    switch (direction) {
      'income' => context.l10n.text('income'),
      'expense' => context.l10n.text('expense'),
      'transfer' => context.l10n.text('transfer'),
      'refund' => context.l10n.text('refund'),
      'adjustment' => context.l10n.text('adjustment'),
      _ => context.l10n.text('direction'),
    };

String _reviewProvenanceLabel(BuildContext context, String sourceType) =>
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

class _NormalizationReviewCard extends StatefulWidget {
  const _NormalizationReviewCard({
    required this.item,
    required this.finance,
    required this.onDone,
  });
  final ReviewItemDto item;
  final FinanceServices finance;
  final VoidCallback onDone;
  @override
  State<_NormalizationReviewCard> createState() =>
      _NormalizationReviewCardState();
}

class _NormalizationReviewCardState extends State<_NormalizationReviewCard> {
  late final TextEditingController _controller = TextEditingController();
  bool _saving = false;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final authorized = AppLockWorkspace.authorizeCommand(context);
    if (!authorized()) return;
    final preference = await widget.finance.loadUserPreference();
    if (preference is! ApplicationSuccess<UserPreference?> ||
        preference.value == null) {
      return;
    }
    if (!mounted || !authorized()) return;
    DecimalValue amount;
    try {
      amount = DecimalValue.parse(_controller.text.trim());
    } on Object {
      return;
    }
    setState(() => _saving = true);
    final result = await AppLockWorkspace.runAuthorized(
      authorized,
      widget.finance.consistencyGate,
      () => widget.finance.confirmUserNormalizedAmount(
        id: TransactionId(widget.item.transactionId),
        normalized: Money(
          amount: amount,
          currency: preference.value!.baseCurrency,
        ),
      ),
    );
    if (result is ApplicationSuccess) notifyTransactionChanged();
    if (!mounted) return;
    setState(() => _saving = false);
    if (result is ApplicationSuccess) {
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) => ButlerlyCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.item.description ?? context.l10n.text('untitledTransaction'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          '${localizedTransactionAmount(context, widget.item.amount)} ${widget.item.currency}',
          style: const TextStyle(
            fontFeatures: ButlerlyTypography.financialAmountFeatures,
          ),
        ),
        const SizedBox(height: ButlerlySpacing.small),
        TextField(
          inputFormatters: AppLockWorkspace.textInputFormatters(context),
          controller: _controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: context.l10n.text('normalizedAmount'),
          ),
        ),
        const SizedBox(height: ButlerlySpacing.small),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(context.l10n.text('confirm')),
        ),
      ],
    ),
  );
}

String _reason(String value, BuildContext context) => switch (value) {
  'incomplete' => context.l10n.text('reviewIncomplete'),
  'uncertain' => context.l10n.text('reviewUncertain'),
  'conflict' => context.l10n.text('reviewConflict'),
  'normalizationMissing' => context.l10n.text('reviewNormalizationMissing'),
  'duplicateCandidate' => context.l10n.text('possibleDuplicates'),
  'merchantNeedsReview' => context.l10n.text('merchantNeedsReview'),
  _ => context.l10n.text('needsReview'),
};

String _statementReviewReasonLabel(BuildContext context, String reason) {
  return switch (reason) {
    'statementInvalidRow' ||
    'statementSettlementNeedsReview' ||
    'statementDuplicateCandidate' ||
    'statementDuplicateCheckUnavailable' => context.l10n.text(reason),
    _ => reason,
  };
}

String _localizedReviewDetail(ReviewItemDto item, BuildContext context) {
  if (item.reason == ReviewIssueReason.merchantNeedsReview.name) {
    return _reason(item.reason, context);
  }
  return item.detail?.trim().isNotEmpty == true
      ? item.detail!
      : _reason(item.reason, context);
}

final class _ReviewEntry {
  const _ReviewEntry(this.transaction, this.items);
  final TransactionDto transaction;
  final List<ReviewItemDto> items;
}
