import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_payment_source_icon.dart';
import 'package:butlerly/design_system/theme/butlerly_button_palette.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_button.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/foundation/presentation/payment_source_display.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/finance_formatters.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';

const _minimumFullSearchControlsWidth = 240.0;
const _minimumCompactSearchRowWidth =
    ButlerlySize.minimumTarget * 2 + ButlerlySpacing.compact;

class ButlerlyTransactionSearchControls extends StatelessWidget {
  const ButlerlyTransactionSearchControls({
    required this.controller,
    required this.activeFilterCount,
    required this.onSearch,
    required this.onChanged,
    required this.onClear,
    required this.onFilter,
    this.controlsKey = const ValueKey('search-pinned-controls'),
    this.searchFieldKey,
    super.key,
  });

  final TextEditingController controller;
  final int activeFilterCount;
  final VoidCallback onSearch;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onFilter;
  final Key controlsKey;
  final Key? searchFieldKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final filter = SizedBox.square(
        key: const ValueKey('transaction-search-filter'),
        dimension: ButlerlySize.minimumTarget,
        child: IconButton(
          constraints: const BoxConstraints.tightFor(
            width: ButlerlySize.minimumTarget,
            height: ButlerlySize.minimumTarget,
          ),
          padding: EdgeInsets.zero,
          isSelected: activeFilterCount > 0,
          tooltip: activeFilterCount > 0
              ? '${context.l10n.text('filters')} ($activeFilterCount)'
              : context.l10n.text('filters'),
          onPressed: onFilter,
          icon: const Icon(Icons.tune_rounded),
        ),
      );
      // SearchBar reserves space for its leading icon and trailing actions in
      // addition to the filter target. Keep a conservative breakpoint so it
      // never receives a width that is too small for those internal targets.
      if (constraints.maxWidth < _minimumCompactSearchRowWidth) {
        final compactActionsLabel = activeFilterCount > 0
            ? '${context.l10n.text('search')} / '
                  '${context.l10n.text('filters')} ($activeFilterCount)'
            : '${context.l10n.text('search')} / '
                  '${context.l10n.text('filters')}';
        final compactActions = SizedBox.square(
          key: const ValueKey('compact-search-button'),
          dimension: ButlerlySize.minimumTarget,
          child: IconButton(
            tooltip: compactActionsLabel,
            onPressed: () => _showCompactActions(context),
            icon: const Icon(Icons.manage_search_rounded),
          ),
        );
        return Align(
          key: controlsKey,
          alignment: AlignmentDirectional.centerEnd,
          child: compactActions,
        );
      }
      if (constraints.maxWidth < _minimumFullSearchControlsWidth) {
        final compactSearch = SizedBox.square(
          key: const ValueKey('compact-search-button'),
          dimension: ButlerlySize.minimumTarget,
          child: IconButton(
            tooltip: context.l10n.text('search'),
            onPressed: () => _showCompactSearch(context),
            icon: const Icon(Icons.search_rounded),
          ),
        );
        return Align(
          key: controlsKey,
          alignment: AlignmentDirectional.centerEnd,
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: ButlerlySpacing.compact,
            runSpacing: ButlerlySpacing.compact,
            children: [compactSearch, filter],
          ),
        );
      }
      return Row(
        key: controlsKey,
        children: [
          Expanded(
            child: Theme(
              data: Theme.of(context).copyWith(
                inputDecorationTheme: const InputDecorationTheme(
                  isDense: true,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  constraints: BoxConstraints(),
                  border: InputBorder.none,
                ),
              ),
              child: SearchBar(
                key: searchFieldKey,
                controller: controller,
                constraints: const BoxConstraints(
                  minHeight: ButlerlySize.minimumTarget,
                ),
                hintText: context.l10n.text('searchHint'),
                leading: const Icon(Icons.search_rounded),
                trailing: [
                  IconButton(
                    key: const ValueKey('search-submit'),
                    tooltip: context.l10n.text('search'),
                    onPressed: onSearch,
                    icon: const Icon(Icons.search_rounded),
                  ),
                  if (controller.text.isNotEmpty)
                    IconButton(
                      tooltip: context.l10n.text('clear'),
                      onPressed: onClear,
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
                onChanged: onChanged,
                onSubmitted: (_) => onSearch(),
              ),
            ),
          ),
          const SizedBox(width: ButlerlySpacing.compact),
          filter,
        ],
      );
    },
  );

  Future<void> _showCompactSearch(BuildContext context) =>
      showButlerlyBottomSheet<void>(
        context: context,
        builder: (sheetContext) {
          return Padding(
            padding: const EdgeInsets.only(bottom: ButlerlySpacing.compact),
            child: TextField(
              inputFormatters: AppLockWorkspace.textInputFormatters(context),
              key: const ValueKey('compact-search-field'),
              controller: controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: context.l10n.text('searchHint'),
                labelText: context.l10n.text('search'),
              ),
              onChanged: onChanged,
              onSubmitted: (_) {
                onSearch();
                Navigator.of(sheetContext).pop();
              },
            ),
          );
        },
      );

  Future<void> _showCompactActions(BuildContext context) =>
      showButlerlyBottomSheet<void>(
        context: context,
        builder: (sheetContext) => ButlerlySheet(
          title: Text(sheetContext.l10n.text('search')),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                inputFormatters: AppLockWorkspace.textInputFormatters(context),
                key: const ValueKey('compact-search-field'),
                controller: controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: sheetContext.l10n.text('searchHint'),
                  labelText: sheetContext.l10n.text('search'),
                ),
                onChanged: onChanged,
                onSubmitted: (_) {
                  onSearch();
                  Navigator.of(sheetContext).pop();
                },
              ),
              const SizedBox(height: ButlerlySpacing.compact),
              OutlinedButton(
                key: const ValueKey('compact-filter-action'),
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  onFilter();
                },
                child: Text(
                  activeFilterCount > 0
                      ? '${sheetContext.l10n.text('filters')} '
                            '($activeFilterCount)'
                      : sheetContext.l10n.text('filters'),
                ),
              ),
              const SizedBox(height: ButlerlySpacing.compact),
              FilledButton(
                key: const ValueKey('compact-search-submit'),
                onPressed: () {
                  onSearch();
                  Navigator.of(sheetContext).pop();
                },
                child: Text(sheetContext.l10n.text('search')),
              ),
            ],
          ),
        ),
      );
}

