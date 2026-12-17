import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/components/butlerly_compact_section_selector.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_inner_card.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/foundation/presentation/transaction_change_notifier.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';

bool _sameStringValues(Iterable<String> left, Iterable<String> right) {
  final leftValues = left.toSet();
  final rightValues = right.toSet();
  return leftValues.length == rightValues.length &&
      leftValues.containsAll(rightValues);
}

class MasterDataPage extends StatefulWidget {
  const MasterDataPage({super.key});

  @override
  State<MasterDataPage> createState() => _MasterDataPageState();
}

class _MasterDataPageState extends State<MasterDataPage> {
  late Future<_MasterData> _data;
  String? _languageCode;
  int _sectionIndex = 0;

  FinanceServices? get _finance => services.isRegistered<FinanceServices>()
      ? services<FinanceServices>()
      : null;

  @override
  void initState() {
    super.initState();
    _data = Future.value(const _MasterData([], [], [], {}, {}));
    workspaceRestoreChanges.addListener(_refresh);
  }

  @override
  void dispose() {
    workspaceRestoreChanges.removeListener(_refresh);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = Localizations.localeOf(context).languageCode;
    if (_languageCode == languageCode) return;
    _languageCode = languageCode;
    _data = _load(languageCode);
  }

  Future<_MasterData> _load(String languageCode) async {
    final finance = _finance;
    if (finance == null) return const _MasterData([], [], [], {}, {});
    final locale = languageCode == 'zh' ? 'zh-Hans' : languageCode;
    final results = await Future.wait([
      finance.listCategories(),
      finance.listTags(),
      finance.listMerchants(),
      finance.loadMasterTranslations(masterType: 'category', locale: locale),
      finance.loadMasterTranslations(masterType: 'category', locale: 'en'),
      finance.loadMasterTranslations(masterType: 'tag', locale: locale),
      finance.loadMasterTranslations(masterType: 'tag', locale: 'en'),
    ]);
    final categories = results[0];
    final tags = results[1];
    final merchants = results[2];
    if (categories is! ApplicationSuccess<List<Category>> ||
        tags is! ApplicationSuccess<List<Tag>> ||
        merchants is! ApplicationSuccess<List<Merchant>>) {
      throw StateError('Master data could not be loaded.');
    }
    Map<String, String> labelsAt(int index) => switch (results[index]) {
      ApplicationSuccess<Map<String, String>>(:final value) => value,
      _ => const <String, String>{},
    };
    return _MasterData(
      categories.value,
      tags.value,
      merchants.value,
      {...labelsAt(4), ...labelsAt(3)},
      {...labelsAt(6), ...labelsAt(5)},
    );
  }

  void _refresh() {
    if (!mounted) return;
    final data = _load(_languageCode ?? 'en');
    setState(() {
      _data = data;
    });
  }

  bool _accepted<T>(ApplicationResult<T> result) {
    if (result is ApplicationSuccess<T>) return true;
    if (!mounted) return false;
    ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
    return false;
  }

  void _showSuccess(String key) {
    if (mounted) ButlerlyToast.success(context, context.l10n.text(key));
  }

  Future<void> _editExisting(Object value) async {
    final finance = _finance;
    if (finance == null) return;
    if (value is Merchant) {
      await _editMerchant(value);
      return;
    }
    final currentName = switch (value) {
      Category(:final name) => name,
      Tag(:final name) => name,
      _ => throw ArgumentError.value(value, 'value'),
    };
    final labelKey = switch (value) {
      Category() => 'categoryName',
      Tag() => 'tagName',
      _ => throw ArgumentError.value(value, 'value'),
    };
    final name = await _editSheet(
      context,
      title: context.l10n.text('edit'),
      labelKey: labelKey,
      initial: currentName,
    );
    if (name == null || !mounted) return;

    if (value is Category) {
      final parent = value.parentId == null ? null : await _chooseParent();
      if (!mounted || (value.parentId != null && parent == null)) return;
      if (name == value.name && parent == value.parentId) return;
      final saved = await finance.saveCategory(
        Category(
          id: value.id,
          name: name,
          origin: value.origin,
          parentId: parent,
          status: value.status,
        ),
      );
      if (!_accepted(saved)) return;
      _showSuccess(
        value.parentId == null
            ? 'categoryUpdatedSuccess'
            : 'subcategoryUpdatedSuccess',
      );
    } else if (value is Tag) {
      if (name == value.name) return;
      final saved = await finance.saveTag(
        Tag(id: value.id, name: name, status: value.status),
      );
      if (!_accepted(saved)) return;
      _showSuccess('tagUpdatedSuccess');
    }
    if (mounted) _refresh();
  }

