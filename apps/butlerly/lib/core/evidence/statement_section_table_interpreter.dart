import 'package:intl/number_symbols_data.dart';

import 'ocr_contract.dart';

/// A row in a card statement's explicitly labeled transaction table.
final class StatementSectionTableRow {
  const StatementSectionTableRow({
    required this.originalText,
    required this.description,
    required this.amount,
    required this.date,
    this.postingDate,
    this.section,
    this.pageIndex,
    required this.currency,
    required this.direction,
    required this.confidence,
    required this.sourceObservationIndexes,
  });

  final String originalText;
  final String? description, amount, currency, direction;
  final DateTime? date, postingDate;
  final String? section;
  final int? pageIndex;
  final double confidence;
  final List<int> sourceObservationIndexes;
}

/// Present only when a transaction table has recognisable section boundaries.
/// Never merges narrative, rewards or fee observations into transaction rows.
final class StatementSectionTableResult {
  const StatementSectionTableResult({
    required this.rows,
    required this.regionsDetected,
    required this.ignoredObservationCount,
  });

  final List<StatementSectionTableRow> rows;
  final int regionsDetected, ignoredObservationCount;
}

/// A layout-aware alternative for credit-card statements containing separate
/// Purchases and Payments/Credits tables alongside unrelated page sections.
/// It uses OCR geometry and section headings, not bank-specific pixel offsets.
abstract final class StatementSectionTableInterpreter {
  static final _section = RegExp(
    r'(?:^|:\s*)(PAYMENTS\s+AND\s+CREDITS|PURCHASES|FEES\s+CHARGED|'
    r'INTEREST\s+CHARGED|FEES\s+AND\s+INTEREST\s+CHARGED)\s*$',
    caseSensitive: false,
  );
  static final _stop = RegExp(
    r'^(?:INTEREST\s+CHARGE\s+CALCULATION|ACCOUNT\s+SUMMARY)\b',
    caseSensitive: false,
  );
  static final _header = RegExp(
    r'^(?:TRANS\.?\s*DATE|DATE|AMOUNT|PAYMENTS\s+AND\s+CREDITS|'
    r'PURCHASES|TRANSACTIONS|VISIT\s+)',
    caseSensitive: false,
  );
  static final _shortDate = RegExp(r'^\s*(\d{1,2})/(\d{1,2})(?!\d)');
  static final _amount = RegExp(
    r'(?<!\d)([+−-]?\s*\$?\s*\d+(?:,\d{3})*\.\d{2})(?!\d)',
  );

  static final _fullWidthHeader = RegExp(
    r'\b(?:sale|transaction|purchase)\s+date\b.*\bpost(?:ing)?\s+date\b',
    caseSensitive: false,
    dotAll: true,
  );
  static final _sectionLabel = RegExp(
    r'^(payments(?:\s*,?\s+credits\s+and\s+adjustments|\s+and\s+credits)?|'
    r'(?:other\s+)?credits(?:\s+and\s+adjustments)?|adjustments|'
    r'(?:standard\s+)?purchases|fees(?:\s+and\s+interest)?\s+charged|interest\s+charged)$',
    caseSensitive: false,
  );
  static final _creditSection = RegExp(
    r'^(?:payments|(?:other\s+)?credits|adjustments)\b',
  );
  static const _chargeSections = {'fees charged', 'interest charged'};
  static const _combinedCharges = 'fees and interest charged';

  static String _rowSection(String section, String description) {
    if (section != _combinedCharges) return section;
    return switch ((
      RegExp(r'\bfees?\b', caseSensitive: false).hasMatch(description),
      RegExp(r'\binterest\b', caseSensitive: false).hasMatch(description),
    )) {
      (true, false) => 'fees charged',
      (false, true) => 'interest charged',
      _ => section,
    };
  }