class ButlerlyTransactionFilterValue {
  const ButlerlyTransactionFilterValue({
    this.currency,
    this.direction,
    this.status,
    this.categoryId,
    this.paymentSourceId,
    this.needsReview,
    this.includeUndated = false,
    this.from,
    this.to,
  });

  final String? currency;
  final TransactionDirection? direction;
  final TransactionStatus? status;
  final String? categoryId;
  final String? paymentSourceId;
  final bool? needsReview;
  final bool includeUndated;
  final DateTime? from;
  final DateTime? to;
}

class ButlerlyTransactionFilterSheet extends StatefulWidget {
  const ButlerlyTransactionFilterSheet({
    required this.value,
    required this.currencies,
    required this.masterData,
    required this.formatDate,
    required this.onApply,
    required this.onClear,
    required this.cancelLabel,
    required this.onCancel,
    super.key,
  });

  final ButlerlyTransactionFilterValue value;
  final Future<List<String>> currencies;
  final Future<TransactionMasterDataSnapshot> masterData;
  final String Function(DateTime) formatDate;
  final ValueChanged<ButlerlyTransactionFilterValue> onApply;
  final VoidCallback onClear;
  final String cancelLabel;
  final VoidCallback onCancel;

  @override
  State<ButlerlyTransactionFilterSheet> createState() =>
      _ButlerlyTransactionFilterSheetState();
}

