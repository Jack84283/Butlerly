import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/design_system/components/butlerly_payment_source_icon.dart';
import 'package:butlerly/features/foundation/presentation/payment_source_display.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

/// Presentation-only lookup data for transaction master-data references.
///
/// Transaction DTOs intentionally carry stable foreign keys. Screens use this
/// model to resolve those keys without bypassing the application layer.
final class TransactionMasterData {
  const TransactionMasterData({
    this.merchantNames = const {},
    this.merchantCategoryIds = const {},
    this.categoryNames = const {},
    this.categoryParentIds = const {},
    this.tagNames = const {},
    this.paymentSourceNames = const {},
    this.paymentSourceMarks = const {},
    this.compactPaymentSourceNames = const {},
  });

  final Map<String, String> merchantNames;
  final Map<String, String> merchantCategoryIds;
  final Map<String, String> categoryNames;
  final Map<String, String?> categoryParentIds;
  final Map<String, String> tagNames;
  final Map<String, String> paymentSourceNames;
  final Map<String, String> paymentSourceMarks;
  final Map<String, String> compactPaymentSourceNames;

  String? merchantName(String? id) => id == null ? null : merchantNames[id];

  String? merchantCategoryId(String? id) =>
      id == null ? null : merchantCategoryIds[id];

  String? categoryName(String? id) => id == null ? null : categoryNames[id];

  String? subcategoryName(String? id) => id == null ? null : categoryNames[id];

  String? categoryParentId(String? id) =>
      id == null ? null : categoryParentIds[id];

  String? tagName(String id) => tagNames[id];

  String? paymentSourceName(String? id) =>
      id == null ? null : paymentSourceNames[id];

  String? paymentSourceMark(String? id) =>
      id == null ? null : paymentSourceMarks[id];

  String? summary(TransactionDto transaction) {
    final labels = <String>[
      ?merchantName(transaction.merchantId),
      if (categoryParentId(transaction.categoryId) case final parentId?)
        ?categoryName(parentId),
      if (categoryName(transaction.categoryId) case final categoryName?
          when categoryName != categoryNameForParent(transaction.categoryId))
        categoryName,
      ...transaction.tagIds.map(tagName).whereType<String>(),
    ];
    return labels.isEmpty ? null : labels.join(' • ');
  }

  String? categoryNameForParent(String? id) =>
      categoryName(categoryParentId(id));

  static TransactionMasterData fromEntities({
    required List<Merchant> merchants,
    required List<Category> categories,
    required List<Tag> tags,
    List<PaymentSource> paymentSources = const [],
    required Map<String, String> categoryLabels,
    required Map<String, String> tagLabels,
    Map<String, String> englishCategoryLabels = const {},
    Map<String, String> englishTagLabels = const {},
    required String languageCode,
  }) => TransactionMasterData(
    merchantNames: {for (final value in merchants) value.id.value: value.name},
    merchantCategoryIds: {
      for (final value in merchants)
        if (value.defaultCategoryId != null ||
            value.defaultSubcategoryId != null)
          value.id.value:
              (value.defaultCategoryId ?? value.defaultSubcategoryId)!.value,
    },
    categoryNames: {
      for (final value in categories)
        value.id.value:
            categoryLabels[value.id.value] ??
            englishCategoryLabels[value.id.value] ??
            value.name,
    },
    categoryParentIds: {
      for (final value in categories) value.id.value: value.parentId?.value,
    },
    tagNames: {
      for (final value in tags)
        value.id.value:
            tagLabels[value.id.value] ??
            englishTagLabels[value.id.value] ??
            value.name,
    },
    paymentSourceNames: {
      for (final value in paymentSources)
        value.id.value: paymentSourceDisplayLabel(value),
    },
    compactPaymentSourceNames: compactPaymentSourceLabels(paymentSources),
    paymentSourceMarks: {
      for (final value in paymentSources) value.id.value: paymentMarkFor(value),
    },
  );