  Future<void> _editMerchant(Merchant merchant) async {
    final finance = _finance;
    if (finance == null) return;
    final sourceResult = await finance.listPaymentSources();
    if (!mounted) return;
    if (sourceResult is! ApplicationSuccess<List<PaymentSource>>) {
      _accepted(sourceResult);
      return;
    }
    final draft = await showButlerlyBottomSheet<_MerchantDraft>(
      context: context,
      builder: (_) => _MerchantEditorSheet(
        merchant: merchant,
        sources: sourceResult.value,
        finance: finance,
        onAliasesChanged: _refresh,
      ),
    );
    if (!mounted || draft == null) return;
    if (draft.name == merchant.name &&
        _sameStringValues(
          draft.aliases,
          merchant.aliases
              .where((value) => value.paymentSourceId == null)
              .map((value) => value.alias),
        ) &&
        _sameStringValues(
          draft.patterns,
          merchant.normalizationPatterns.map((value) => value.pattern),
        )) {
      return;
    }
    final update = finance.updateMerchantMatchingConfiguration;
    if (update == null) return;
    final result = await update(
      merchant: Merchant(
        id: merchant.id,
        name: merchant.isBuiltIn ? merchant.name : draft.name,
        status: merchant.status,
        rawName: merchant.rawName,
        defaultCategoryId: merchant.defaultCategoryId,
        defaultSubcategoryId: merchant.defaultSubcategoryId,
        isBuiltIn: merchant.isBuiltIn,
        aliases: merchant.aliases,
        normalizationPatterns: merchant.normalizationPatterns,
      ),
      aliases: draft.aliases,
      patterns: draft.patterns,
    );
    if (!_accepted(result)) return;
    _showSuccess('merchantUpdatedSuccess');
    if (mounted) _refresh();
  }

  Future<void> _add() async {
    final index = _sectionIndex;
    final titleKey = switch (index) {
      0 => 'addCategory',
      1 => 'addSubcategory',
      2 => 'addTagManagement',
      3 => 'addMerchant',
      _ => 'add',
    };
    final labelKey = switch (index) {
      0 => 'categoryName',
      1 => 'subcategoryName',
      2 => 'tagName',
      3 => 'merchantName',
      _ => 'name',
    };
    final result = await _editSheet(
      context,
      title: context.l10n.text(titleKey),
      labelKey: labelKey,
    );
    if (result == null || !mounted) return;
    final finance = _finance;
    if (finance == null) return;

    if (index == 2) {
      final saved = await finance.saveTag(
        Tag(
          id: TagId('user.tag.${DateTime.now().microsecondsSinceEpoch}'),
          name: result,
        ),
      );
      if (!_accepted(saved)) return;
      _showSuccess('tagCreatedSuccess');
    } else if (index == 3) {
      final saved = await finance.saveMerchant(
        Merchant(
          id: MerchantId(
            'user.merchant.${DateTime.now().microsecondsSinceEpoch}',
          ),
          name: result,
          rawName: result,
        ),
      );
      if (!_accepted(saved)) return;
      _showSuccess('merchantCreatedSuccess');
    } else {
      final parent = index == 1 ? await _chooseParent() : null;
      if (!mounted || (index == 1 && parent == null)) return;
      final saved = await finance.saveCategory(
        Category(
          id: CategoryId(
            'user.category.${DateTime.now().microsecondsSinceEpoch}',
          ),
          name: result,
          origin: CategoryOrigin.user,
          parentId: parent,
        ),
      );
      if (!_accepted(saved)) return;
      _showSuccess(
        index == 0 ? 'categoryCreatedSuccess' : 'subcategoryCreatedSuccess',
      );
    }
    if (mounted) _refresh();
  }