class _ButlerlyTransactionFilterSheetState
    extends State<ButlerlyTransactionFilterSheet> {
  late String? _currency;
  late TransactionDirection? _direction;
  late TransactionStatus? _status;
  late String? _categoryId;
  late String? _paymentSourceId;
  late bool? _needsReview;
  late bool _includeUndated;
  late DateTime? _from;
  late DateTime? _to;

  @override
  void initState() {
    super.initState();
    final value = widget.value;
    _currency = value.currency;
    _direction = value.direction;
    _status = value.status;
    _categoryId = value.categoryId;
    _paymentSourceId = value.paymentSourceId;
    _needsReview = value.needsReview;
    _includeUndated = value.includeUndated;
    _from = value.from;
    _to = value.to;
  }

  @override
  Widget build(BuildContext context) => ButlerlySheet(
    title: Text(context.l10n.text('filters')),
    content: ButlerlyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: ButlerlySpacing.compact),
          FutureBuilder<List<String>>(
            future: widget.currencies,
            builder: (context, snapshot) => ButlerlyCurrencyFilter(
              currencies: snapshot.data ?? const [],
              value: _currency,
              label: context.l10n.text('currency'),
              anyLabel: context.l10n.text('anyCurrency'),
              onChanged: (value) => setState(() => _currency = value),
            ),
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          ButlerlyDirectionFilter(
            value: _direction,
            label: context.l10n.text('direction'),
            anyLabel: context.l10n.text('anyDirection'),
            onChanged: (value) => setState(() => _direction = value),
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          ButlerlyStatusFilter(
            value: _status,
            label: context.l10n.text('status'),
            anyLabel: context.l10n.text('all'),
            onChanged: (value) => setState(() => _status = value),
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          ButlerlyDateRangeFilter(
            from: _from,
            to: _to,
            fromLabel: context.l10n.text('fromDate'),
            toLabel: context.l10n.text('toDate'),
            formatDate: widget.formatDate,
            onFromChanged: (value) => setState(() => _from = value),
            onToChanged: (value) => setState(() => _to = value),
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          FutureBuilder<TransactionMasterDataSnapshot>(
            future: widget.masterData,
            builder: (context, snapshot) => ButlerlyCategoryFilter(
              key: const ValueKey('search-category-filter'),
              categories: snapshot.data?.categories ?? const [],
              masterData:
                  snapshot.data?.presentation ?? const TransactionMasterData(),
              value: _categoryId,
              label: context.l10n.text('anyCategory'),
              anyLabel: context.l10n.text('anyCategory'),
              onChanged: (value) => setState(() => _categoryId = value),
            ),
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          FutureBuilder<TransactionMasterDataSnapshot>(
            future: widget.masterData,
            builder: (context, snapshot) => ButlerlyPaymentSourceFilter(
              sources: snapshot.data?.paymentSources ?? const [],
              value: _paymentSourceId,
              label: context.l10n.text('anyPaymentSource'),
              anyLabel: context.l10n.text('anyPaymentSource'),
              onChanged: (value) => setState(() => _paymentSourceId = value),
            ),
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          ButlerlyReviewFilter(
            value: _needsReview,
            label: context.l10n.text('needsReview'),
            onChanged: (value) => setState(() => _needsReview = value),
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          SwitchListTile.adaptive(
            key: const ValueKey('search-undated-filter'),
            activeThumbColor: Theme.of(context).colorScheme.onPrimary,
            activeTrackColor: Theme.of(context).colorScheme.primary,
            contentPadding: EdgeInsets.zero,
            title: Text(context.l10n.text('undatedTransactions')),
            value: _includeUndated,
            onChanged: (value) => setState(() => _includeUndated = value),
          ),
          const SizedBox(height: ButlerlySpacing.section),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: const ValueKey('apply-search-filters'),
                  onPressed: () {
                    widget.onApply(
                      ButlerlyTransactionFilterValue(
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
                    );
                  },
                  child: Text(context.l10n.text('applyFilters')),
                ),
              ),
              const SizedBox(width: ButlerlySpacing.compact),
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('clear-search-filters'),
                  onPressed: widget.onClear,
                  child: Text(context.l10n.text('clearFilters')),
                ),
              ),
            ],
          ),
          const SizedBox(height: ButlerlySpacing.compact),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const ValueKey('cancel-search-filters'),
              onPressed: widget.onCancel,
              child: Text(widget.cancelLabel),
            ),
          ),
        ],
      ),
    ),
    actions: const [],
  );
}