  static final _summaryLabel = RegExp(
    r'^(?:cardholder\s+summary|account\s+summary|(?:(?:statement|account)\s+(?:total\s+)?)?new\s+charges|total\b|'
    r'page\s+\d|days\s+in\s+billing|(?:20\d{2}\s+totals\s+)?year.to.date|'
    r'(?:previous|opening|closing|new|statement)\s+balance|(?:minimum\s+)?payment\s+due)',
    caseSensitive: false,
  );
  static final _summarySection = RegExp(
    r'^(?:account|cardholder)\s+summary\b',
    caseSensitive: false,
  );
  static final _summaryDescription = RegExp(
    r'^(?:(?:previous|opening|closing|new|statement)\s+balance|'
    r'(?:(?:statement|account|cardholder)\s+(?:total\s+)?)?new\s+charges|'
    r'(?:account|cardholder)\s+summary|'
    r'total\s+(?:fees|interest|purchases|payments|credits)(?:\s+for\s+this\s+period)?|'
    r'(?:20\d{2}\s+totals\s+)?year.to.date|'
    r'(?:minimum\s+)?payment\s+due|days\s+in\s+billing\s+cycle)\b',
    caseSensitive: false,
  );
  static final _terminalLabel = RegExp(
    r'^(?:interest\s+charge\s+calculation|APR|annual\s+percentage\s+rate|balance\s+subject\s+to\s+interest)\b',
    caseSensitive: false,
  );
  static final _leadingDate = RegExp(
    r'^\s*(\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[/\-]\d{1,2}(?:[/\-]\d{2,4})?)\b',
  );
  static final currencyCodePattern =
      '(?:${{...currencyFractionDigits.keys, ...numberFormatSymbols.values.map((value) => value.DEF_CURRENCY_CODE)}.join('|')})';
  static final _trailingAmount = RegExp(
    r'(?:^|\s)((?:[-−+(]\s*)?(?:(?:'
    '$currencyCodePattern|'
    r'US\$|CA\$|AU\$|[$€£])\s*)?\d+(?:,\d{3})*\.\d{2}(?:\s*(?:\)|[-−]|CR(?:EDIT)?|DR|DEBIT))?(?:\s+'
    '$currencyCodePattern'
    r')?)\s*$',
    caseSensitive: false,
  );
  static String? _amountSignEvidence(String? amount) => amount?.replaceFirst(
    RegExp(
      r'\s+'
      '$currencyCodePattern\$',
      caseSensitive: false,
    ),
    '',
  );

  static final _saleLabel = RegExp(
    r'^(?:sale|transaction|purchase)(?:\s+date)?$',
    caseSensitive: false,
  );
  static final _newChargesLabel = RegExp(
    r'^(?:(statement|account)\s+(?:total\s+)?)?new\s+charges\b\s*:?\s*',
    caseSensitive: false,
  );
  static final _summaryAmount = RegExp(
    r'^(?:(?:[A-Z]{3}|US\$|CA\$|AU\$|[$€£])\s*)?(\d+(?:,\d{3})*\.\d{2})$',
    caseSensitive: false,
  );

  /// Links the summary label to its amount by baseline and page, independently
  /// of row grouping in the transaction table.
  static List<
    ({String amount, String evidence, int pageIndex, bool? statementWide})
  >
  reportedNewCharges(Iterable<OcrObservation> cells) {
    final observations = cells.toList();
    final summaries =
        <
          ({String amount, String evidence, int pageIndex, bool? statementWide})
        >[];
    for (final label in observations) {
      final text = label.text.trim();
      final match = _newChargesLabel.firstMatch(text);
      if (match == null) continue;
      final heading = observations
          .where(
            (cell) =>
                cell.pageIndex == label.pageIndex &&
                cell.top < label.top &&
                cell.left <= label.left + label.width &&
                label.left <= cell.left + cell.width &&
                _summarySection.hasMatch(cell.text.trim()),
          )
          .fold<OcrObservation?>(
            null,
            (nearest, candidate) =>
                nearest == null || candidate.top > nearest.top
                ? candidate
                : nearest,
          );
      final statementWide = match.group(1) != null
          ? true
          : switch (heading?.text.trim().toLowerCase()) {
              final text? => text.startsWith('account'),
              null => null,
            };
      final inlineAmount = _summaryAmount.firstMatch(text.substring(match.end));
      if (inlineAmount != null) {
        summaries.add((
          amount: inlineAmount.group(1)!,
          evidence: text,
          pageIndex: label.pageIndex,
          statementWide: statementWide,
        ));
        continue;
      }
      if (label.height <= 0) continue;
      final matches = observations
          .where(
            (value) =>
                value.pageIndex == label.pageIndex &&
                value.left >= label.left + label.width &&
                value.height > 0 &&
                ((value.top + value.height / 2) -
                            (label.top + label.height / 2))
                        .abs() <=
                    (value.height + label.height) / 2 &&
                _summaryAmount.hasMatch(value.text.trim()),
          )
          .toList();
      if (matches.length == 1) {
        final evidence = matches.single.text.trim();
        summaries.add((
          amount: _summaryAmount.firstMatch(evidence)!.group(1)!,
          evidence: evidence,
          pageIndex: label.pageIndex,
          statementWide: statementWide,
        ));
      }
    }
    return summaries;
  }

  static final _postingLabel = RegExp(
    r'^post(?:ing)?(?:\s+date)?$',
    caseSensitive: false,
  );

