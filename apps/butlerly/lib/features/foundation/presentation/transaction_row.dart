import 'package:butlerly/design_system/category/butlerly_category_identity.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/tokens/butlerly_category_colors.dart';
import 'package:butlerly/features/foundation/presentation/transaction_date_label.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/finance_formatters.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';

/// Canonical transaction-row presentation used across Butlerly.
///
/// Screens provide the transaction, resolved master data, and interaction
/// affordances. This component owns the semantic mapping from transaction data
/// to the visual row so title, amount, metadata, state, and fallbacks cannot
/// drift between Home, Transactions, Search, and Review. Surface-specific
/// density choices such as tag visibility remain explicit inputs.
class TransactionRow extends StatelessWidget {
  const TransactionRow({
    required this.transaction,
    required this.onTap,
    this.masterData = const TransactionMasterData(),
    this.categoryColorId,
    this.paymentSourceNames = const {},
    this.missingCategoryLabel,
    this.showDate = false,
    this.showTags = false,
    this.supportingContent,
    this.possibleDuplicate = false,
    this.possibleDuplicateLabel,
    this.onPossibleDuplicateTap,
    this.selectionControl,
    this.showNavigationIndicator = false,
    this.showCategoryPill = false,
    this.compactMoney = false,
    this.compactSpacing = false,
    this.variant = ButlerlyTransactionRowVariant.standard,
    super.key,
  });

  final TransactionDto transaction;
  final TransactionMasterData masterData;
  final ButlerlyCategoryColorId? categoryColorId;
  final Map<String, String> paymentSourceNames;
  final String? missingCategoryLabel;
  final bool showDate;
  final bool showTags;
  final Widget? supportingContent;
  final bool possibleDuplicate;
  final String? possibleDuplicateLabel;
  final VoidCallback? onPossibleDuplicateTap;
  final Widget? selectionControl;
  final VoidCallback onTap;
  final bool showNavigationIndicator;
  final bool showCategoryPill;
  final bool compactMoney;
  final bool compactSpacing;
  final ButlerlyTransactionRowVariant variant;

  @override
  Widget build(BuildContext context) {
    final categoryId = transaction.categoryId;
    final subcategoryId = transaction.subcategoryId;
    final legacyParentId = subcategoryId == null
        ? masterData.categoryParentId(categoryId)
        : null;
    final effectiveCategoryId = legacyParentId ?? categoryId;
    final effectiveSubcategoryId =
        subcategoryId ?? (legacyParentId == null ? null : categoryId);
    final iconCategoryId =
        effectiveCategoryId != null &&
            ButlerlyCategoryIdentity.forBuiltInId(effectiveCategoryId) != null
        ? effectiveCategoryId
        : null;
    final category = masterData.categoryName(effectiveCategoryId);
    final subcategory = masterData.categoryName(effectiveSubcategoryId);
    final source = transaction.paymentSourceId == null
        ? null
        : masterData.paymentSourceName(transaction.paymentSourceId) ??
              paymentSourceNames[transaction.paymentSourceId!];
    final sourceLabel = source == null || source.trim().isEmpty
        ? null
        : source.trim();
    final tags = showTags
        ? transaction.tagIds
              .map(masterData.tagName)
              .whereType<String>()
              .map((value) => value.trim())
              .where((value) => value.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    final unsignedAmount = transaction.amount.replaceFirst(
      RegExp(r'^[+-]'),
      '',
    );
    return ButlerlyRecordRow(
      title: transactionRowTitle(context, transaction, masterData),
      amount: compactMoney
          ? localizedCompactMoney(context, unsignedAmount, transaction.currency)
          : localizedTransactionAmount(context, unsignedAmount),
      currency: compactMoney ? '' : transaction.currency,
      amountIncludesCurrency: compactMoney,
      categoryId:
          iconCategoryId ??
          (categoryColorId == null ? null : effectiveCategoryId),
      categoryColorId: categoryColorId,
      categoryLabel: category ?? missingCategoryLabel ?? '',
      subcategoryLabel: subcategory,
      paymentSource: sourceLabel,
      compactPaymentSource: masterData.compactPaymentSourceNames[
        transaction.paymentSourceId
      ],
      paymentSourceMark: sourceLabel == null
          ? null
          : masterData.paymentSourceMark(transaction.paymentSourceId),
      tags: tags,
      supportingContent: supportingContent,
      meta: showDate
          ? transactionDateLabel(
              transaction,
              pendingLabel: context.l10n.text('datePending'),
              locale: Localizations.localeOf(context).toLanguageTag(),
            )
          : null,
      showDate: showDate,
      isIncome: transaction.direction == TransactionDirection.income.name,
      needsReview: transaction.reviewState == 'needsReview',
      possibleDuplicate: possibleDuplicate,
      possibleDuplicateLabel: possibleDuplicateLabel,
      onPossibleDuplicateTap: onPossibleDuplicateTap,
      selectionControl: selectionControl,
      onTap: onTap,
      showNavigationIndicator: showNavigationIndicator,
      showCategoryPill: showCategoryPill,
      compactSpacing: compactSpacing,
      variant: variant,
    );
  }
}

/// Single title policy for transaction rows.
///
/// Merchant is the preferred human-readable identity. Imported/manual text is
/// retained as a fallback when no merchant master-data reference is available.
String transactionRowTitle(
  BuildContext context,
  TransactionDto transaction,
  TransactionMasterData masterData,
) {
  for (final candidate in [
    masterData.merchantName(transaction.merchantId),
    transaction.description,
    transaction.rawCounterparty,
  ]) {
    if (candidate != null && candidate.trim().isNotEmpty) {
      return candidate.trim();
    }
  }
  return context.l10n.text('untitledTransaction');
}