enum ButlerlyDuplicateDecision { useExisting, continueAnyway, cancel }

final class ButlerlyDuplicateConfirmationResult {
  const ButlerlyDuplicateConfirmationResult({
    required this.decision,
    this.selectedTransactionId,
  });
  final ButlerlyDuplicateDecision decision;
  final String? selectedTransactionId;
}

/// Shared, workflow-neutral confirmation for strict duplicate candidates.
class ButlerlyDuplicateTransactionConfirmation extends StatefulWidget {
  const ButlerlyDuplicateTransactionConfirmation({
    required this.proposed,
    required this.candidates,
    required this.onDecision,
    this.paymentSourceLabels = const {},
    super.key,
  });
  final TransactionDto proposed;
  final List<DuplicateTransactionCandidate> candidates;
  final ValueChanged<ButlerlyDuplicateConfirmationResult> onDecision;
  final Map<String, String> paymentSourceLabels;

  @override
  State<ButlerlyDuplicateTransactionConfirmation> createState() =>
      _ButlerlyDuplicateTransactionConfirmationState();
}

class _ButlerlyDuplicateTransactionConfirmationState
    extends State<ButlerlyDuplicateTransactionConfirmation> {
  String? _selectedTransactionId;

  @override
  void initState() {
    super.initState();
    if (widget.candidates.length == 1) {
      _selectedTransactionId = widget.candidates.single.transaction.id;
    }
  }

  void _choose(ButlerlyDuplicateDecision decision) => widget.onDecision(
    ButlerlyDuplicateConfirmationResult(
      decision: decision,
      selectedTransactionId: decision == ButlerlyDuplicateDecision.useExisting
          ? _selectedTransactionId
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) => ButlerlySheet(
    title: Semantics(
      liveRegion: true,
      header: true,
      child: Text(context.l10n.text('possibleDuplicate')),
    ),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.l10n.text('proposedTransaction')),
        _summary(widget.proposed),
        const SizedBox(height: ButlerlySpacing.standard),
        Text(context.l10n.text('existingTransactions')),
        for (final candidate in widget.candidates) ...[
          const Divider(),
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            title: _summary(candidate.transaction),
            value: candidate.transaction.id,
            // ignore: deprecated_member_use
            groupValue: _selectedTransactionId,
            // ignore: deprecated_member_use
            onChanged: (value) =>
                setState(() => _selectedTransactionId = value),
          ),
        ],
      ],
    ),
    actions: [
      ButlerlyCancelButton(
        onPressed: () => _choose(ButlerlyDuplicateDecision.cancel),
        child: Text(context.l10n.text('cancel')),
      ),
      TextButton(
        onPressed: () => _choose(ButlerlyDuplicateDecision.continueAnyway),
        child: Text(context.l10n.text('continueAnyway')),
      ),
      FilledButton(
        onPressed: _selectedTransactionId == null
            ? null
            : () => _choose(ButlerlyDuplicateDecision.useExisting),
        child: Text(context.l10n.text('useExistingTransaction')),
      ),
    ],
  );
  Widget _summary(TransactionDto transaction) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(
      '${transaction.transactionDate ?? '—'} · ${localizedTransactionAmount(context, transaction.amount)} ${transaction.currency} · ${transaction.direction}\n'
      '${transaction.description ?? transaction.rawCounterparty ?? ''}'
      '${transaction.paymentSourceId == null || widget.paymentSourceLabels[transaction.paymentSourceId] == null ? '' : '\n${widget.paymentSourceLabels[transaction.paymentSourceId]}'}',
    ),
  );
}

class ButlerlyCategorySelector extends StatelessWidget {
  const ButlerlyCategorySelector({
    required this.categories,
    required this.masterData,
    required this.value,
    required this.label,
    required this.onChanged,
    required this.clearLabel,
    super.key,
  });
  final List<Category> categories;
  final TransactionMasterData masterData;
  final String? value;
  final String label;
  final ValueChanged<String?> onChanged;
  final String clearLabel;