  static String? _classify(
    String description,
    String? amount,
    String? signedAmount,
    String section, {
    bool allowUnsignedCredit = false,
  }) {
    if (amount == null || section.isEmpty || section == _combinedCharges) {
      return null;
    }
    final signEvidence = _amountSignEvidence(signedAmount) ?? '';
    final negative = RegExp(
      r'^[-−(]|(?:[-−]|CR(?:EDIT)?)$',
      caseSensitive: false,
    ).hasMatch(signEvidence);
    final debit = RegExp(
      r'(?:DR|DEBIT)$',
      caseSensitive: false,
    ).hasMatch(signEvidence);
    final plus = signEvidence.startsWith('+');
    if ((debit || plus) && negative) return null;
    if (_chargeSections.contains(section)) return negative ? null : 'expense';
    final payments = _creditSection.hasMatch(section);
    final creditEvidence =
        negative || (payments && allowUnsignedCredit && !debit && !plus);
    final paymentDescription = RegExp(
      r'\b(?:AUTO\s*PAY|AUTO-PMT|CARD\s+(?:PYMT|PMT)|PAYMENT\s+RECEIVED|ONLINE\s+PAYMENT|PAYMENT\s+THANK\s+YOU)\b|^(?:PYMT|PMT)$',
      caseSensitive: false,
    ).hasMatch(description);
    if (RegExp(
      r'\b(?:(?:PAYMENT|PMT)\s+RETURN(?:ED)?|RETURN(?:ED)?\s+(?:PAYMENT|PMT))\b',
      caseSensitive: false,
    ).hasMatch(description)) {
      return null;
    }
    if (paymentDescription) {
      final reversal = RegExp(
        r'\b(?:RETURN(?:ED)?|REVERSAL|REVERSED|CHARGEBACK)\b',
        caseSensitive: false,
      ).hasMatch(description);
      return payments && creditEvidence && !reversal ? 'transfer' : null;
    }
    final refundDescription = RegExp(
      r'\b(?:REFUND|RETURN|MERCHANT\s+CREDIT)\b',
      caseSensitive: false,
    ).hasMatch(description);
    if (refundDescription) return creditEvidence ? 'refund' : null;
    if (RegExp(
      r'\b(?:promotional|statement|account)\s+credit\b',
      caseSensitive: false,
    ).hasMatch(description)) {
      return null;
    }
    return !negative && !payments ? 'expense' : null;
  }

  static bool hasSinglePurchaseScope(Iterable<OcrObservation> cells) {
    final pages = <int, List<OcrObservation>>{};
    for (final cell in cells) {
      pages.putIfAbsent(cell.pageIndex, () => []).add(cell);
    }
    for (final page in pages.values) {
      final end = page
          .where((cell) => _terminalLabel.hasMatch(cell.text.trim()))
          .map((cell) => cell.top)
          .fold<double>(double.infinity, (a, b) => a < b ? a : b);
      final purchases = page.where(
        (cell) =>
            cell.top < end &&
            RegExp(
              r'^(?:standard\s+)?purchases$',
              caseSensitive: false,
            ).hasMatch(cell.text.trim()),
      );
      if (purchases.length > 1) return false;
    }
    return true;
  }

  static bool isSectionBoundary(String text) =>
      _sectionLabel.hasMatch(text.trim()) ||
      _terminalLabel.hasMatch(text.trim());

  static final _singleDateHeader = RegExp(
    r'^\s*(sale|purchase|transaction|post|posting)\s+date\s+description\s+amount\s*$',
    caseSensitive: false,
  );

  static bool hasVisualDateHeader(
    String text,
    Iterable<OcrObservation> observations,
  ) =>
      _fullWidthHeader.hasMatch(text) ||
      observations.any((cell) => _singleDateHeader.hasMatch(cell.text)) ||
      (observations.any(
            (cell) =>
                cell.height > 0 &&
                cell.text.trim().toLowerCase() == 'description',
          ) &&
          observations.any(
            (cell) =>
                cell.height > 0 && cell.text.trim().toLowerCase() == 'amount',
          ) &&
          observations.any(
            (cell) =>
                cell.height > 0 &&
                (_saleLabel.hasMatch(cell.text.trim()) ||
                    _postingLabel.hasMatch(cell.text.trim())),
          )) ||
      RegExp(
        r'\b(?:sale|purchase|transaction)\s+post(?:ing)?\b',
        caseSensitive: false,
      ).hasMatch(text) ||
      (RegExp(
            r'\bstandard\s+purchases\b',
            caseSensitive: false,
          ).hasMatch(text) &&
          RegExp(
            r'\bpayments\s*,?\s*credits\s+and\s+adjustments\b',
            caseSensitive: false,
          ).hasMatch(text)) ||
      (observations.any(
            (value) =>
                value.height > 0 && _postingLabel.hasMatch(value.text.trim()),
          ) &&
          observations.any((value) => _saleLabel.hasMatch(value.text.trim())));