  static Future<TransactionMasterData> load(
    FinanceServices finance, {
    String languageCode = 'en',
  }) async {
    final merchantsResult = await finance.listMerchants();
    final categoriesResult = await finance.listCategories();
    final tagsResult = await finance.listTags();
    final paymentSourcesResult = await finance.listPaymentSources();

    final merchants = switch (merchantsResult) {
      ApplicationSuccess<List<Merchant>>(:final value) => value,
      _ => const <Merchant>[],
    };
    final categories = switch (categoriesResult) {
      ApplicationSuccess<List<Category>>(:final value) => value,
      _ => const <Category>[],
    };
    final tags = switch (tagsResult) {
      ApplicationSuccess<List<Tag>>(:final value) => value,
      _ => const <Tag>[],
    };
    final paymentSources = switch (paymentSourcesResult) {
      ApplicationSuccess<List<PaymentSource>>(:final value) => value,
      _ => const <PaymentSource>[],
    };
    final translations = await Future.wait([
      finance.loadMasterTranslations(
        masterType: 'category',
        locale: languageCode == 'zh' ? 'zh-Hans' : languageCode,
      ),
      finance.loadMasterTranslations(masterType: 'category', locale: 'en'),
      finance.loadMasterTranslations(
        masterType: 'tag',
        locale: languageCode == 'zh' ? 'zh-Hans' : languageCode,
      ),
      finance.loadMasterTranslations(masterType: 'tag', locale: 'en'),
    ]);
    Map<String, String> labelsAt(int index) => switch (translations[index]) {
      ApplicationSuccess<Map<String, String>>(:final value) => value,
      _ => const <String, String>{},
    };

    return fromEntities(
      merchants: merchants,
      categories: categories,
      tags: tags,
      paymentSources: paymentSources,
      categoryLabels: labelsAt(0),
      tagLabels: labelsAt(2),
      englishCategoryLabels: labelsAt(1),
      englishTagLabels: labelsAt(3),
      languageCode: languageCode,
    );
  }
}

/// Canonical presentation snapshot shared by transaction workflows.
/// It contains retrieval results and localized labels, while selection state
/// remains owned by the consuming page.
final class TransactionMasterDataSnapshot {
  const TransactionMasterDataSnapshot({
    required this.presentation,
    required this.merchants,
    required this.categories,
    required this.tags,
    required this.paymentSources,
  });

  final TransactionMasterData presentation;
  final List<Merchant> merchants;
  final List<Category> categories;
  final List<Tag> tags;
  final List<PaymentSource> paymentSources;
}

final class TransactionMasterDataProvider {
  const TransactionMasterDataProvider(this.finance);

  final FinanceServices finance;

  Future<TransactionMasterDataSnapshot> load({
    String languageCode = 'en',
  }) async {
    final results = await Future.wait([
      finance.listMerchants(),
      finance.listCategories(),
      finance.listTags(),
      finance.listPaymentSources(),
      finance.loadMasterTranslations(
        masterType: 'category',
        locale: languageCode == 'zh' ? 'zh-Hans' : languageCode,
      ),
      finance.loadMasterTranslations(
        masterType: 'tag',
        locale: languageCode == 'zh' ? 'zh-Hans' : languageCode,
      ),
    ]);
    if (results[1] is! ApplicationSuccess<List<Category>>) {
      throw const TransactionMasterDataLoadException();
    }
    List<T> valueOf<T>(int index) => switch (results[index]) {
      ApplicationSuccess<List<T>>(:final value) => value,
      _ => const <Never>[] as List<T>,
    };
    final paymentSources = valueOf<PaymentSource>(3);
    return TransactionMasterDataSnapshot(
      presentation: TransactionMasterData.fromEntities(
        merchants: valueOf<Merchant>(0),
        categories: valueOf<Category>(1),
        tags: valueOf<Tag>(2),
        paymentSources: paymentSources,
        categoryLabels: results[4] is ApplicationSuccess<Map<String, String>>
            ? (results[4] as ApplicationSuccess<Map<String, String>>).value
            : const {},
        tagLabels: results[5] is ApplicationSuccess<Map<String, String>>
            ? (results[5] as ApplicationSuccess<Map<String, String>>).value
            : const {},
        languageCode: languageCode,
      ),
      merchants: valueOf<Merchant>(0),
      categories: valueOf<Category>(1),
      tags: valueOf<Tag>(2),
      paymentSources: paymentSources,
    );
  }
}

final class TransactionMasterDataLoadException implements Exception {
  const TransactionMasterDataLoadException();
}