  @override
  Widget build(BuildContext context) => ButlerlySelectField<String>(
    label: label,
    value: value,
    entries: [
      for (final category in categories.where(
        (category) =>
            (category.status == CategoryStatus.active ||
                category.id.value == value) &&
            category.parentId == null,
      ))
        DropdownMenuEntry(
          value: category.id.value,
          label: masterData.categoryName(category.id.value) ?? category.name,
        ),
    ],
    onChanged: onChanged,
    onClear: value == null ? null : () => onChanged(null),
    clearTooltip: clearLabel,
  );
}

class ButlerlySubcategorySelector extends StatelessWidget {
  const ButlerlySubcategorySelector({
    required this.categories,
    required this.masterData,
    required this.parentId,
    required this.value,
    required this.label,
    required this.onChanged,
    required this.clearLabel,
    super.key,
  });
  final List<Category> categories;
  final TransactionMasterData masterData;
  final String? parentId;
  final String? value;
  final String label;
  final ValueChanged<String?> onChanged;
  final String clearLabel;

  @override
  Widget build(BuildContext context) {
    final children = categories.where(
      (category) =>
          (category.status == CategoryStatus.active ||
              category.id.value == value) &&
          category.parentId?.value == parentId,
    );
    return ButlerlySelectField<String>(
      label: label,
      value: value,
      entries: [
        for (final category in children)
          DropdownMenuEntry(
            value: category.id.value,
            label: masterData.categoryName(category.id.value) ?? category.name,
          ),
      ],
      onChanged: onChanged,
      onClear: value == null ? null : () => onChanged(null),
      clearTooltip: clearLabel,
    );
  }
}

class ButlerlyMerchantSelector extends StatelessWidget {
  const ButlerlyMerchantSelector({
    required this.merchants,
    required this.value,
    required this.label,
    required this.onChanged,
    this.onCreate,
    this.createTooltip,
    required this.clearLabel,
    super.key,
  });
  final List<Merchant> merchants;
  final String? value;
  final String label;
  final ValueChanged<String?> onChanged;
  final VoidCallback? onCreate;
  final String? createTooltip;
  final String clearLabel;

  @override
  Widget build(BuildContext context) {
    assert(onCreate == null || createTooltip != null);
    return ButlerlySelectField<String>(
      label: label,
      value: value,
      entries: [
        for (final merchant in merchants.where(
          (merchant) =>
              merchant.status == MerchantStatus.active ||
              merchant.id.value == value,
        ))
          DropdownMenuEntry(value: merchant.id.value, label: merchant.name),
      ],
      onChanged: onChanged,
      onCreate: onCreate,
      createTooltip: createTooltip,
      onClear: value == null ? null : () => onChanged(null),
      clearTooltip: clearLabel,
    );
  }
}

class ButlerlyPaymentSourceSelector extends StatelessWidget {
  const ButlerlyPaymentSourceSelector({
    required this.sources,
    required this.value,
    required this.label,
    required this.onChanged,
    required this.clearLabel,
    super.key,
  });
  final List<PaymentSource> sources;
  final String? value;
  final String label;
  final ValueChanged<String?> onChanged;
  final String clearLabel;

  @override
  Widget build(BuildContext context) => ButlerlySelectField<String>(
    label: label,
    value: value,
    leadingIcon: paymentSourceIconForId(sources, value),
    entries: [
      for (final source in sources.where(
        (source) =>
            source.status == PaymentSourceStatus.active ||
            source.id.value == value,
      ))
        DropdownMenuEntry(
          value: source.id.value,
          label: paymentSourceDisplayLabel(source),
          leadingIcon: ButlerlyPaymentSourceIcon(source: source, size: 24),
        ),
    ],
    onChanged: onChanged,
    onClear: value == null ? null : () => onChanged(null),
    clearTooltip: clearLabel,
  );
}