  /// Divides adjacent transaction tables at the gap between their headers.
  /// A separate rewards panel provides an outer boundary for a single table.
  static List<List<OcrObservation>> transactionBands(
    List<OcrObservation> observations,
  ) {
    final panels = <List<OcrObservation>>[[]];
    List<double> boundaries = [];
    final pages = observations.map((value) => value.pageIndex).toSet().toList()
      ..sort();
    for (final page in pages) {
      final cells = observations
          .where((value) => value.pageIndex == page)
          .toList();
      final amounts =
          cells
              .where(
                (value) =>
                    value.height > 0 &&
                    value.text.trim().toLowerCase() == 'amount',
              )
              .toList()
            ..sort((a, b) => a.left.compareTo(b.left));
      final descriptions = cells
          .where(
            (value) =>
                value.height > 0 &&
                value.text.trim().toLowerCase() == 'description',
          )
          .toList();
      final tableHeaders = amounts
          .where(
            (amount) => descriptions.any(
              (description) =>
                  description.left < amount.left &&
                  (description.top - amount.top).abs() <=
                      (description.height + amount.height) * 2,
            ),
          )
          .toList();
      if (tableHeaders.length == 1) boundaries = [];
      if (tableHeaders.length > 1) {
        boundaries = [
          for (var i = 1; i < tableHeaders.length; i++)
            if (descriptions
                    .where(
                      (description) =>
                          description.left >
                              tableHeaders[i - 1].left +
                                  tableHeaders[i - 1].width &&
                          description.left < tableHeaders[i].left,
                    )
                    .firstOrNull
                case final description?)
              _bandBoundary(cells, tableHeaders[i - 1], description),
        ];
      }
      final rightPanel = cells
          .where(
            (value) =>
                value.height > 0 &&
                RegExp(
                  r'^rewards?\s+summary$',
                  caseSensitive: false,
                ).hasMatch(value.text.trim()) &&
                (tableHeaders.lastOrNull?.left ?? double.infinity) < value.left,
          )
          .firstOrNull;
      while (panels.length <= boundaries.length) {
        panels.add([]);
      }
      for (final cell in cells) {
        if (rightPanel != null && cell.left >= rightPanel.left) continue;
        final band = boundaries.where((edge) => edge <= cell.left).length;
        panels[band].add(cell);
      }
    }
    return panels.where((panel) => panel.isNotEmpty).toList();
  }

  static double _bandBoundary(
    List<OcrObservation> cells,
    OcrObservation previousAmount,
    OcrObservation nextDescription,
  ) {
    final previousRight = previousAmount.left + previousAmount.width;
    final nextStart =
        cells
            .where(
              (value) =>
                  value.left >= previousRight &&
                  value.left < nextDescription.left &&
                  _saleLabel.hasMatch(value.text.trim()),
            )
            .firstOrNull
            ?.left ??
        nextDescription.left;
    return (previousRight + nextStart) / 2;
  }

  static bool hasTransactionSection(Iterable<OcrObservation> observations) =>
      observations.any((value) => _sectionLabel.hasMatch(value.text.trim()));