  Future<CategoryId?> _chooseParent() async {
    final data = await _data;
    if (!mounted) return null;
    final roots = data.categories
        .where(
          (value) =>
              value.parentId == null && value.status == CategoryStatus.active,
        )
        .toList();
    return showButlerlyBottomSheet<CategoryId>(
      context: context,
      builder: (context) => ButlerlySheet(
        key: const ValueKey('master-data-parent-sheet'),
        title: Text(context.l10n.text('parentCategory')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < roots.length; index++) ...[
              if (Theme.of(context).brightness == Brightness.dark && index > 0)
                const SizedBox(height: ButlerlySpacing.compact),
              ButlerlySheetChoiceTile(
                onTap: () => Navigator.pop(context, roots[index].id),
                child: Text(data.categoryLabel(roots[index])),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<String?> _editSheet(
    BuildContext context, {
    required String title,
    required String labelKey,
    String? initial,
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showButlerlyBottomSheet<String>(
      context: context,
      builder: (context) => ButlerlySheet(
        key: const ValueKey('master-data-edit-sheet'),
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: context.l10n.text(labelKey)),
          onSubmitted: (_) => Navigator.pop(context, controller.text.trim()),
        ),
        actions: [
          ButlerlyCancelButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(context.l10n.text('save')),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    return result?.trim().isEmpty == true ? null : result?.trim();
  }

  @override
  Widget build(BuildContext context) {
    final desktop =
        effectiveButlerlyLayoutMode(
          context,
          MediaQuery.sizeOf(context).width,
        ) ==
        ButlerlyLayoutMode.wide;
    return ButlerlyPage(
      title: context.l10n.text('masterData'),
      fullWidth: desktop,
      pinnedSpacing: ButlerlyPinnedPageSpacing.tightHeader,
      actions: [
        ButlerlyHeaderAddButton(
          buttonKey: const ValueKey('master-data-add'),
          closeToHelp: true,
          label: context.l10n.text('add'),
          onPressed: _add,
        ),
      ],
      pinnedHeader: ButlerlyCompactSectionSelector(
        labels: [
          context.l10n.text('categories'),
          context.l10n.text('subcategories'),
          context.l10n.text('tags'),
          context.l10n.text('merchants'),
        ],
        selectedIndex: _sectionIndex,
        onSelected: (index) => setState(() => _sectionIndex = index),
      ),
      children: [
        FutureBuilder<_MasterData>(
          future: _data,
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
            final data = snapshot.requireData;
            return _MasterDataList(
              desktop: desktop,
              index: _sectionIndex,
              data: data,
              onChanged: _refresh,
              finance: _finance,
              onEdit: _editExisting,
            );
          },
        ),
        const SizedBox(height: ButlerlySpacing.structural),
      ],
    );
  }
}

final class _MasterData {
  const _MasterData(
    this.categories,
    this.tags,
    this.merchants,
    this.categoryLabels,
    this.tagLabels,
  );

  final List<Category> categories;
  final List<Tag> tags;
  final List<Merchant> merchants;
  final Map<String, String> categoryLabels;
  final Map<String, String> tagLabels;

  String categoryLabel(Category value) =>
      categoryLabels[value.id.value] ?? value.name;

  String tagLabel(Tag value) => tagLabels[value.id.value] ?? value.name;
}

class _MasterDataList extends StatelessWidget {
  const _MasterDataList({
    required this.desktop,
    required this.index,
    required this.data,
    required this.onChanged,
    required this.finance,
    required this.onEdit,
  });

  final bool desktop;
  final int index;
  final _MasterData data;
  final VoidCallback onChanged;
  final FinanceServices? finance;
  final Future<void> Function(Object value) onEdit;

  void _showFailure(BuildContext context) {
    if (!context.mounted) return;
    ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
  }

  @override
  Widget build(BuildContext context) {
    if (index == 2) {
      return _ListCard(
        desktop: desktop,
        children: [
          for (final tag in data.tags)
            _Row(
              desktop: desktop,
              title: data.tagLabel(tag),
              origin: tag.id.value.startsWith('tag.')
                  ? context.l10n.text('builtin')
                  : context.l10n.text('user'),
              active: tag.status == TagStatus.active,
              onEdit: tag.id.value.startsWith('tag.')
                  ? null
                  : () => onEdit(tag),
              onToggle: finance == null
                  ? null
                  : () async {
                      final saved = await finance!.saveTag(
                        tag.status == TagStatus.active
                            ? tag.archive()
                            : Tag(id: tag.id, name: tag.name),
                      );
                      if (!context.mounted) return;
                      if (saved is ApplicationSuccess<Tag>) {
                        onChanged();
                        ButlerlyToast.success(
                          context,
                          context.l10n.text(
                            tag.status == TagStatus.active
                                ? 'tagArchivedSuccess'
                                : 'tagReactivatedSuccess',
                          ),
                        );
                      } else {
                        _showFailure(context);
                      }
                    },
            ),
        ],
      );
    }

    if (index == 3) {
      return _ListCard(
        desktop: desktop,
        children: [
          for (final merchant in data.merchants)
            _Row(
              desktop: desktop,
              title: merchant.name,
              origin: merchant.isBuiltIn
                  ? context.l10n.text('builtin')
                  : context.l10n.text('user'),
              active: merchant.status == MerchantStatus.active,
              onEdit: () => onEdit(merchant),
              onToggle: finance == null
                  ? null
                  : () async {
                      final saved = await finance!.saveMerchant(
                        merchant.status == MerchantStatus.active
                            ? merchant.archive()
                            : Merchant(
                                id: merchant.id,
                                name: merchant.name,
                                rawName: merchant.rawName,
                                defaultCategoryId: merchant.defaultCategoryId,
                                defaultSubcategoryId:
                                    merchant.defaultSubcategoryId,
                                isBuiltIn: merchant.isBuiltIn,
                              ),
                      );
                      if (!context.mounted) return;
                      if (saved is ApplicationSuccess<Merchant>) {
                        onChanged();
                        ButlerlyToast.success(
                          context,
                          context.l10n.text(
                            merchant.status == MerchantStatus.active
                                ? 'merchantArchivedSuccess'
                                : 'merchantReactivatedSuccess',
                          ),
                        );
                      } else {
                        _showFailure(context);
                      }
                    },
            ),
        ],
      );
    }

    final values = data.categories.where(
      (category) =>
          index == 0 ? category.parentId == null : category.parentId != null,
    );
    return _ListCard(
      desktop: desktop,
      children: [
        for (final category in values)
          _Row(
            desktop: desktop,
            title: data.categoryLabel(category),
            subtitle: index == 1
                ? data.categories
                      .where((parent) => parent.id == category.parentId)
                      .map(data.categoryLabel)
                      .firstOrNull
                : '${data.categories.where((child) => child.parentId == category.id).length} ${context.l10n.text('subcategories').toLowerCase()}',
            origin: category.origin == CategoryOrigin.system
                ? context.l10n.text('builtin')
                : context.l10n.text('user'),
            active: category.status == CategoryStatus.active,
            onEdit: category.origin == CategoryOrigin.user
                ? () => onEdit(category)
                : null,
            onToggle: finance == null
                ? null
                : () async {
                    final saved = await finance!.saveCategory(
                      category.status == CategoryStatus.active
                          ? category.archive()
                          : Category(
                              id: category.id,
                              name: category.name,
                              origin: category.origin,
                              parentId: category.parentId,
                            ),
                    );
                    if (!context.mounted) return;
                    if (saved is ApplicationSuccess<Category>) {
                      onChanged();
                      ButlerlyToast.success(
                        context,
                        context.l10n.text(
                          category.status == CategoryStatus.active
                              ? index == 0
                                    ? 'categoryArchivedSuccess'
                                    : 'subcategoryArchivedSuccess'
                              : index == 0
                              ? 'categoryReactivatedSuccess'
                              : 'subcategoryReactivatedSuccess',
                        ),
                      );
                    } else {
                      _showFailure(context);
                    }
                  },
          ),
      ],
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.children, required this.desktop});

  final List<Widget> children;
  final bool desktop;

  static const double minimumTableWidth = 800;
  static const double originWidth = 112;
  static const double statusWidth = 112;
  static const double actionsWidth = 116;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return ButlerlyEmptyState(
        icon: Icons.folder_open_outlined,
        title: context.l10n.text('noMasterData'),
        message: context.l10n.text('masterDataSubtitle'),
      );
    }
    if (!desktop) {
      return ButlerlyCard(
        padding: EdgeInsets.zero,
        child: ButlerlySeparatedList(children: children),
      );
    }
    return ButlerlyCard(
      padding: const EdgeInsets.all(ButlerlySpacing.cardGap),
      child: ButlerlyDesktopInnerCard(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final table = Column(
              key: const ValueKey('desktop-master-data-table'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(flex: 3, child: _heading(context, 'name')),
                    Expanded(
                      flex: 3,
                      child: _heading(context, 'masterDataTableDetails'),
                    ),
                    SizedBox(
                      width: originWidth,
                      child: _heading(context, 'origin'),
                    ),
                    SizedBox(
                      width: statusWidth,
                      child: _heading(context, 'status'),
                    ),
                    SizedBox(
                      width: actionsWidth,
                      child: _heading(
                        context,
                        'masterDataTableActions',
                        align: TextAlign.end,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: ButlerlyTableTokens.headerToRowsGap),
                _divider(context),
                for (final child in children) ...[child, _divider(context)],
              ],
            );
            if (constraints.maxWidth >= minimumTableWidth) return table;
            return SingleChildScrollView(
              key: const ValueKey('desktop-master-data-horizontal-scroll'),
              scrollDirection: Axis.horizontal,
              child: SizedBox(width: minimumTableWidth, child: table),
            );
          },
        ),
      ),
    );
  }

  Widget _heading(
    BuildContext context,
    String key, {
    TextAlign align = TextAlign.start,
  }) => Text(
    context.l10n.text(key),
    style: ButlerlyTableTokens.headerTextStyle(context),
    textAlign: align,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );

  Widget _divider(BuildContext context) => Divider(
    height: ButlerlyTableTokens.dividerThickness,
    thickness: ButlerlyTableTokens.dividerThickness,
    color: ButlerlyTableTokens.dividerColor(context),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.desktop,
    required this.title,
    required this.origin,
    required this.active,
    required this.onToggle,
    this.onEdit,
    this.subtitle,
  });

  final bool desktop;
  final String title;
  final String? subtitle;
  final String origin;
  final bool active;
  final VoidCallback? onToggle;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => desktop
      ? _desktopRow(context)
      : ListTile(
          title: Text(title),
          subtitle: Text(
            [
              ?subtitle,
              origin,
              if (!active) context.l10n.text('archived'),
            ].join(' · '),
          ),
          trailing: onToggle == null && onEdit == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onEdit != null)
                      IconButton(
                        tooltip: context.l10n.text('edit'),
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: onEdit,
                      ),
                    if (onToggle != null)
                      IconButton(
                        tooltip: context.l10n.text(
                          active ? 'deactivate' : 'reactivate',
                        ),
                        icon: Icon(
                          active
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: onToggle,
                      ),
                  ],
                ),
        );