/// Nullable filter variant of the canonical category selector.
class ButlerlyCategoryFilter extends StatelessWidget {
  const ButlerlyCategoryFilter({
    required this.categories,
    required this.masterData,
    required this.value,
    required this.label,
    required this.anyLabel,
    required this.onChanged,
    super.key,
  });
  final List<Category> categories;
  final TransactionMasterData masterData;
  final String? value;
  final String label;
  final String anyLabel;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => ButlerlySelectField<String>(
    label: label,
    value: value,
    entries: [
      DropdownMenuEntry(value: '', label: anyLabel),
      for (final category in categories.where(
        (value) =>
            value.status == CategoryStatus.active && value.parentId == null,
      ))
        DropdownMenuEntry(
          value: category.id.value,
          label: masterData.categoryName(category.id.value) ?? category.name,
        ),
    ],
    onChanged: (value) => onChanged(value == '' ? null : value),
    onClear: value == null ? null : () => onChanged(null),
    clearTooltip: anyLabel,
  );
}

/// Nullable filter variant of the canonical payment-source selector.
class ButlerlyPaymentSourceFilter extends StatelessWidget {
  const ButlerlyPaymentSourceFilter({
    required this.sources,
    required this.value,
    required this.label,
    required this.anyLabel,
    required this.onChanged,
    super.key,
  });
  final List<PaymentSource> sources;
  final String? value;
  final String label;
  final String anyLabel;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => ButlerlySelectField<String>(
    label: label,
    value: value,
    leadingIcon: paymentSourceIconForId(sources, value),
    entries: [
      DropdownMenuEntry(value: '', label: anyLabel),
      for (final source in sources.where(
        (value) => value.status == PaymentSourceStatus.active,
      ))
        DropdownMenuEntry(
          value: source.id.value,
          label: paymentSourceDisplayLabel(source),
          leadingIcon: ButlerlyPaymentSourceIcon(source: source, size: 24),
        ),
    ],
    onChanged: (value) => onChanged(value == '' ? null : value),
    onClear: value == null ? null : () => onChanged(null),
    clearTooltip: anyLabel,
  );
}

class ButlerlyDirectionFilter extends StatelessWidget {
  const ButlerlyDirectionFilter({
    required this.value,
    required this.label,
    required this.anyLabel,
    required this.onChanged,
    super.key,
  });
  final TransactionDirection? value;
  final String label;
  final String anyLabel;
  final ValueChanged<TransactionDirection?> onChanged;

  @override
  Widget build(BuildContext context) =>
      ButlerlySelectField<TransactionDirection>(
        label: label,
        value: value,
        entries: [
          DropdownMenuEntry(
            value: TransactionDirection.expense,
            label: context.l10n.text('expense'),
          ),
          DropdownMenuEntry(
            value: TransactionDirection.income,
            label: context.l10n.text('income'),
          ),
        ],
        onChanged: onChanged,
        onClear: value == null ? null : () => onChanged(null),
        clearTooltip: anyLabel,
      );
}

class ButlerlyCurrencyFilter extends StatelessWidget {
  const ButlerlyCurrencyFilter({
    required this.currencies,
    required this.value,
    required this.label,
    required this.anyLabel,
    required this.onChanged,
    super.key,
  });
  final Iterable<String> currencies;
  final String? value;
  final String label;
  final String anyLabel;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => ButlerlySelectField<String>(
    label: label,
    value: value,
    entries: [
      for (final code in currencies)
        DropdownMenuEntry(value: code, label: code),
    ],
    onChanged: onChanged,
    onClear: value == null ? null : () => onChanged(null),
    clearTooltip: anyLabel,
  );
}