  /// Interprets section labels after the shared OCR geometry groups visual rows.
  /// The posting column is measured independently when its header is bounded.
  static StatementSectionTableResult? interpretVisualRows(
    String text,
    List<List<OcrObservation>> visualRows, {
    required DateTime? Function(String) resolveDate,
    required DateTime? Function(String, DateTime?) resolveSaleDate,
    required String? Function(String) resolveCurrency,
    required Set<OcrObservation> ambiguousGeometry,
    bool retainUnlabelledBand = false,
  }) {
    final labels = visualRows.expand((row) => row).toList();
    final postingHeaders = labels
        .where(
          (value) =>
              value.height > 0 && _postingLabel.hasMatch(value.text.trim()),
        )
        .toList();
    if (!hasVisualDateHeader(text, labels)) return null;
    if (!retainUnlabelledBand && !hasTransactionSection(labels)) {
      return null;
    }

    final rows = <StatementSectionTableRow>[];
    var sections = 0;
    var used = 0;
    int? page;
    double? descriptionColumn;
    var lastRowBottom = 0.0;
    String? lastSignedAmount;
    var lastRowDateHasNoColumn = false;
    double? postingColumn;
    double? saleColumn;
    double? amountColumn;
    String? singleDateColumn;
    String? section = retainUnlabelledBand ? '' : null;
    var terminal = false;
    for (final group in visualRows) {
      if (page != group.first.pageIndex) {
        page = group.first.pageIndex;
        final pageLabels = labels.where((cell) => cell.pageIndex == page);
        final inlineDateColumn = pageLabels
            .map(
              (cell) => _singleDateHeader
                  .firstMatch(cell.text)
                  ?.group(1)
                  ?.toLowerCase(),
            )
            .whereType<String>()
            .firstOrNull;
        final measuredSale = pageLabels
            .where(
              (cell) =>
                  cell.height > 0 && _saleLabel.hasMatch(cell.text.trim()),
            )
            .firstOrNull
            ?.left;
        final measuredPost = postingHeaders
            .where((cell) => cell.pageIndex == page)
            .firstOrNull
            ?.left;
        if (inlineDateColumn != null ||
            measuredSale != null ||
            measuredPost != null ||
            pageLabels.any((cell) => _fullWidthHeader.hasMatch(cell.text))) {
          singleDateColumn = inlineDateColumn;
          saleColumn = measuredSale;
          postingColumn = measuredPost;
        }
        amountColumn =
            labels
                .where(
                  (value) =>
                      value.pageIndex == page &&
                      value.height > 0 &&
                      value.text.trim().toLowerCase() == 'amount',
                )
                .firstOrNull
                ?.left ??
            amountColumn;
        descriptionColumn =
            labels
                .where(
                  (value) =>
                      value.pageIndex == page &&
                      value.height > 0 &&
                      value.text.trim().toLowerCase() == 'description',
                )
                .firstOrNull
                ?.left ??
            descriptionColumn;
        terminal = false;
        lastRowBottom = 0;
      }
      final cells = group
          .where(
            (cell) =>
                saleColumn == null ||
                cell.height == 0 ||
                cell.left + cell.width >= saleColumn - .005,
          )
          .toList();
      if (cells.isEmpty) continue;
      final original = cells.map((cell) => cell.text.trim()).join(' ');
      if (_terminalLabel.hasMatch(original)) terminal = true;
      if (terminal) continue;
      if (_sectionLabel.hasMatch(original)) {
        section = original.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        sections++;
        lastRowBottom = 0;
        continue;
      }
      if (_summarySection.hasMatch(original)) section = null;
      if (_summaryLabel.hasMatch(original) || section == null) {
        lastRowBottom = 0;
        continue;
      }
      final firstDate = _leadingDate.firstMatch(original);
      final afterFirst = firstDate == null
          ? original
          : original.substring(firstDate.end);
      final secondDate = _leadingDate.firstMatch(afterFirst);
      final body = secondDate == null
          ? afterFirst
          : afterFirst.substring(secondDate.end);
      final rightEdge = cells.last.left + cells.last.width;
      final amountCells = cells.where(
        (cell) =>
            amountColumn != null &&
            cell.left + cell.width >= amountColumn &&
            _summaryAmount.hasMatch(cell.text.trim()),
      );
      final amountMatch =
          amountCells.length > 1 ||
              (amountColumn != null && rightEdge < amountColumn)
          ? null
          : _trailingAmount.firstMatch(body);
      final description =
          (amountMatch == null ? body : body.substring(0, amountMatch.start))
              .trim();
      if (_summaryDescription.hasMatch(description) ||
          _terminalLabel.hasMatch(description)) {
        lastRowBottom = 0;
        continue;
      }
      final signedAmount = amountMatch?.group(1);
      final amount = signedAmount?.replaceAll(RegExp(r'[^\d.]'), '');
      if (amount != null && !RegExp(r'[1-9]').hasMatch(amount)) continue;
      final cell = cells.first;
      final descriptionAligned =
          cell.height > 0 &&
          descriptionColumn != null &&
          (cell.left - descriptionColumn).abs() <= cell.height;
      final wrappedGeometry =
          descriptionAligned &&
          cell.left - descriptionColumn >= cell.height / 2 &&
          (cell.top - lastRowBottom).abs() <= cell.height;
      final wrappedText =
          cell.height == 0 &&
          cell.top == lastRowBottom + 1 &&
          RegExp(r'^(?: {2,}|\t)').hasMatch(cell.text);
      // An aligned line can be a separate row with unreadable financial fields.
      if (firstDate == null &&
          lastRowBottom > 0 &&
          (wrappedGeometry || wrappedText) &&
          !cells.any(ambiguousGeometry.contains) &&
          (amount == null || rows.last.amount == null) &&
          RegExp(r'\p{L}', unicode: true).hasMatch(description)) {
        final previous = rows.removeLast();
        final combined = [
          if (previous.description != null) previous.description!,
          description,
        ].join(' ');
        final combinedAmount = previous.amount ?? amount;
        if (previous.amount == null && amount != null) {
          lastSignedAmount = signedAmount;
        }
        final combinedSection = _rowSection(section, combined);
        final updatedDirection = _classify(
          combined,
          combinedAmount,
          lastSignedAmount,
          combinedSection,
        );
        rows.add(
          StatementSectionTableRow(
            originalText: '${previous.originalText}\n$original',
            description: combined,
            amount: combinedAmount,
            date: updatedDirection == 'transfer' && lastRowDateHasNoColumn
                ? null
                : previous.date,
            postingDate: previous.postingDate,
            currency: amount == null
                ? previous.currency
                : resolveCurrency(signedAmount ?? ''),
            direction: updatedDirection,
            section: combinedSection,
            pageIndex: previous.pageIndex,
            confidence: previous.confidence,
            sourceObservationIndexes: [
              ...previous.sourceObservationIndexes,
              for (final value in cells) value.order,
            ],
          ),
        );
        used += cells.length;
        lastRowBottom = cell.top + cell.height;
        continue;
      }
      if (firstDate == null &&
          ((amountMatch == null && !descriptionAligned) ||
              section.isEmpty ||
              !RegExp(r'\p{L}', unicode: true).hasMatch(description))) {
        lastRowBottom = 0;
        continue;
      }
      final rowSection = _rowSection(section, description);
      final direction = _classify(
        description,
        amount,
        signedAmount,
        rowSection,
      );
      final singleDate = firstDate != null && secondDate == null;
      final measuredPosting = singleDateColumn != null
          ? singleDateColumn.startsWith('post')
          : postingColumn != null && cells.first.height > 0
          ? cells.first.left >= postingColumn - cells.first.height
          : saleColumn != null && cells.first.height > 0
          ? false
          : null;
      final textLine = cells.first.text;
      final textPosting =
          cells.first.height == 0 &&
          RegExp(r'^(?: {2,}|\t)').hasMatch(textLine);
      final textSale =
          cells.first.height == 0 &&
          RegExp(r'^(?: {2,}|\t)').hasMatch(afterFirst);
      final postingOnly = singleDate && (measuredPosting ?? textPosting);
      final ambiguousDate =
          singleDate &&
          direction == 'transfer' &&
          measuredPosting == null &&
          !textPosting &&
          !textSale;
      final posting = postingOnly
          ? resolveDate(firstDate.group(1)!)
          : secondDate == null
          ? null
          : resolveDate(secondDate.group(1)!);
      final first = firstDate == null || ambiguousDate || postingOnly
          ? null
          : resolveSaleDate(firstDate.group(1)!, posting);
      final uncertain = cells.any(ambiguousGeometry.contains);
      used += cells.length;
      lastRowBottom = cells.first.top + cells.first.height;
      lastSignedAmount = signedAmount;
      lastRowDateHasNoColumn =
          singleDate && measuredPosting == null && !textPosting && !textSale;
      rows.add(
        StatementSectionTableRow(
          originalText: original,
          section: rowSection,
          pageIndex: cells.first.pageIndex,
          description: description.isEmpty ? null : description,
          amount: uncertain ? null : amount,
          date: uncertain || postingOnly ? null : first,
          postingDate: uncertain ? null : posting,
          currency: resolveCurrency(signedAmount ?? ''),
          direction: uncertain ? null : direction,
          confidence:
              cells.map((cell) => cell.confidence).reduce((a, b) => a + b) /
              cells.length,
          sourceObservationIndexes: cells.map((cell) => cell.order).toList(),
        ),
      );
    }
    return StatementSectionTableResult(
      rows: rows,
      regionsDetected: sections,
      ignoredObservationCount: labels.length - used,
    );
  }

