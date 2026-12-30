import 'dart:async';

import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/category/butlerly_category_identity.dart';
import 'package:butlerly/design_system/components/butlerly_budget_scope_icon.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_desktop_panel_footer.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_controls.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/budgets/application/budget_change_notifier.dart';
import 'package:butlerly/features/budgets/application/budget_suggestions.dart';
import 'package:butlerly/features/desktop/presentation/desktop_transaction_detail_split_view.dart';
import 'package:butlerly/features/foundation/presentation/transaction_change_notifier.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// User-managed monthly spending limits. Suggestions and utilization must
/// come from canonical normalized analysis, never raw transaction row totals.
class BudgetsPage extends StatefulWidget {
  const BudgetsPage({super.key});

  @override
  State<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends State<BudgetsPage> {
  late final ManageBudgets? _management =
      services.isRegistered<FinanceServices>()
      ? services<FinanceServices>().manageBudgets
      : null;
  Future<List<Budget>> _budgets = Future.value(const <Budget>[]);
  String? _loadedLanguageCode;
  TransactionMasterData? _masterData;
  List<Category> _categories = const [];
  List<Merchant> _merchants = const [];
  String? _error;
  Widget? _desktopEditor;
  bool _creationRouteHandled = false;

  @override
  void initState() {
    super.initState();
    workspaceRestoreChanges.addListener(_onWorkspaceRestored);
  }

  @override
  void dispose() {
    workspaceRestoreChanges.removeListener(_onWorkspaceRestored);
    super.dispose();
  }

  void _onWorkspaceRestored() {
    if (!mounted) return;
    // Cached scope names and editor selections may refer to previous rows.
    _masterData = null;
    _categories = const [];
    _merchants = const [];
    _desktopEditor = null;
    _refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = Localizations.localeOf(context).languageCode;
    if (_loadedLanguageCode != languageCode) {
      _loadedLanguageCode = languageCode;
      _masterData = null;
      _budgets = _load();
    }
    if (_creationRouteHandled ||
        GoRouterState.of(context).uri.queryParameters['create'] != 'true') {
      return;
    }
    _creationRouteHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _budgets.catchError((Object _) => <Budget>[]);
      if (mounted) _edit();
    });
  }

  Future<List<Budget>> _load() async {
    if (_management == null) return [];
    if (_masterData == null && services.isRegistered<FinanceServices>()) {
      final finance = services<FinanceServices>();
      _masterData = await TransactionMasterData.load(
        finance,
        languageCode: _loadedLanguageCode ?? 'en',
      );
      final categoriesResult = await finance.listCategories();
      final merchantsResult = await finance.listMerchants();
      if (categoriesResult is ApplicationSuccess<List<Category>>) {
        _categories = categoriesResult.value;
      }
      if (merchantsResult is ApplicationSuccess<List<Merchant>>) {
        _merchants = merchantsResult.value;
      }
    }
    final result = await _management.list();
    if (result is ApplicationSuccess<List<Budget>>) return result.value;
    throw StateError('Monthly budgets could not be loaded.');
  }

  void _refresh() {
    setState(() {
      _error = null;
      _budgets = _load();
    });
  }

  String _scopeLabel(String scope) => switch (scope) {
    'overall' => context.l10n.text('budgetOverall'),
    'category' => context.l10n.text('budgetCategory'),
    'subcategory' => context.l10n.text('budgetSubcategory'),
    'merchant' => context.l10n.text('budgetMerchant'),
    _ => scope,
  };

  Widget _budgetIcon(Budget budget) {
    final id = budget.scopeId;
    if (id != null &&
        (budget.scope == 'category' || budget.scope == 'subcategory')) {
      final categoryId = budget.scope == 'subcategory'
          ? _masterData?.categoryParentId(id) ?? id
          : id;
      if (ButlerlyCategoryIdentity.forBuiltInId(categoryId) != null) {
        return ButlerlyCategoryIcon(categoryId: categoryId);
      }
    }
    return ButlerlyBudgetScopeIcon(scope: budget.scope);
  }

  String _displayName(Budget budget) {
    if (budget.scopeId == null) return _scopeLabel(budget.scope);
    if (budget.scope == 'merchant') {
      return _masterData?.merchantName(budget.scopeId) ?? budget.scopeId ?? '';
    }
    return _masterData?.categoryName(budget.scopeId) ?? budget.scopeId!;
  }

  Future<void> _edit({Budget? existing}) async {
    if (_management == null) return;
    final masterData = _masterData;
    var scope = existing?.scope ?? 'overall';
    String? scopeId = existing?.scopeId;
    String? selectedParentId = scope == 'subcategory'
        ? masterData?.categoryParentId(scopeId)
        : null;
    var currency = existing?.currency ?? 'USD';
    String? suggestionMessage;
    var amountText = existing?.amount ?? '';
    try {
      final desktop =
          effectiveButlerlyLayoutMode(
            context,
            MediaQuery.sizeOf(context).width,
          ) ==
          ButlerlyLayoutMode.wide;
      final completion = Completer<Budget?>();
      Widget editor(BuildContext dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final form = SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: ButlerlySpacing.standard),
                DropdownButtonFormField<String>(
                  initialValue: scope,
                  decoration: InputDecoration(
                    labelText: context.l10n.text('budgetScope'),
                  ),
                  items: [
                    for (final value in const [
                      'overall',
                      'category',
                      'subcategory',
                      'merchant',
                    ])
                      DropdownMenuItem(
                        value: value,
                        child: Text(_scopeLabel(value)),
                      ),
                  ],
                  onChanged: (value) => setDialogState(() {
                    scope = value ?? scope;
                    scopeId = null;
                    selectedParentId = null;
                  }),
                ),
                if (scope == 'category') ...[
                  const SizedBox(height: ButlerlySpacing.standard),
                  ButlerlyCategorySelector(
                    key: const ValueKey('budget-category-selector'),
                    categories: _categories,
                    masterData: masterData ?? const TransactionMasterData(),
                    value: scopeId,
                    label: context.l10n.text('budgetCategory'),
                    clearLabel: context.l10n.text('clear'),
                    onChanged: (value) => setDialogState(() => scopeId = value),
                  ),
                ],
                if (scope == 'subcategory') ...[
                  const SizedBox(height: ButlerlySpacing.standard),
                  ButlerlyCategorySelector(
                    key: const ValueKey('budget-parent-category-selector'),
                    categories: _categories,
                    masterData: masterData ?? const TransactionMasterData(),
                    value: selectedParentId,
                    label: context.l10n.text('budgetCategory'),
                    clearLabel: context.l10n.text('clear'),
                    onChanged: (value) => setDialogState(() {
                      selectedParentId = value;
                      scopeId = null;
                    }),
                  ),
                  const SizedBox(height: ButlerlySpacing.standard),
                  ButlerlySubcategorySelector(
                    key: const ValueKey('budget-subcategory-selector'),
                    categories: _categories,
                    masterData: masterData ?? const TransactionMasterData(),
                    parentId: selectedParentId,
                    value: scopeId,
                    label: context.l10n.text('budgetSubcategory'),
                    clearLabel: context.l10n.text('clear'),
                    onChanged: (value) => setDialogState(() => scopeId = value),
                  ),
                ],
                if (scope == 'merchant') ...[
                  const SizedBox(height: ButlerlySpacing.standard),
                  ButlerlyMerchantSelector(
                    key: const ValueKey('budget-merchant-selector'),
                    merchants: _merchants,
                    value: scopeId,
                    label: context.l10n.text('budgetMerchant'),
                    clearLabel: context.l10n.text('clear'),
                    onChanged: (value) => setDialogState(() => scopeId = value),
                  ),
                ],
                const SizedBox(height: ButlerlySpacing.standard),
                DropdownButtonFormField<String>(
                  initialValue: currency,
                  decoration: InputDecoration(
                    labelText: context.l10n.text('budgetCurrency'),
                  ),
                  items: [
                    for (final value in const [
                      'USD',
                      'CNY',
                      'EUR',
                      'GBP',
                      'JPY',
                    ])
                      DropdownMenuItem(value: value, child: Text(value)),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => currency = value ?? currency),
                ),
                if (suggestionMessage != null) Text(suggestionMessage!),
                const SizedBox(height: ButlerlySpacing.standard),
                TextFormField(
                  inputFormatters: AppLockWorkspace.textInputFormatters(
                    context,
                  ),
                  key: ValueKey('budget-amount-$amountText'),
                  initialValue: amountText,
                  onChanged: (value) => amountText = value,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: context.l10n.text('budgetAmount'),
                  ),
                ),
              ],
            ),
          );
          final actions = <Widget>[
            TextButton(
              onPressed: !services.isRegistered<FinanceServices>()
                  ? null
                  : () async {
                      setDialogState(() => suggestionMessage = null);
                      final suggestion = await suggestMonthlyBudget(
                        finance: services<FinanceServices>(),
                        scope: scope,
                        scopeId: scopeId,
                        currency: currency,
                      );
                      if (!dialogContext.mounted) return;
                      setDialogState(() {
                        if (suggestion == null) {
                          suggestionMessage = context.l10n.text(
                            'budgetSuggestionUnavailable',
                          );
                        } else {
                          amountText = suggestion.amount;
                          suggestionMessage = context.l10n.text(
                            'budgetSuggestionPreview',
                          );
                        }
                      });
                    },
              child: Text(context.l10n.text('budgetSuggest')),
            ),
            ButlerlyCancelButton(
              onPressed: () {
                if (desktop) {
                  if (!completion.isCompleted) completion.complete(null);
                } else {
                  Navigator.pop(dialogContext);
                }
              },
              child: Text(context.l10n.text('cancel')),
            ),
            FilledButton(
              onPressed: () {
                final number = num.tryParse(amountText.trim());
                if (number == null ||
                    !number.isFinite ||
                    number <= 0 ||
                    (scope != 'overall' && scopeId == null)) {
                  return;
                }
                final budget = Budget(
                  id:
                      existing?.id ??
                      DateTime.now().microsecondsSinceEpoch.toString(),
                  scope: scope,
                  scopeId: scope == 'overall' ? null : scopeId,
                  currency: currency,
                  amount: amountText.trim(),
                );
                if (desktop) {
                  if (!completion.isCompleted) completion.complete(budget);
                } else {
                  Navigator.pop(dialogContext, budget);
                }
              },
              child: Text(context.l10n.text('save')),
            ),
          ];
          if (desktop) {
            return Scaffold(
              key: const ValueKey('desktop-budget-editor-panel'),
              appBar: AppBar(
                leading: ButlerlyPanelCloseButton(
                  buttonKey: const ValueKey('budget-editor-close'),
                  onPressed: () {
                    if (!completion.isCompleted) completion.complete(null);
                  },
                ),
                title: Text(context.l10n.text('budgetEdit')),
                actions: const [ButlerlyContextHelpButton(articleId: 'ch-15')],
              ),
              body: Padding(
                padding: const EdgeInsets.all(ButlerlySpacing.standard),
                child: form,
              ),
              bottomNavigationBar: ButlerlyDesktopPanelFooter(
                child: ButlerlyButtonBar(
                  alignment: ButlerlyButtonBarAlignment.end,
                  density: ButlerlyButtonBarDensity.compact,
                  spacing: ButlerlyButtonBarSpacing.none,
                  children: actions,
                ),
              ),
            );
          }
          return ButlerlySheet(
            title: Text(context.l10n.text('budgetEdit')),
            content: form,
            actions: actions,
          );
        },
      );
      final Future<Budget?> result;
      if (desktop) {
        setState(() {
          _desktopEditor = editor(context);
        });
        result = completion.future;
      } else {
        result = showButlerlyBottomSheet<Budget>(
          context: context,
          builder: editor,
        );
      }
      final submitted = await result;
      if (desktop && mounted) {
        setState(() => _desktopEditor = null);
      }
      if (submitted == null) return;
      if (existing != null &&
          submitted.scope == existing.scope &&
          submitted.scopeId == existing.scopeId &&
          submitted.currency == existing.currency &&
          submitted.amount == existing.amount) {
        return;
      }
      final saved = await _management.save(submitted);
      if (saved is! ApplicationSuccess<bool>) {
        throw StateError('Monthly budget could not be saved.');
      }
      notifyBudgetsChanged();
      if (mounted) {
        _refresh();
        ButlerlyToast.success(
          context,
          context.l10n.text(
            existing == null ? 'budgetCreatedSuccess' : 'budgetUpdatedSuccess',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.text('budgetSaveFailure'));
      }
    }
  }

  Future<void> _remove(Budget budget) async {
    try {
      final result = await _management?.remove(budget.id);
      if (result is! ApplicationSuccess<bool>) {
        throw StateError('Monthly budget could not be deleted.');
      }
      notifyBudgetsChanged();
      if (mounted) {
        _refresh();
        ButlerlyToast.success(
          context,
          context.l10n.text('budgetDeletedSuccess'),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.text('budgetSaveFailure'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktop =
        effectiveButlerlyLayoutMode(
          context,
          MediaQuery.sizeOf(context).width,
        ) ==
        ButlerlyLayoutMode.wide;
    final page = ButlerlyPage(
      title: context.l10n.text('budgets'),
      fullWidth: desktop,
      pinnedSpacing: ButlerlyPinnedPageSpacing.tightHeader,
      leading: IconButton(
        key: const ValueKey('budgets-back'),
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () =>
            context.canPop() ? context.pop() : context.go('/settings'),
      ),
      actions: [
        if (_management != null)
          ButlerlyHeaderAddButton(
            buttonKey: const ValueKey('budget-add'),
            closeToHelp: true,
            label: context.l10n.text('add'),
            onPressed: () => _edit(),
          ),
      ],
      children: [
        if (_management == null)
          Center(child: Text(context.l10n.text('localStorageUnavailable')))
        else
          FutureBuilder<List<Budget>>(
            future: _budgets,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return ButlerlyErrorState(
                  title: context.l10n.text('budgetSaveFailure'),
                  message: context.l10n.text('tryAgain'),
                  preserved: context.l10n.text('dataPreserved'),
                  actionLabel: context.l10n.text('tryAgain'),
                  onAction: _refresh,
                );
              }
              if (!snapshot.hasData) {
                return const ButlerlyLoadingState();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.text('budgetsMonthlyDescription'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: ButlerlySpacing.standard),
                  if (_error != null) Text(_error!),
                  if (snapshot.data!.isEmpty)
                    ButlerlyEmptyState(
                      icon: Icons.savings_outlined,
                      title: context.l10n.text('budgetsEmpty'),
                      message: context.l10n.text('budgetsMonthlyDescription'),
                    ),
                  for (final budget in snapshot.data!) ...[
                    ButlerlyCard(
                      onTap: () => _edit(existing: budget),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: _budgetIcon(budget),
                        title: Text(_displayName(budget)),
                        subtitle: Text(
                          '${_scopeLabel(budget.scope)} · ${budget.currency} ${budget.amount}',
                          style: const TextStyle(
                            fontFeatures:
                                ButlerlyTypography.financialAmountFeatures,
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: context.l10n.text('delete'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _remove(budget),
                        ),
                      ),
                    ),
                    const SizedBox(height: ButlerlySpacing.cardGap),
                  ],
                ],
              );
            },
          ),
        const SizedBox(height: ButlerlySpacing.structural),
      ],
    );
    return desktop
        ? DesktopTransactionDetailSplitView(
            results: page,
            detail: _desktopEditor,
          )
        : page;
  }
}