class ButlerlyDirectionSelector extends StatelessWidget {
  const ButlerlyDirectionSelector({
    required this.value,
    required this.onChanged,
    required this.expenseLabel,
    required this.incomeLabel,
    super.key,
  });
  final TransactionDirection value;
  final ValueChanged<TransactionDirection> onChanged;
  final String expenseLabel;
  final String incomeLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final palette = ButlerlyButtonPalette.resolve(
      colors: colors,
      brightness: Theme.of(context).brightness,
    );
    return Container(
      key: const ValueKey('transaction-direction-switch'),
      padding: const EdgeInsets.all(ButlerlySpacing.xxs),
      decoration: BoxDecoration(
        color: palette.segmentFill,
        border: Border.all(color: palette.segmentBorder),
        borderRadius: BorderRadius.circular(ButlerlyRadius.full),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TransactionDirectionSwitchOption(
              key: const ValueKey('transaction-direction-expense'),
              label: expenseLabel,
              selected: value == TransactionDirection.expense,
              onTap: () => onChanged(TransactionDirection.expense),
            ),
          ),
          Expanded(
            child: _TransactionDirectionSwitchOption(
              key: const ValueKey('transaction-direction-income'),
              label: incomeLabel,
              selected: value == TransactionDirection.income,
              onTap: () => onChanged(TransactionDirection.income),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransactionDirectionSwitchOption extends StatelessWidget {
  const _TransactionDirectionSwitchOption({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(ButlerlyRadius.full),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(
              minHeight: ButlerlyButtonTokens.height,
              minWidth: ButlerlyButtonTokens.minimumWidth,
            ),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? ButlerlyButtonPalette.resolve(
                      colors: colors,
                      brightness: Theme.of(context).brightness,
                    ).primaryFill
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(ButlerlyRadius.full),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: ButlerlyButtonTokens.horizontalPadding,
              vertical: ButlerlyButtonTokens.verticalPadding,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: selected ? Colors.white : colors.primaryText,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ButlerlyStatusFilter extends StatelessWidget {
  const ButlerlyStatusFilter({
    required this.value,
    required this.label,
    required this.anyLabel,
    required this.onChanged,
    super.key,
  });

  final TransactionStatus? value;
  final String label;
  final String anyLabel;
  final ValueChanged<TransactionStatus?> onChanged;

  @override
  Widget build(BuildContext context) => ButlerlySelectField<TransactionStatus>(
    label: label,
    value: value,
    entries: [
      DropdownMenuEntry(
        value: TransactionStatus.active,
        label: context.l10n.text('active'),
      ),
      DropdownMenuEntry(
        value: TransactionStatus.archived,
        label: context.l10n.text('archived'),
      ),
    ],
    onChanged: onChanged,
    onClear: value == null ? null : () => onChanged(null),
    clearTooltip: anyLabel,
  );
}

class ButlerlyDateRangeFilter extends StatelessWidget {
  const ButlerlyDateRangeFilter({
    required this.from,
    required this.to,
    required this.fromLabel,
    required this.toLabel,
    required this.formatDate,
    required this.onFromChanged,
    required this.onToChanged,
    super.key,
  });
  final DateTime? from;
  final DateTime? to;
  final String fromLabel;
  final String toLabel;
  final String Function(DateTime) formatDate;
  final ValueChanged<DateTime?> onFromChanged;
  final ValueChanged<DateTime?> onToChanged;

  Future<void> _pick(BuildContext context, {required bool isFrom}) async {
    final firstDate = isFrom ? DateTime(2000) : (from ?? DateTime(2000));
    final lastDate = DateTime.now();
    var selected = (isFrom ? from : to) ?? lastDate;
    if (selected.isBefore(firstDate)) selected = firstDate;
    if (selected.isAfter(lastDate)) selected = lastDate;

    final value = await showButlerlyDatePicker(
      context: context,
      title: isFrom ? fromLabel : toLabel,
      cancelLabel: context.l10n.text('cancel'),
      doneLabel: context.l10n.text('done'),
      initialDate: selected,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (value != null) (isFrom ? onFromChanged : onToChanged)(value);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          onPressed: () => _pick(context, isFrom: true),
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(from == null ? fromLabel : formatDate(from!)),
        ),
      ),
      const SizedBox(width: ButlerlySpacing.compact),
      Expanded(
        child: OutlinedButton.icon(
          onPressed: () => _pick(context, isFrom: false),
          icon: const Icon(Icons.event_outlined),
          label: Text(to == null ? toLabel : formatDate(to!)),
        ),
      ),
    ],
  );
}

class ButlerlyReviewFilter extends StatelessWidget {
  const ButlerlyReviewFilter({
    required this.value,
    required this.label,
    required this.onChanged,
    super.key,
  });
  final bool? value;
  final String label;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
    activeThumbColor: Theme.of(context).colorScheme.onPrimary,
    activeTrackColor: Theme.of(context).colorScheme.primary,
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: value == true,
    onChanged: (next) => onChanged(next ? true : null),
  );
}

class ButlerlyTagPicker extends StatefulWidget {
  const ButlerlyTagPicker({
    required this.tags,
    required this.masterData,
    required this.selected,
    required this.onChanged,
    this.onCreate,
    required this.searchLabel,
    required this.createLabel,
    super.key,
  });
  final List<Tag> tags;
  final TransactionMasterData masterData;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final VoidCallback? onCreate;
  final String searchLabel;
  final String createLabel;

  @override
  State<ButlerlyTagPicker> createState() => _ButlerlyTagPickerState();
}

class ButlerlyReadOnlyTagList extends StatelessWidget {
  const ButlerlyReadOnlyTagList({
    required this.tagIds,
    required this.masterData,
    required this.label,
    required this.unavailableLabel,
    this.compact = false,
    this.maxVisible,
    super.key,
  });
  final Iterable<String> tagIds;
  final TransactionMasterData masterData;
  final String label;
  final String unavailableLabel;
  final bool compact;
  final int? maxVisible;

  @override
  Widget build(BuildContext context) {
    final labels = tagIds
        .map((id) => masterData.tagName(id) ?? unavailableLabel)
        .toList();
    final visible = maxVisible == null
        ? labels
        : labels.take(maxVisible!).toList();
    return Semantics(
      label: label,
      value: labels.isEmpty ? unavailableLabel : labels.join(', '),
      child: labels.isEmpty
          ? Text(unavailableLabel)
          : Wrap(
              spacing: compact ? 4 : 8,
              runSpacing: compact ? 2 : 4,
              children: [
                for (final item in visible)
                  Chip(
                    label: Text(item),
                    visualDensity: compact ? VisualDensity.compact : null,
                  ),
                if (visible.length < labels.length)
                  Chip(label: Text('+${labels.length - visible.length}')),
              ],
            ),
    );
  }
}

class _ButlerlyTagPickerState extends State<ButlerlyTagPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final tags = widget.tags.where((tag) => tag.status == TagStatus.active);
    final visible = tags.where((tag) {
      if (widget.selected.contains(tag.id.value)) return false;
      final label = widget.masterData.tagName(tag.id.value) ?? tag.name;
      return _query.trim().isEmpty ||
          label.toLowerCase().contains(_query.trim().toLowerCase());
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.onCreate == null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(widget.createLabel),
          ),
        if (widget.selected.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final id in widget.selected)
                InputChip(
                  label: Text(widget.masterData.tagName(id) ?? id),
                  tooltip: context.l10n.text('removeTag'),
                  onDeleted: () {
                    final next = {...widget.selected}..remove(id);
                    widget.onChanged(next);
                  },
                ),
            ],
          ),
        if (widget.selected.isNotEmpty)
          const SizedBox(height: ButlerlySpacing.small),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final tag in visible)
              FilterChip(
                label: Text(
                  widget.masterData.tagName(tag.id.value) ?? tag.name,
                ),
                selected: widget.selected.contains(tag.id.value),
                onSelected: (isSelected) {
                  final next = {...widget.selected};
                  if (isSelected) {
                    next.add(tag.id.value);
                  } else {
                    next.remove(tag.id.value);
                  }
                  widget.onChanged(next);
                },
              ),
            if (widget.onCreate != null)
              ActionChip(
                label: Text(widget.createLabel),
                avatar: const Icon(Icons.add),
                onPressed: widget.onCreate,
              ),
          ],
        ),
        if (widget.tags.length > 8) ...[
          const SizedBox(height: ButlerlySpacing.small),
          TextField(
            inputFormatters: AppLockWorkspace.textInputFormatters(context),
            decoration: InputDecoration(
              labelText: widget.searchLabel,
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ],
      ],
    );
  }
}