  static StatementSectionTableResult? interpret(
    String text,
    List<OcrObservation> observations, {
    required DateTime? Function(String) resolveDate,
    required String? Function(String) resolveCurrency,
  }) {
    if (observations.isEmpty ||
        !observations.any((value) => value.width > 0 && value.height > 0)) {
      return null;
    }
    // Avoid routing generic one-column transactions through a specialized
    // parser unless explicit distinct card-statement sections are present.
    if (!RegExp(
          r'payments\s+and\s+credits',
          caseSensitive: false,
        ).hasMatch(text) ||
        !RegExp(r'\bpurchases\b', caseSensitive: false).hasMatch(text)) {
      return null;
    }

    final rows = <StatementSectionTableRow>[];
    var sections = 0;
    var used = 0;

    OcrObservation? previousAmountHeader;
    String? continuation;
    final pages = observations.map((value) => value.pageIndex).toSet().toList()
      ..sort();
    for (final page in pages) {
      final onPage =
          observations
              .where(
                (value) =>
                    value.pageIndex == page && value.text.trim().isNotEmpty,
              )
              .toList()
            ..sort((a, b) {
              final vertical = a.top.compareTo(b.top);
              return vertical != 0 ? vertical : a.left.compareTo(b.left);
            });
      final rewards = onPage
          .where(
            (value) => RegExp(
              r'^rewards?\s+summary$',
              caseSensitive: false,
            ).hasMatch(value.text.trim()),
          )
          .firstOrNull;
      final amountHeader =
          onPage
              .where(
                (value) =>
                    value.text.trim().toLowerCase() == 'amount' &&
                    (rewards == null || value.left < rewards.left),
              )
              .firstOrNull ??
          previousAmountHeader;
      if (amountHeader == null) continue;

      final boundary =
          rewards?.left ?? amountHeader.left + amountHeader.width * 1.5;
      final transactionHeader = onPage
          .where(
            (value) =>
                value.left < boundary &&
                value.text.trim().toLowerCase() == 'transactions',
          )
          .firstOrNull;
      final firstHeading = onPage
          .where(
            (value) =>
                value.left < boundary && _section.hasMatch(value.text.trim()),
          )
          .firstOrNull;
      if (transactionHeader == null &&
          firstHeading == null &&
          continuation == null) {
        continue;
      }
      previousAmountHeader = amountHeader;
      final top =
          transactionHeader?.top ??
          (continuation == null ? firstHeading!.top : 0);
      final left = onPage
          .where((value) => value.left < boundary && value.top >= top)
          .toList();

      var active = continuation ?? '';
      continuation = null;
      var began = 0.0;
      for (var i = 0; i <= left.length; i++) {
        final observation = i < left.length ? left[i] : null;
        final value = observation?.text.trim() ?? '';
        final nextSection = _section.firstMatch(value);
        final endSection = observation == null || _stop.hasMatch(value);
        if (nextSection != null || endSection) {
          if (active.isNotEmpty) {
            final end = observation?.top ?? 2.0;
            final part = left
                .where(
                  (item) =>
                      item.top >= began &&
                      item.top < end &&
                      !_section.hasMatch(item.text.trim()) &&
                      !_header.hasMatch(item.text.trim()) &&
                      !_stop.hasMatch(item.text.trim()),
                )
                .toList();
            final extracted = _extractSection(
              part,
              section: active,
              resolveDate: resolveDate,
              resolveCurrency: resolveCurrency,
              amountColumn: amountHeader.left,
              amountHeaderWidth: amountHeader.width,
            );
            rows.addAll(extracted.rows);
            used += extracted.used;
          }
          if (observation == null && active.isNotEmpty) continuation = active;
          active = '';
          if (nextSection != null) {
            active = nextSection
                .group(1)!
                .toLowerCase()
                .replaceAll(RegExp(r'\s+'), ' ');
            if (active == 'payments and credits') active = 'credits';
            began = observation!.top + observation.height * .4;
            sections++;
          }
        }
        if (endSection && nextSection == null) break;
      }
    }
    if (sections == 0) return null;
    return StatementSectionTableResult(
      rows: rows,
      regionsDetected: sections,
      ignoredObservationCount: (observations.length - used)
          .clamp(0, observations.length)
          .toInt(),
    );
  }