  Widget _desktopRow(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      vertical: ButlerlyTableTokens.rowVerticalPadding,
    ),
    child: Row(
      children: [
        Expanded(
          flex: 3,
          child: Text(
            title,
            style: ButlerlyTypography.denseRowTitle(
              Theme.of(context).textTheme.bodyMedium ?? const TextStyle(),
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
        Expanded(
          flex: 3,
          child: Text(
            subtitle ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(width: _ListCard.originWidth, child: Text(origin)),
        SizedBox(
          width: _ListCard.statusWidth,
          child: Text(
            context.l10n.text(active ? 'active' : 'archived'),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        SizedBox(
          width: _ListCard.actionsWidth,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (onEdit != null)
                ButlerlyDesktopTableIconAction(
                  icon: Icons.edit_outlined,
                  tooltip: context.l10n.text('edit'),
                  onPressed: onEdit,
                ),
              if (onEdit != null && onToggle != null)
                const SizedBox(width: ButlerlySpacing.small),
              if (onToggle != null)
                ButlerlyDesktopTableIconAction(
                  icon: active
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  tooltip: context.l10n.text(
                    active ? 'deactivate' : 'reactivate',
                  ),
                  onPressed: onToggle,
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

final class _MerchantDraft {
  const _MerchantDraft({
    required this.name,
    required this.aliases,
    required this.patterns,
  });

  final String name;
  final List<String> aliases;
  final List<String> patterns;
}

class _MerchantEditorSheet extends StatefulWidget {
  const _MerchantEditorSheet({
    required this.merchant,
    required this.sources,
    required this.finance,
    required this.onAliasesChanged,
  });

  final Merchant merchant;
  final List<PaymentSource> sources;
  final FinanceServices finance;
  final VoidCallback onAliasesChanged;

  @override
  State<_MerchantEditorSheet> createState() => _MerchantEditorSheetState();
}

class _MerchantEditorSheetState extends State<_MerchantEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _aliases;
  late final TextEditingController _patterns;
  late List<MerchantAlias> _scopedAliases;
  var _aliasBusy = false;

  @override
  void initState() {
    super.initState();
    _scopedAliases = widget.merchant.aliases
        .where((alias) => alias.paymentSourceId != null)
        .toList();
    _name = TextEditingController(text: widget.merchant.name);
    _aliases = TextEditingController(
      text: widget.merchant.aliases
          .where((value) => value.paymentSourceId == null)
          .map((value) => value.alias)
          .join('\n'),
    );
    _patterns = TextEditingController(
      text: widget.merchant.normalizationPatterns
          .map((value) => value.pattern)
          .join('\n'),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _aliases.dispose();
    _patterns.dispose();
    super.dispose();
  }

  List<String> _lines(String value) => value
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toSet()
      .toList(growable: false);

  String _sourceLabel(PaymentSourceId? id) {
    final source = widget.sources.where((value) => value.id == id).firstOrNull;
    if (source == null) return context.l10n.text('merchantAliasMissingSource');
    return source.lastFour == null
        ? source.name
        : '${source.name} ••••${source.lastFour}';
  }

  Future<void> _reloadAliases() async {
    final list = widget.finance.listMerchantAliases;
    if (list == null) return;
    final result = await list(widget.merchant.id.value);
    if (!mounted) return;
    if (result case ApplicationSuccess<List<MerchantAlias>>(:final value)) {
      setState(() {
        _scopedAliases = value
            .where((alias) => alias.paymentSourceId != null)
            .toList();
      });
      widget.onAliasesChanged();
    } else {
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
    }
  }

  Future<void> _changeAlias(MerchantAlias? existing) async {
    final save = widget.finance.saveMerchantAlias;
    if (save == null || _aliasBusy) return;
    final controller = TextEditingController(text: existing?.alias);
    var source = existing?.paymentSourceId;
    final result = await showButlerlyBottomSheet<(String, PaymentSourceId)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => ButlerlySheet(
          title: Text(context.l10n.text('merchantScopedAliases')),
          content: Column(
            children: [
              TextField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: context.l10n.text('merchantAliasDescriptor'),
                ),
              ),
              if (existing != null)
                Text(_sourceLabel(source))
              else
                DropdownButtonFormField<PaymentSourceId>(
                  initialValue: source,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.l10n.text('paymentSource'),
                  ),
                  items: [
                    for (final value in widget.sources)
                      if (value.status == PaymentSourceStatus.active)
                        DropdownMenuItem(
                          value: value.id,
                          child: Text(_sourceLabel(value.id)),
                        ),
                  ],
                  onChanged: (value) => setSheetState(() => source = value),
                ),
              Text(context.l10n.text('merchantAliasFutureOnly')),
            ],
          ),
          actions: [
            ButlerlyCancelButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.text('cancel')),
            ),
            FilledButton(
              onPressed: () {
                final selected = source;
                if (selected == null ||
                    normalizeMerchantName(controller.text).isEmpty) {
                  return;
                }
                Navigator.pop(context, (controller.text.trim(), selected));
              },
              child: Text(context.l10n.text('save')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (!mounted || result == null || _aliasBusy) return;
    setState(() => _aliasBusy = true);
    final saved = await save(
      id:
          existing?.id.value ??
          'user.merchant-alias.${DateTime.now().microsecondsSinceEpoch}',
      merchantId: widget.merchant.id.value,
      alias: result.$1,
      paymentSourceId: result.$2,
    );
    if (!mounted) return;
    if (saved is ApplicationSuccess<MerchantAlias>) {
      await _reloadAliases();
    } else {
      ButlerlyToast.transientError(
        context,
        context.l10n.text('merchantAliasSaveFailed'),
      );
    }
    if (mounted) setState(() => _aliasBusy = false);
  }

  Future<void> _removeAlias(MerchantAlias alias) async {
    final remove = widget.finance.deleteMerchantAlias;
    if (remove == null || _aliasBusy) return;
    final confirmed = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(context.l10n.text('remove')),
        content: Text(
          '${alias.alias}\n${context.l10n.text('merchantAliasFutureOnly')}',
        ),
        actions: [
          ButlerlyCancelButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.text('confirm')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _aliasBusy) return;
    setState(() => _aliasBusy = true);
    final result = await remove(alias.id.value);
    if (!mounted) return;
    if (result is ApplicationSuccess<void>) {
      await _reloadAliases();
    } else {
      ButlerlyToast.transientError(context, context.l10n.text('dataPreserved'));
    }
    if (mounted) setState(() => _aliasBusy = false);
  }

  @override
  Widget build(BuildContext context) => ButlerlySheet(
    key: const ValueKey('master-data-edit-sheet'),
    title: Text(context.l10n.text('editMerchant')),
    content: Column(
      children: [
        TextField(
          controller: _name,
          enabled: !widget.merchant.isBuiltIn,
          decoration: InputDecoration(
            labelText: context.l10n.text('merchantName'),
          ),
        ),
        TextField(
          controller: _aliases,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: context.l10n.text('merchantAliases'),
            helperText: context.l10n.text('merchantAliasesBody'),
          ),
        ),
        const SizedBox(height: ButlerlySpacing.standard),
        Text(context.l10n.text('merchantScopedAliases')),
        Text(context.l10n.text('merchantAliasFutureOnly')),
        for (final alias in _scopedAliases)
          ListTile(
            title: Text(alias.alias),
            subtitle: Text(
              '${_sourceLabel(alias.paymentSourceId)} · '
              '${context.l10n.text('merchantAliasProvenance_${alias.provenance.name}')}',
            ),
            trailing: Wrap(
              children: [
                IconButton(
                  tooltip: context.l10n.text('edit'),
                  onPressed: _aliasBusy ? null : () => _changeAlias(alias),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: context.l10n.text('remove'),
                  onPressed: _aliasBusy ? null : () => _removeAlias(alias),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: _aliasBusy ? null : () => _changeAlias(null),
          icon: const Icon(Icons.add),
          label: Text(context.l10n.text('add')),
        ),
        TextField(
          controller: _patterns,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: context.l10n.text('merchantNormalizationPatterns'),
            helperText: context.l10n.text('merchantNormalizationPatternsBody'),
          ),
        ),
      ],
    ),
    actions: [
      ButlerlyCancelButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.text('cancel')),
      ),
      FilledButton(
        onPressed: () {
          final name = _name.text.trim();
          if (name.isEmpty) return;
          Navigator.pop(
            context,
            _MerchantDraft(
              name: name,
              aliases: _lines(_aliases.text),
              patterns: _lines(_patterns.text),
            ),
          );
        },
        child: Text(context.l10n.text('save')),
      ),
    ],
  );
}