  static ({List<StatementSectionTableRow> rows, int used}) _extractSection(
    List<OcrObservation> observations, {
    required String section,
    required DateTime? Function(String) resolveDate,
    required String? Function(String) resolveCurrency,
    required double amountColumn,
    required double amountHeaderWidth,
  }) {
    final chargeTotals = observations
        .where(
          (cell) => RegExp(
            r'^total\s+(?:fees|interest)\s+for\s+this\s+period\b',
            caseSensitive: false,
          ).hasMatch(cell.text.trim()),
        )
        .toList();
    final detail = observations
        .where(
          (cell) => !chargeTotals.any(
            (total) => (cell.top - total.top).abs() <= total.height / 2,
          ),
        )
        .toList();
    final datedAnchors = detail.where((value) {
      final text = value.text.trim();
      return value.left < amountColumn &&
          _shortDate.hasMatch(text) &&
          !_header.hasMatch(text);
    }).toList();
    bool sameBaseline(OcrObservation a, OcrObservation b) =>
        (a.top - b.top).abs() <= (a.height + b.height) / 4;
    final amountLeft = amountColumn - amountHeaderWidth / 2;
    final amountCells = detail
        .where(
          (cell) =>
              cell.left + cell.width >= amountLeft &&
              _trailingAmount.hasMatch(cell.text.trim()),
        )
        .toList();
    final descriptionCells = detail
        .where(
          (cell) =>
              cell.left < amountLeft &&
              !_shortDate.hasMatch(cell.text.trim()) &&
              RegExp(r'\p{L}', unicode: true).hasMatch(cell.text) &&
              !_summaryDescription.hasMatch(cell.text.trim()) &&
              !_summarySection.hasMatch(cell.text.trim()),
        )
        .toList();
    final anchors = [...datedAnchors];
    for (final amountCell in amountCells) {
      if (anchors.any((anchor) => sameBaseline(anchor, amountCell))) continue;
      final description = descriptionCells
          .where((cell) => sameBaseline(cell, amountCell))
          .firstOrNull;
      if (description == null) continue;
      final wrapsDatedRow = datedAnchors.any(
        (anchor) =>
            amountCell.top > anchor.top &&
            amountCell.top - anchor.top <= anchor.height * 1.6 &&
            !amountCells.any((other) => sameBaseline(anchor, other)) &&
            descriptionCells.any(
              (previous) =>
                  sameBaseline(previous, anchor) &&
                  description.left - previous.left >= description.height / 2,
            ),
      );
      if (!wrapsDatedRow) anchors.add(description);
    }
    anchors.sort((a, b) => a.top.compareTo(b.top));

    final output = <StatementSectionTableRow>[];
    var used = 0;
    for (var i = 0; i < anchors.length; i++) {
      final anchor = anchors[i];
      final nextTop = i + 1 < anchors.length ? anchors[i + 1].top : 2.0;
      // A row can wrap, but it must not borrow fields from the next date.
      final cells =
          detail
              .where(
                (value) =>
                    value.top >= anchor.top - anchor.height * .5 &&
                    value.top < nextTop - (i + 1 < anchors.length ? .001 : 0) &&
                    !_header.hasMatch(value.text.trim()) &&
                    !_section.hasMatch(value.text.trim()),
              )
              .toList()
            ..sort((a, b) {
              final vertical = a.top.compareTo(b.top);
              return (vertical.abs() > .007)
                  ? vertical
                  : a.left.compareTo(b.left);
            });
      if (cells.isEmpty) continue;
      used += cells.length;

      final dateMatch = _shortDate.firstMatch(anchor.text.trim());
      final date = dateMatch == null ? null : resolveDate(dateMatch.group(0)!);

      final amounts = <String>[];
      final descriptions = <String>[];
      for (final cell in cells) {
        var content = cell.text.trim();
        if (identical(cell, anchor) && dateMatch != null) {
          content = content.substring(dateMatch.end).trim();
        }
        if (content.isEmpty) continue;
        final matches = _amount.allMatches(content).toList();
        // Amount candidates must be in the measured amount column OR in a
        // single observation that contains the date and description.
        final amountCell =
            cell.left >= amountColumn - amountHeaderWidth / 2 ||
            (identical(cell, anchor) && matches.length == 1) ||
            (cell.left + cell.width >= amountColumn - amountHeaderWidth / 2 &&
                content.contains(r'$') &&
                matches.length == 1);
        if (amountCell && matches.isNotEmpty) {
          for (final match in matches) {
            amounts.add(match.group(1)!);
          }
          for (final match in matches.reversed) {
            content = content.replaceRange(match.start, match.end, ' ');
          }
        }
        if (cell.left < amountColumn - amountHeaderWidth / 2 &&
            content.isNotEmpty) {
          descriptions.add(content);
        }
      }

      final parsed = amounts.length == 1 ? _parseAmount(amounts.single) : null;
      final description = descriptions
          .join(' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final chargeSection = _rowSection(section, description);
      final original = cells.map((value) => value.text.trim()).join(' ');
      final amountEvidence = _trailingAmount.firstMatch(original)?.group(1);
      final direction = _classify(
        description,
        parsed,
        amountEvidence ?? amounts.singleOrNull?.trim(),
        chargeSection,
        allowUnsignedCredit: true,
      );
      final confidence =
          cells
              .map((e) => e.confidence)
              .fold<double>(0, (sum, value) => sum + value) /
          cells.length;
      output.add(
        StatementSectionTableRow(
          originalText: original,
          section: chargeSection,
          pageIndex: cells.first.pageIndex,
          description: description.isEmpty ? null : description,
          amount: parsed,
          date: date,
          currency: resolveCurrency(amountEvidence ?? ''),
          direction: direction,
          confidence:
              date != null &&
                  parsed != null &&
                  description.isNotEmpty &&
                  direction != null
              ? confidence
              : confidence * .5,
          sourceObservationIndexes: [for (final cell in cells) cell.order],
        ),
      );
    }
    return (rows: output, used: used);
  }

  static String? _parseAmount(String value) {
    final plain = value.replaceAll(RegExp(r'[\s,$+−-]'), '');
    if (!RegExp(r'^\d+(?:\.\d{2})$').hasMatch(plain)) return null;
    return plain;
  }
}
