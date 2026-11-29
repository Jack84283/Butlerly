import 'package:butlerly/core/evidence/local_ocr_service.dart';
import 'package:butlerly/core/evidence/platform_ocr_recognizer.dart';
import 'package:butlerly/core/evidence/statement_section_table_interpreter.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

enum StatementExtractionOutcome {
  noText,
  textWithoutCandidates,
  unresolvedEvidence,
  reconstructedCandidates,
  technicalOcrFailure,
}

enum StatementUnresolvedReason {
  unresolvedAmount,
  unresolvedDate,
  unresolvedDirection,
  unresolvedCurrency,
  ambiguousRow,
  unsupportedLayout,
  incompleteTransactionEvidence,
}

enum StatementColumnRole {
  transactionDate,
  postingDate,
  description,
  amount,
  debit,
  credit,
}

final class StatementColumn {
  const StatementColumn(this.role, this.left, {this.pageIndex = 0});
  final StatementColumnRole role;
  final double left;
  final int pageIndex;
}

final class StatementExtractionDiagnostics {
  const StatementExtractionDiagnostics({
    required this.observationsRecognized,
    required this.pagesProcessed,
    required this.transactionRegionsDetected,
    required this.visualRowsReconstructed,
    required this.candidatesReconstructed,
    required this.unresolvedCandidates,
    required this.lowConfidenceCandidates,
    required this.nonTransactionObservationsIgnored,
    this.visualRowsIgnored = 0,
    this.nativeDiagnostics,
    this.technicalFailureCode,
    this.technicalFailureStage,
  });
  final int observationsRecognized,
      pagesProcessed,
      transactionRegionsDetected,
      visualRowsReconstructed,
      candidatesReconstructed,
      unresolvedCandidates,
      lowConfidenceCandidates,
      nonTransactionObservationsIgnored,
      visualRowsIgnored;
  final NativeOcrDiagnostics? nativeDiagnostics;
  final String? technicalFailureCode, technicalFailureStage;
}

final class StatementExtractionContext {
  const StatementExtractionContext({
    this.institution,
    this.product,
    this.isCreditCard = false,
    this.statementYear,
    this.confirmedYear,
    this.pageNumber,
    this.pageCount,
    this.maskedAccountIdentifier,
    this.periodStart,
    this.periodEnd,
    this.defaultCurrency,
    this.columns = const [],
    this.profile,
  });
  final String? institution, product, maskedAccountIdentifier, defaultCurrency;
  final bool isCreditCard;
  final int? statementYear, confirmedYear, pageNumber, pageCount;
  final DateTime? periodStart, periodEnd;
  final List<StatementColumn> columns;
  final StatementLayoutProfile? profile;
}

enum StatementReconciliationStatus {
  matched,
  mismatch,
  insufficientInformation,
}

final class StatementReconciliation {
  const StatementReconciliation({
    required this.status,
    required this.purchaseCount,
    required this.paymentCount,
    required this.completeDocument,
    this.currency,
    this.purchases,
    this.payments,
    this.fees,
    this.interest,
    this.netActivity,
  });

  final StatementReconciliationStatus status;
  final int purchaseCount, paymentCount;
  final bool completeDocument;
  final String? currency;
  final DecimalValue? purchases, payments, fees, interest, netActivity;

  Map<String, String> toEvidence() => {
    'statementPurchaseCount': purchaseCount.toString(),
    'statementPaymentCount': paymentCount.toString(),
    'statementCompleteDocument': completeDocument.toString(),
    'statementCurrency': ?currency,
    if (purchases != null) 'statementPurchases': purchases.toString(),
    if (payments != null) 'statementPayments': payments.toString(),
    if (fees != null) 'statementFees': fees.toString(),
    if (interest != null) 'statementInterest': interest.toString(),
    if (netActivity != null) 'statementNetActivity': netActivity.toString(),
  };
}

final class StatementExtraction {
  const StatementExtraction({
    required this.rawText,
    required this.rows,
    this.institution,
    this.maskedAccountIdentifier,
    this.context = const StatementExtractionContext(),
    this.outcome = StatementExtractionOutcome.textWithoutCandidates,
    this.diagnostics,
    this.reconciliation,
  });
  final String rawText;
  final List<StatementExtractedRow> rows;
  final String? institution, maskedAccountIdentifier;
  final StatementExtractionContext context;
  final StatementExtractionOutcome outcome;
  final StatementExtractionDiagnostics? diagnostics;
  final StatementReconciliation? reconciliation;

  /// Counts and enum values only: safe to share from a debug device run.
  String get debugSummary {
    final diagnostic = diagnostics;
    final native = diagnostic?.nativeDiagnostics;
    return [
      'OCR: ${diagnostic?.observationsRecognized ?? 0} observations',
      if (native != null)
        'Native: ${native.visionObservationsRecognized ?? native.observationsRecognized} recognizer observations, '
            '${native.observationsRecognized} channel observations, '
            '${native.recognizedLineCount} lines, '
            '${native.observationsWithBounds} bounded',
      if (native?.pixelWidth != null)
        'Image: ${native!.pixelWidth}x${native.pixelHeight}, '
            'orientation ${native.orientation}',
      if (native?.confidenceAverage != null)
        'OCR confidence: ${native!.confidenceMinimum?.toStringAsFixed(3)} / '
            '${native.confidenceAverage?.toStringAsFixed(3)} / '
            '${native.confidenceMaximum?.toStringAsFixed(3)} (min/avg/max)',
      'Visual rows: ${diagnostic?.visualRowsReconstructed ?? 0}',
      'Candidates: ${rows.length}',
      'Unresolved: ${diagnostic?.unresolvedCandidates ?? 0}',
      'Ignored: ${diagnostic?.visualRowsIgnored ?? 0} rows, '
          '${diagnostic?.nonTransactionObservationsIgnored ?? 0} observations',
      'Outcome: ${outcome.name}',
      if (diagnostic?.technicalFailureStage != null)
        'Failure stage: ${diagnostic!.technicalFailureStage}; '
            'code: ${diagnostic.technicalFailureCode}',
    ].join('\n');
  }
}

final class StatementExtractedRow {
  const StatementExtractedRow({
    required this.originalText,
    this.date,
    this.postingDate,
    this.description,
    this.amount,
    this.currency,
    this.direction,
    this.kind = StatementRowKind.other,
    this.confidence,
    this.unresolvedReason,
    this.sourceObservationIndexes = const [],
  });
  final String originalText;
  final DateTime? date, postingDate;
  final String? description, amount, currency, direction;
  final StatementUnresolvedReason? unresolvedReason;
  final StatementRowKind kind;
  final double? confidence;
  final List<int> sourceObservationIndexes;
  DateTime? get effectiveDate =>
      date ?? (direction == 'transfer' ? postingDate : null);
  bool get isUnresolved => unresolvedReason != null;
}

/// Versioned, data-free hints for future issuer-specific tuning.
final class StatementLayoutProfile {
  const StatementLayoutProfile({required this.id, required this.version});
  final String id;
  final int version;
}

/// Offline, layout-aware extraction backed by on-device OCR.
final class LocalStatementExtractor {
  const LocalStatementExtractor({this.recognizer});
  final OcrRecognizer? recognizer;

  Future<StatementExtraction> extract(
    String path, {
    int? confirmedYear,
    String? confirmedCurrency,
    PaymentSource? Function(StatementExtractionContext)? matchedSource,
  }) async {
    try {
      return extractDocument(
        await (recognizer ?? const PlatformOcrRecognizer()).recognize(
          OcrRequest(
            source: OcrSource.fromPath(path),
            intent: OcrIntent.statement,
          ),
        ),
        confirmedYear: confirmedYear,
        confirmedCurrency: confirmedCurrency,
        matchedSource: matchedSource,
      );
    } on OcrException catch (error) {
      if (error.code == OcrFailureCode.noReadableText) {
        return _noText();
      }
      return _technicalFailure(_legacyFailureCode(error.code), error.stage);
    } on LocalOcrException catch (error) {
      return _technicalFailure(error.code, error.stage);
    }
  }

  StatementExtraction _technicalFailure(String code, String stage) {
    return StatementExtraction(
      rawText: '',
      rows: const [],
      outcome: StatementExtractionOutcome.technicalOcrFailure,
      diagnostics: StatementExtractionDiagnostics(
        observationsRecognized: 0,
        pagesProcessed: 0,
        transactionRegionsDetected: 0,
        visualRowsReconstructed: 0,
        candidatesReconstructed: 0,
        unresolvedCandidates: 0,
        lowConfidenceCandidates: 0,
        nonTransactionObservationsIgnored: 0,
        technicalFailureCode: code,
        technicalFailureStage: stage,
      ),
    );
  }

  String _legacyFailureCode(OcrFailureCode code) => switch (code) {
    OcrFailureCode.unreadableSource => 'image_open_failed',
    OcrFailureCode.unsupportedSource => 'unsupported_source',
    OcrFailureCode.noReadableText => 'no_text',
    OcrFailureCode.unavailable => 'native_ocr_unavailable',
    OcrFailureCode.invalidResponse => 'observation_count_mismatch',
    OcrFailureCode.technicalFailure => 'ocr_failed',
  };

  StatementExtraction _noText() {
    return const StatementExtraction(
      rawText: '',
      rows: [],
      outcome: StatementExtractionOutcome.noText,
      diagnostics: StatementExtractionDiagnostics(
        observationsRecognized: 0,
        pagesProcessed: 0,
        transactionRegionsDetected: 0,
        visualRowsReconstructed: 0,
        candidatesReconstructed: 0,
        unresolvedCandidates: 0,
        lowConfidenceCandidates: 0,
        nonTransactionObservationsIgnored: 0,
      ),
    );
  }

  StatementExtraction extractDocument(
    OcrDocument document, {
    int? confirmedYear,
    String? confirmedCurrency,
    PaymentSource? Function(StatementExtractionContext)? matchedSource,
  }) => fromObservations(
    redactPanLikeText(document.text),
    document.observations,
    nativeDiagnostics: nativeDiagnosticsFromOcr(document.diagnostics),
    confirmedYear: confirmedYear,
    confirmedCurrency: confirmedCurrency,
    matchedSource: matchedSource,
  );

  static StatementExtraction fromObservations(
    String text,
    List<OcrObservation> observations, {
    NativeOcrDiagnostics? nativeDiagnostics,
    int? confirmedYear,
    String? confirmedCurrency,
    PaymentSource? Function(StatementExtractionContext)? matchedSource,
  }) {
    text = redactPanLikeText(text);
    var context = _context(
      text,
      observations,
      confirmedYear: confirmedYear,
      confirmedCurrency: confirmedCurrency,
    );
    if (context.defaultCurrency == null && matchedSource != null) {
      final currency = matchedSource(context)?.currency;
      if (currency != null) {
        context = _context(
          text,
          observations,
          confirmedYear: confirmedYear,
          confirmedCurrency: currency,
        );
      }
    }
    final source = observations.isEmpty
        ? _lineObservations(text)
        : observations;
    final ambiguousGeometry = <OcrObservation>{};
    final sectionLayout = StatementSectionTableInterpreter.hasVisualDateHeader(
      text,
      source,
    );
    final bands = sectionLayout
        ? StatementSectionTableInterpreter.transactionBands(source)
        : [source];
    final groupedBands = [
      for (final band in bands)
        _groupRows(
          band,
          ambiguousGeometry,
          preserveSectionBoundaries: sectionLayout,
        ),
    ];
    final groupedRows = groupedBands.expand((band) => band).toList();
    final tables = [
      for (final band in groupedBands)
        ?StatementSectionTableInterpreter.interpretVisualRows(
          text,
          band,
          resolveDate: (value) => _interpretDate(value, context),
          resolveSaleDate: (value, posting) =>
              _interpretSaleDate(value, posting, context),
          resolveCurrency: (value) => _currency(value, context.defaultCurrency),
          ambiguousGeometry: ambiguousGeometry,
          retainUnlabelledBand:
              bands.length > 1 &&
              StatementSectionTableInterpreter.hasTransactionSection(source),
        ),
    ];
    final sectioned = tables.isEmpty
        ? StatementSectionTableInterpreter.interpret(
            text,
            source,
            resolveDate: (value) => _interpretDate(value, context),
            resolveCurrency: (value) =>
                _currency(value, context.defaultCurrency),
          )
        : StatementSectionTableResult(
            rows: tables.expand((table) => table.rows).toList(),
            regionsDetected: tables.fold(
              0,
              (count, table) => count + table.regionsDetected,
            ),
            ignoredObservationCount:
                source.length -
                tables
                    .expand((table) => table.rows)
                    .expand((row) => row.sourceObservationIndexes)
                    .length,
          );
    if (sectioned != null) {
      final rows = sectioned.rows
          .map((value) {
            final unresolved = value.amount == null
                ? StatementUnresolvedReason.unresolvedAmount
                : value.date == null &&
                      (value.direction != 'transfer' ||
                          value.postingDate == null)
                ? StatementUnresolvedReason.unresolvedDate
                : value.description == null
                ? StatementUnresolvedReason.incompleteTransactionEvidence
                : value.currency == null
                ? StatementUnresolvedReason.unresolvedCurrency
                : value.direction == null
                ? StatementUnresolvedReason.unresolvedDirection
                : null;
            return StatementExtractedRow(
              originalText: redactPanLikeText(value.originalText),
              date: value.date,
              postingDate: value.postingDate,
              description: value.description == null
                  ? null
                  : redactPanLikeText(value.description!),
              amount: value.amount,
              currency: value.currency,
              direction: value.direction,
              kind: switch (value.direction) {
                'transfer' => StatementRowKind.payment,
                'refund' => StatementRowKind.refund,
                'expense' when value.section == 'fees charged' =>
                  StatementRowKind.fee,
                'expense' when value.section == 'interest charged' =>
                  StatementRowKind.interest,
                'expense' => StatementRowKind.purchase,
                _ => StatementRowKind.other,
              },
              confidence: unresolved == null
                  ? value.confidence
                  : value.confidence > .5
                  ? .5
                  : value.confidence,
              unresolvedReason: unresolved,
              sourceObservationIndexes: value.sourceObservationIndexes,
            );
          })
          .toList(growable: false);
      final unresolved = rows.where((value) => value.isUnresolved).length;
      return StatementExtraction(
        rawText: text,
        rows: rows,
        reconciliation: _reconcile(sectioned.rows, groupedRows, context),
        institution: context.institution,
        maskedAccountIdentifier: context.maskedAccountIdentifier,
        context: StatementExtractionContext(
          institution: context.institution,
          product: context.product,
          isCreditCard: context.isCreditCard,
          statementYear: context.statementYear,
          confirmedYear: context.confirmedYear,
          pageNumber: context.pageNumber,
          pageCount: context.pageCount,
          maskedAccountIdentifier: context.maskedAccountIdentifier,
          periodStart: context.periodStart,
          periodEnd: context.periodEnd,
          defaultCurrency: context.defaultCurrency,
          columns: context.columns,
          profile: const StatementLayoutProfile(
            id: 'sectioned-card-transaction-tables',
            version: 1,
          ),
        ),
        outcome: rows.isEmpty
            ? StatementExtractionOutcome.textWithoutCandidates
            : unresolved == rows.length
            ? StatementExtractionOutcome.unresolvedEvidence
            : StatementExtractionOutcome.reconstructedCandidates,
        diagnostics: StatementExtractionDiagnostics(
          observationsRecognized: observations.length,
          pagesProcessed: source.map((value) => value.pageIndex).toSet().length,
          transactionRegionsDetected: sectioned.regionsDetected,
          visualRowsReconstructed: rows.length,
          candidatesReconstructed: rows.length - unresolved,
          unresolvedCandidates: unresolved,
          lowConfidenceCandidates: rows
              .where((value) => (value.confidence ?? 0) <= .5)
              .length,
          nonTransactionObservationsIgnored: sectioned.ignoredObservationCount,
          nativeDiagnostics: nativeDiagnostics,
        ),
      );
    }
    final visualRows = _reconstructRows(groupedRows);
    final rows = <StatementExtractedRow>[];
    var ignored = 0;
    var ignoredRows = 0;
    for (final row in visualRows) {
      final parsed = _parseVisualRow(
        row,
        context,
        ambiguousGeometry: row.any(ambiguousGeometry.contains),
      );
      if (parsed != null) {
        rows.add(parsed);
      } else if (_looksTransactionLike(
        row.map((value) => value.text).join(' '),
      )) {
        rows.add(
          StatementExtractedRow(
            originalText: redactPanLikeText(
              row.map((value) => value.text).join(' '),
            ),
            confidence: _rowConfidence(row) * .7,
            unresolvedReason:
                StatementUnresolvedReason.incompleteTransactionEvidence,
            sourceObservationIndexes: row.map((value) => value.order).toList(),
          ),
        );
      } else {
        ignored += row.length;
        ignoredRows++;
      }
    }
    final reconstructed = rows.where((row) => !row.isUnresolved).length;
    final unresolved = rows.where((row) => row.isUnresolved).length;
    final hasText =
        text.trim().isNotEmpty ||
        source.any((observation) => observation.text.trim().isNotEmpty);
    final outcome = !hasText
        ? StatementExtractionOutcome.noText
        : rows.isEmpty
        ? StatementExtractionOutcome.textWithoutCandidates
        : unresolved > 0 && reconstructed == 0
        ? StatementExtractionOutcome.unresolvedEvidence
        : StatementExtractionOutcome.reconstructedCandidates;
    return StatementExtraction(
      rawText: text,
      rows: rows,
      reconciliation: context.isCreditCard && rows.isNotEmpty
          ? StatementReconciliation(
              status: StatementReconciliationStatus.insufficientInformation,
              purchaseCount: 0,
              paymentCount: rows
                  .where((row) => row.kind == StatementRowKind.payment)
                  .length,
              completeDocument: false,
              currency: context.defaultCurrency,
            )
          : null,
      institution: context.institution,
      maskedAccountIdentifier: context.maskedAccountIdentifier,
      context: context,
      outcome: outcome,
      diagnostics: StatementExtractionDiagnostics(
        observationsRecognized: observations.length,
        pagesProcessed: source.map((value) => value.pageIndex).toSet().length,
        transactionRegionsDetected: visualRows.isEmpty ? 0 : 1,
        visualRowsReconstructed: visualRows.length,
        candidatesReconstructed: reconstructed,
        unresolvedCandidates: unresolved,
        lowConfidenceCandidates: rows
            .where((row) => (row.confidence ?? 0) <= .5)
            .length,
        nonTransactionObservationsIgnored: ignored,
        visualRowsIgnored: ignoredRows,
        nativeDiagnostics: nativeDiagnostics,
      ),
    );
  }

  static StatementReconciliation _reconcile(
    List<StatementSectionTableRow> rows,
    List<List<OcrObservation>> visualRows,
    StatementExtractionContext context,
  ) {
    final purchases = rows
        .where(
          (row) =>
              row.section?.endsWith('purchases') == true &&
              row.direction == 'expense',
        )
        .toList();
    final payments = rows.where((row) => row.direction == 'transfer').toList();
    final currencies = rows.map((row) => row.currency).toSet();
    final currency = currencies.length == 1 ? currencies.single : null;
    final totalsAreComparable =
        currency != null && rows.every((row) => row.amount != null);
    DecimalValue? total(Iterable<StatementSectionTableRow> values) =>
        totalsAreComparable
        ? DecimalValue.sum(values.map((row) => DecimalValue.parse(row.amount!)))
        : null;
    final purchaseTotal = total(purchases);
    final paymentTotal = total(payments);
    final fees = total(
      rows.where(
        (row) => row.section == 'fees charged' && row.direction == 'expense',
      ),
    );
    final interest = total(
      rows.where(
        (row) =>
            row.section == 'interest charged' && row.direction == 'expense',
      ),
    );
    final refundTotal = total(rows.where((row) => row.direction == 'refund'));
    final summaries = StatementSectionTableInterpreter.reportedNewCharges(
      visualRows.expand((row) => row),
    );
    final fullyClassified = rows.every((row) => row.direction != null);
    final singleScope = StatementSectionTableInterpreter.hasSinglePurchaseScope(
      visualRows.expand((row) => row),
    );
    final expectedPageCount = context.pageCount;
    final pageNumbers = visualRows
        .expand((row) => row)
        .map((cell) => _pageLabel.firstMatch(cell.text))
        .whereType<RegExpMatch>()
        .where((match) => int.tryParse(match.group(2)!) == context.pageCount)
        .map((match) => int.tryParse(match.group(1)!))
        .whereType<int>()
        .where(
          (number) =>
              expectedPageCount != null &&
              number > 0 &&
              number <= expectedPageCount,
        )
        .toSet();
    final completeDocument =
        context.pageCount != null &&
        pageNumbers.length == context.pageCount &&
        visualRows.map((row) => row.first.pageIndex).toSet().length ==
            context.pageCount;
    final comparison =
        purchaseTotal != null &&
            summaries.length == 1 &&
            (switch (summaries.single.statementWide) {
              true =>
                completeDocument &&
                    fees?.isZero == true &&
                    interest?.isZero == true,
              false =>
                singleScope &&
                    purchases.every(
                      (row) => row.pageIndex == summaries.single.pageIndex,
                    ),
              null => false,
            }) &&
            _currency(summaries.single.evidence, context.defaultCurrency) ==
                currency &&
            fullyClassified
        ? purchaseTotal.compareTo(
            DecimalValue.parse(summaries.single.amount.replaceAll(',', '')),
          )
        : null;
    final status = switch (comparison) {
      0 => StatementReconciliationStatus.matched,
      final int? value when value != null && (value > 0 || completeDocument) =>
        StatementReconciliationStatus.mismatch,
      _ => StatementReconciliationStatus.insufficientInformation,
    };
    return StatementReconciliation(
      status: status,
      purchaseCount: purchases.length,
      paymentCount: payments.length,
      completeDocument: completeDocument,
      currency: currency,
      purchases: purchaseTotal,
      payments: paymentTotal,
      fees: fees,
      interest: interest,
      netActivity: purchaseTotal == null || !fullyClassified
          ? null
          : purchaseTotal
                .add(fees!)
                .add(interest!)
                .subtract(paymentTotal!)
                .subtract(refundTotal!),
    );
  }

  static List<StatementExtractedRow> parse(
    String text, [
    List<OcrObservation> observations = const [],
  ]) => fromObservations(text, observations).rows;

  static List<OcrObservation> _lineObservations(String text) => text
      .split(RegExp(r'\r?\n'))
      .asMap()
      .entries
      .where((entry) => entry.value.trim().isNotEmpty)
      .map(
        (entry) => OcrObservation(
          text: entry.value,
          confidence: .5,
          left: 0,
          top: entry.key.toDouble(),
          width: 1,
          height: 0,
          order: entry.key,
        ),
      )
      .toList(growable: false);

  static List<List<OcrObservation>> _groupRows(
    List<OcrObservation> input,
    Set<OcrObservation> ambiguous, {
    bool preserveSectionBoundaries = false,
  }) {
    final groups = <List<OcrObservation>>[];
    final slopes = {
      for (final page in input.map((value) => value.pageIndex).toSet())
        page: !preserveSectionBoundaries
            ? _pageSlope(
                input.where((value) => value.pageIndex == page).toList(),
              )
            : (slope: 0.0, left: 0.0, right: 1.0, uncertain: false),
    };
    double position(OcrObservation value) =>
        value.top - (slopes[value.pageIndex]?.slope ?? 0) * value.left;
    final sorted = [...input]
      ..sort(
        (a, b) => a.pageIndex != b.pageIndex
            ? a.pageIndex.compareTo(b.pageIndex)
            : position(a).compareTo(position(b)),
      );
    for (final observation in sorted) {
      if (observation.text.trim().isEmpty) {
        continue;
      }
      if (preserveSectionBoundaries &&
          StatementSectionTableInterpreter.isSectionBoundary(
            observation.text,
          )) {
        groups.add([observation]);
        continue;
      }
      // Compare vertical positions after removing the page's measured skew.
      // Missing fields must not make an older row steal a newer row's value.
      final compatibleGroups =
          <({List<OcrObservation> row, double distance})>[];
      for (final group in groups) {
        if (group.first.pageIndex != observation.pageIndex ||
            (preserveSectionBoundaries &&
                StatementSectionTableInterpreter.isSectionBoundary(
                  group.first.text,
                )) ||
            group.any((value) => _repeatsColumn(value, observation))) {
          continue;
        }
        final center =
            group.map(position).reduce((a, b) => a + b) / group.length;
        final distance = (center - position(observation)).abs();
        final height = group
            .map((value) => value.height)
            .fold(observation.height, (a, b) => a.max(b));
        final tolerance = height == 0 ? .08 : height * 1.2;
        if (distance <= tolerance) {
          compatibleGroups.add((row: group, distance: distance));
        }
      }
      compatibleGroups.sort((a, b) => a.distance.compareTo(b.distance));
      final compatible = compatibleGroups.firstOrNull?.row;
      if (compatibleGroups.length > 1 &&
          (compatibleGroups[1].distance - compatibleGroups[0].distance).abs() <
              observation.height * .2) {
        // Retain the source fragment, but do not publish guessed financial
        // fields for either of the nearly equally plausible associations.
        ambiguous.addAll(compatibleGroups[0].row);
        ambiguous.addAll(compatibleGroups[1].row);
        ambiguous.add(observation);
      }
      if (compatible == null) {
        groups.add([observation]);
      } else {
        compatible.add(observation);
      }
    }
    for (final entry in slopes.entries) {
      if (!entry.value.uncertain) continue;
      for (final row in groups.where(
        (row) => row.first.pageIndex == entry.key,
      )) {
        ambiguous.addAll(row);
      }
    }
    // Reconsider isolated fragments only after all neighboring rows exist.
    // This prevents an early date/amount from claiming a row before its real
    // neighbors have arrived, while allowing bounded perspective residuals.
    for (final fragment in [...groups]) {
      final text = fragment.map((value) => value.text).join(' ');
      if (!groups.contains(fragment) ||
          _isContextLine(text) ||
          _looksTransactionLike(text) ||
          preserveSectionBoundaries) {
        continue;
      }
      final center =
          fragment.map(position).reduce((a, b) => a + b) / fragment.length;
      final targets = <({List<OcrObservation> row, double distance})>[];
      for (final row in groups) {
        if (identical(row, fragment) ||
            row.first.pageIndex != fragment.first.pageIndex ||
            _isContextLine(row.map((value) => value.text).join(' ')) ||
            row.any((a) => fragment.any((b) => _repeatsColumn(a, b)))) {
          continue;
        }
        final distance =
            (row.map(position).reduce((a, b) => a + b) / row.length - center)
                .abs();
        final height = [
          ...row,
          ...fragment,
        ].map((value) => value.height).reduce((a, b) => a.max(b));
        if (height > 0 && distance <= height * 2) {
          targets.add((row: row, distance: distance));
        }
      }
      targets.sort((a, b) => a.distance.compareTo(b.distance));
      if (targets.isEmpty) continue;
      if (targets.length > 1 &&
          targets[1].distance - targets[0].distance <
              fragment.first.height * .2) {
        ambiguous.addAll(targets[0].row);
        ambiguous.addAll(targets[1].row);
        ambiguous.addAll(fragment);
      }
      targets.first.row.addAll(fragment);
      groups.remove(fragment);
    }
    // A sparse outer column cannot establish which neighboring row it belongs
    // to by extrapolating a slope measured only between inner columns. Keep
    // those nearby candidates unresolved instead of asserting a guessed date
    // or amount. Complete columns still use their directly measured span.
    for (final observation in sorted) {
      final geometry = slopes[observation.pageIndex]!;
      final outsideSpan = observation.left < geometry.left
          ? geometry.left - observation.left
          : (observation.left - geometry.right).max(0);
      if (observation.height <= 0 ||
          outsideSpan * geometry.slope.abs() <= observation.height ||
          _isContextLine(observation.text) ||
          _detachedMarker.hasMatch(observation.text.trim())) {
        continue;
      }
      for (final row in groups) {
        if (row.first.pageIndex != observation.pageIndex) continue;
        final center = row.map(position).reduce((a, b) => a + b) / row.length;
        if ((center - position(observation)).abs() <= observation.height * 3) {
          ambiguous.addAll(row);
        }
      }
    }
    for (final group in groups) {
      group.sort((a, b) => a.left.compareTo(b.left));
    }
    groups.sort(
      (a, b) => a.first.pageIndex != b.first.pageIndex
          ? a.first.pageIndex.compareTo(b.first.pageIndex)
          : (a.map(position).reduce((a, b) => a + b) / a.length).compareTo(
              b.map(position).reduce((a, b) => a + b) / b.length,
            ),
    );
    return groups;
  }

  static ({double slope, double left, double right, bool uncertain}) _pageSlope(
    List<OcrObservation> observations,
  ) {
    final columns = <List<OcrObservation>>[];
    final sorted =
        observations
            .where(
              (value) =>
                  value.height > 0 &&
                  value.width > 0 &&
                  !_isContextLine(value.text) &&
                  !_detachedMarker.hasMatch(value.text.trim()),
            )
            .toList()
          ..sort((a, b) => a.left.compareTo(b.left));
    for (final observation in sorted) {
      final column = columns.lastOrNull;
      if (column == null ||
          (observation.left - column.first.left).abs() > .08) {
        columns.add([observation]);
      } else {
        column.add(observation);
      }
    }
    final slopes = <double>[];
    var minimumLeft = 1.0;
    var maximumLeft = 0.0;
    for (var i = 0; i < columns.length; i++) {
      final left = [...columns[i]]..sort((a, b) => a.top.compareTo(b.top));
      for (final column in columns.skip(i + 1)) {
        if (column.length != left.length) continue;
        final right = [...column]..sort((a, b) => a.top.compareTo(b.top));
        for (var index = 0; index < left.length; index++) {
          final width = right[index].left - left[index].left;
          if (width < .2) continue;
          final slope = (right[index].top - left[index].top) / width;
          if (slope.abs() <= .1) {
            slopes.add(slope);
            minimumLeft = minimumLeft.min(left[index].left);
            maximumLeft = maximumLeft.max(right[index].left);
          }
        }
      }
    }
    if (slopes.isEmpty) {
      return (slope: 0, left: 0, right: 1, uncertain: false);
    }
    slopes.sort();
    final unequalColumnCounts =
        columns.map((column) => column.length).toSet().length > 1;
    return (
      slope: slopes[slopes.length ~/ 2],
      left: minimumLeft,
      right: maximumLeft,
      uncertain:
          unequalColumnCounts && slopes.any((value) => value.abs() > .01),
    );
  }

  static final _detachedMarker = RegExp(
    r'^(?:[$€£+\-]|CR|CREDIT|DR|DEBIT|REFUND)$',
    caseSensitive: false,
  );

  static bool _repeatsColumn(OcrObservation a, OcrObservation b) {
    if (_detachedMarker.hasMatch(a.text.trim()) ||
        _detachedMarker.hasMatch(b.text.trim())) {
      return false;
    }
    final overlap =
        (a.left + a.width).min(b.left + b.width) - a.left.max(b.left);
    return a.width > 0 && b.width > 0 && overlap >= a.width.min(b.width) * .5;
  }

  static List<List<OcrObservation>> _reconstructRows(
    List<List<OcrObservation>> groups,
  ) {
    final output = <List<OcrObservation>>[];
    List<OcrObservation>? pending;
    var pendingPage = -1;
    for (final group in groups) {
      final text = group.map((value) => value.text).join(' ');
      if (pending != null && group.first.pageIndex != pendingPage) {
        output.add(pending);
        pending = null;
      }
      if (_isContextLine(text)) {
        if (pending != null) {
          output.add(pending);
          pending = null;
        }
        output.add(group);
        continue;
      }
      final startsRow = _datePattern.hasMatch(text);
      if (startsRow) {
        if (pending != null) output.add(pending);
        pending = [...group];
        pendingPage = group.first.pageIndex;
      } else if (pending != null &&
          (_hasFormattedAmount(pending.map((value) => value.text).join(' ')) ||
              _hasDescription(pending.map((value) => value.text).join(' '))) &&
          _looksTransactionLike(text)) {
        // Complementary missing fields are not evidence that independent
        // transaction-like rows belong together. Only date-only anchors can
        // absorb a following merchant-and-amount group.
        output.add(pending);
        pending = null;
        output.add(group);
      } else if (pending != null &&
          (_hasDescription(text) || _hasFormattedAmount(text))) {
        pending.addAll(group);
      } else if (pending != null) {
        output.add(pending);
        pending = null;
        output.add(group);
      } else {
        // A damaged date must not erase an otherwise plausible transaction.
        output.add(group);
      }
    }
    if (pending != null) output.add(pending);
    return output;
  }

  static bool _isContextLine(String text) {
    // NEW BALANCE can be a merchant in a dated transaction, unlike explicit
    // balance-forward/opening/closing summary labels, which stay excluded.
    if (_datePattern.matchAsPrefix(text.trimLeft()) == null &&
        RegExp(r'\bnew\s+balance\b', caseSensitive: false).hasMatch(text)) {
      return true;
    }
    if (RegExp(
      r'\b(?:statement\s+period|billing\s+period|transaction\s+date|posting\s+date|balance\s+forward|previous\s+balance|statement\s+balance|opening\s+balance|closing\s+balance|minimum\s+payment|account\s+(?:number|summary)|payment\s+due)\b|^\s*(?:date|description|amount|debit|credit|total|balance)\s*$|^\s*(?:balance|total\s+(?:fees|interest|payments|credits|purchases))\b',
      caseSensitive: false,
    ).hasMatch(text)) {
      return true;
    }
    return !_datePattern.hasMatch(text) &&
        !_hasFormattedAmount(text) &&
        RegExp(
              r'\b(?:date|description|amount|debit|credit)\b',
              caseSensitive: false,
            ).allMatches(text).length >=
            2;
  }

  static StatementExtractedRow? _parseVisualRow(
    List<OcrObservation> row,
    StatementExtractionContext context, {
    bool ambiguousGeometry = false,
  }) {
    final originalText = row.map((value) => value.text.trim()).join(' ');
    if (!_looksTransactionLike(originalText)) return null;
    final text = originalText
        .replaceAllMapped(
          RegExp(r'([$€£])\s+(?=\d)'),
          (match) => match.group(1)!,
        )
        .replaceAllMapped(
          RegExp(
            r'([+−-])\s+(?=(?:(?:US|CA|AU)\$|CN¥|[$€£])?\d)',
            caseSensitive: false,
          ),
          (match) => match.group(1) == '−' ? '-' : match.group(1)!,
        )
        .replaceAll('−', '-');
    final dates = _datePattern
        .allMatches(text)
        .map((match) => match.group(0)!)
        .toList();
    final amountSource = dates.fold(
      text,
      (value, date) => value.replaceFirst(date, ''),
    );
    final amounts = RegExp(
      r'(?<!\d)([+\-]?\(?(?:\b(?:US|CA|AU)\$|\bCN¥|[$€£])?\d+(?:,\d{3})*(?:\.\d{2})?\)?)(?:\s*(CREDIT|CR|DEBIT|DR|REFUND)\b)?(?!\d)',
      caseSensitive: false,
    ).allMatches(amountSource).toList();
    final firstDate = dates.isEmpty
        ? null
        : _interpretDate(dates.first, context);
    final amountMatch = _selectAmount(amounts, row, context);
    final rawAmount = amountMatch?.group(1);
    final prefixMarker = amountMatch == null || amountMatch.group(2) != null
        ? null
        : RegExp(
            r'\b(CREDIT|CR|DEBIT|DR|REFUND)\s*$',
            caseSensitive: false,
          ).firstMatch(amountSource.substring(0, amountMatch.start));
    final marker = (amountMatch?.group(2) ?? prefixMarker?.group(1))
        ?.toUpperCase();
    final debitMarker = marker == 'DR' || marker == 'DEBIT';
    final creditMarker = marker == 'CR' || marker == 'CREDIT';
    final explicitPositive = rawAmount?.startsWith('+') ?? false;
    final negative =
        (rawAmount?.startsWith('-') ?? false) ||
        (rawAmount?.startsWith('(') ?? false) ||
        debitMarker;
    final description =
        (amountMatch == null
                ? amountSource
                : amountSource.replaceRange(
                    prefixMarker?.start ?? amountMatch.start,
                    amountMatch.end,
                    '',
                  ))
            .replaceAll(
              RegExp(r'\b(?:USD|EUR|GBP|CNY)\b', caseSensitive: false),
              '',
            )
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
    final namedCard = RegExp(
      r'\b(?:CITI(?:BANK)?\s*CARDS?|COSTCO\s+(?:ANYWHERE\s+)?VISA|CREDIT\s+CARD|CARDMEMBER\s+SERVICES)\b',
      caseSensitive: false,
    ).hasMatch(description);
    final possibleCardReference = RegExp(
      r'\b(?:CITI(?:BANK)?|CARD)\b',
      caseSensitive: false,
    ).hasMatch(description);
    final paymentReference = RegExp(
      r'\b(?:AUTO[\s-]*PAY(?:MENT)?|E[\s-]*PAY(?:MENT)?|PAYMENT|PAYMT|PAYMNT|PMT|PYMT|PYMNT)\b',
      caseSensitive: false,
    ).hasMatch(description);
    final reversal = RegExp(
      r'\b(?:RETURN(?:ED)?|REVERSAL|REVERSED|CHARGEBACK)\b',
      caseSensitive: false,
    ).hasMatch(description);
    final bankCardPayment =
        !context.isCreditCard &&
        negative &&
        !creditMarker &&
        !explicitPositive &&
        !reversal &&
        paymentReference &&
        namedCard;
    final ambiguousCardDebit =
        ((namedCard || possibleCardReference) && paymentReference) ||
        RegExp(
          r'\b(?:CREDIT\s+CARD\s+(?:ADJUSTMENT|REVERSAL)|CARDMEMBER\s+SERVICES)\b',
          caseSensitive: false,
        ).hasMatch(description);
    final receivingCardPayment =
        context.isCreditCard &&
        (negative || creditMarker) &&
        !debitMarker &&
        !explicitPositive &&
        !reversal &&
        RegExp(
          r'\b(?:AUTOPAY|PAYMENT\s+(?:RECEIVED|THANK\s+YOU))\b',
          caseSensitive: false,
        ).hasMatch(description);
    final direction = bankCardPayment || receivingCardPayment
        ? TransactionDirection.transfer.name
        : marker == 'REFUND'
        ? TransactionDirection.refund.name
        : context.isCreditCard || ambiguousCardDebit
        ? null
        : negative && !creditMarker
        ? TransactionDirection.expense.name
        : explicitPositive || creditMarker
        ? TransactionDirection.income.name
        : null;
    final isPayment = bankCardPayment || receivingCardPayment;
    final postingOnly =
        isPayment &&
        dates.length == 1 &&
        _hasPostingOnlyDate(row, context.columns);
    final posting = postingOnly
        ? firstDate
        : dates.length > 1
        ? _interpretDate(dates[1], context)
        : null;
    final date = postingOnly || dates.isEmpty
        ? null
        : _interpretSaleDate(dates.first, posting, context);
    final effectiveDate = date ?? (isPayment ? posting : null);
    final hasDescription = _hasDescription(description);
    final confidence =
        _rowConfidence(row) *
        (effectiveDate == null ? .55 : 1) *
        (hasDescription ? 1 : .65);
    final normalizedAmount = rawAmount?.replaceAll(
      RegExp(r'(?:US|CA|AU)\$|CN¥|[+,()$€£]', caseSensitive: false),
      '',
    );
    final amount = normalizedAmount == null
        ? null
        : DecimalValue.parse(normalizedAmount.replaceFirst('-', '')).toString();
    return StatementExtractedRow(
      originalText: redactPanLikeText(originalText),
      date: ambiguousGeometry ? null : date,
      postingDate: ambiguousGeometry ? null : posting,
      description: hasDescription ? redactPanLikeText(description) : null,
      amount: ambiguousGeometry ? null : amount,
      currency: _currency(
        _amountCurrencyText(amountSource, amountMatch, row),
        context.defaultCurrency,
      ),
      direction: ambiguousGeometry ? null : direction,
      kind: (bankCardPayment || receivingCardPayment) && !ambiguousGeometry
          ? StatementRowKind.payment
          : StatementRowKind.other,
      confidence:
          ambiguousGeometry ||
              effectiveDate == null ||
              amount == null ||
              !hasDescription
          ? confidence.min(.5)
          : confidence,
      unresolvedReason: ambiguousGeometry
          ? StatementUnresolvedReason.ambiguousRow
          : amount == null
          ? StatementUnresolvedReason.unresolvedAmount
          : effectiveDate == null
          ? StatementUnresolvedReason.unresolvedDate
          : !hasDescription
          ? StatementUnresolvedReason.incompleteTransactionEvidence
          : (context.isCreditCard || ambiguousCardDebit) && direction == null
          ? StatementUnresolvedReason.unresolvedDirection
          : null,
      sourceObservationIndexes: row.map((value) => value.order).toList(),
    );
  }

  static bool _hasPostingOnlyDate(
    List<OcrObservation> row,
    List<StatementColumn> columns,
  ) {
    final date = row
        .where(
          (cell) => _datePattern.matchAsPrefix(cell.text.trimLeft()) != null,
        )
        .firstOrNull;
    if (date == null) return false;
    final posting = columns
        .where(
          (column) =>
              column.pageIndex == date.pageIndex &&
              column.role == StatementColumnRole.postingDate,
        )
        .firstOrNull;
    if (posting == null) return false;
    final sale = columns
        .where(
          (column) =>
              column.pageIndex == date.pageIndex &&
              column.role == StatementColumnRole.transactionDate,
        )
        .firstOrNull;
    return sale == null ||
        (date.height > 0 &&
            (date.left - posting.left).abs() < (date.left - sale.left).abs());
  }

  static String _amountCurrencyText(
    String value,
    RegExpMatch? match,
    List<OcrObservation> row,
  ) {
    if (match == null) return '';
    final currencyCode = StatementSectionTableInterpreter.currencyCodePattern;
    final amount = match.group(1)!;
    final prefix = value.substring(0, match.start);
    final before = RegExp(
      r'\b' + currencyCode + r'\s*$',
      caseSensitive: false,
    ).firstMatch(prefix);
    final after = RegExp(
      r'^\s*' + currencyCode + r'\b',
      caseSensitive: false,
    ).firstMatch(value.substring(match.end));
    final bounded = row.where((cell) => cell.height > 0).toList();
    final digits = RegExp(
      r'\d[\d,]*(?:\.\d{2})?',
    ).firstMatch(amount)!.group(0)!;
    final numericToken = RegExp(
      r'(?<![\d.])'
      '${RegExp.escape(digits)}'
      r'(?![\d.])',
    );
    final amountCells = bounded.where(
      (cell) => numericToken.hasMatch(cell.text),
    );
    bool adjacentToAmount(String code) {
      final codeToken = RegExp(
        r'\b'
        '${RegExp.escape(code)}'
        r'\b',
        caseSensitive: false,
      );
      return bounded
          .where((cell) => codeToken.hasMatch(cell.text))
          .any(
            (codeCell) => amountCells.any(
              (amountCell) =>
                  codeCell.left <=
                      amountCell.left + amountCell.width + amountCell.height &&
                  amountCell.left <=
                      codeCell.left + codeCell.width + codeCell.height,
            ),
          );
    }

    final prefixCode = before?.group(0)?.trim();
    final suffixCode = after?.group(0)?.trim();
    return [
      if (prefixCode != null &&
          (bounded.isEmpty
              ? prefix.substring(0, before!.start).trim().isNotEmpty
              : adjacentToAmount(prefixCode)))
        prefixCode,
      amount,
      if (suffixCode != null &&
          (bounded.isEmpty || adjacentToAmount(suffixCode)))
        suffixCode,
    ].join(' ');
  }

  static RegExpMatch? _selectAmount(
    List<RegExpMatch> matches,
    List<OcrObservation> row,
    StatementExtractionContext context,
  ) {
    matches = matches.where((match) {
      final token = match.group(0)!;
      return RegExp(r'[.,$€£¥()+\-]').hasMatch(token) ||
          match.group(2) != null ||
          context.columns.any(
            (column) =>
                (column.role == StatementColumnRole.amount ||
                    column.role == StatementColumnRole.debit ||
                    column.role == StatementColumnRole.credit) &&
                row.any(
                  (observation) =>
                      observation.text.trim() == token.trim() &&
                      (observation.left - column.left).abs() <= .12,
                ),
          );
    }).toList();
    if (matches.length == 1) return matches.single;
    final amountColumn = context.columns
        .where(
          (column) =>
              column.role == StatementColumnRole.amount ||
              column.role == StatementColumnRole.debit ||
              column.role == StatementColumnRole.credit,
        )
        .firstOrNull;
    if (amountColumn == null) {
      final formatted = matches
          .where(
            (match) =>
                match.group(0)!.contains('.') ||
                match.group(0)!.contains(',') ||
                match.group(0)!.contains('\$') ||
                match.group(0)!.contains('('),
          )
          .toList();
      return formatted.length == 1 ? formatted.single : null;
    }
    final positioned = <({RegExpMatch match, double distance})>[];
    for (final match in matches) {
      // Currency symbols and debit/credit markers can be separate Vision
      // observations. Match the numeric component, not the joined row token.
      final number = match.group(1)!.replaceAll(r'$', '');
      final component = RegExp(
        r'(?<![\d.])' + RegExp.escape(number) + r'(?![\d.])',
      );
      final observations = row.where((value) => component.hasMatch(value.text));
      for (final observation in observations) {
        positioned.add((
          match: match,
          distance: (observation.left - amountColumn.left).abs(),
        ));
      }
    }
    positioned.sort((a, b) => a.distance.compareTo(b.distance));
    if (positioned.length > 1 &&
        positioned[0].distance == positioned[1].distance) {
      return null;
    }
    return positioned.firstOrNull?.match;
  }

  static double _rowConfidence(List<OcrObservation> row) =>
      row.map((value) => value.confidence).reduce((a, b) => a + b) / row.length;
  static final _datePattern = RegExp(
    r'\b(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}(?:[-/]\d{2,4})?)\b',
  );

  static bool _looksTransactionLike(String text) {
    if (_isContextLine(text)) return false;
    final signals = [
      _datePattern.hasMatch(text),
      _hasFormattedAmount(text),
      _hasDescription(text),
    ];
    return signals.where((signal) => signal).length >= 2;
  }

  static bool _hasFormattedAmount(String text) =>
      RegExp(r'\$?\s*\d+(?:,\d{3})*[.,]\d{2}').hasMatch(text);

  static bool _hasDescription(String text) =>
      RegExp(r'\p{L}', unicode: true).hasMatch(text);

  static DateTime? _interpretDate(
    String value,
    StatementExtractionContext context,
  ) {
    final parsed = parseDate(value);
    if (parsed != null) return parsed;
    final parts = value.replaceAll('/', '-').split('-');
    if (parts.length != 2) {
      return null;
    }
    final month = int.tryParse(parts[0]), day = int.tryParse(parts[1]);
    if (month == null || day == null) return null;
    if (context.periodStart == null || context.periodEnd == null) {
      final year = context.confirmedYear;
      return year == null || year < 1900 || year > 2200
          ? null
          : parseDate('$month/$day/$year');
    }
    if (context.periodEnd!.difference(context.periodStart!).inDays > 370 ||
        context.periodEnd!.year - context.periodStart!.year > 1) {
      return null;
    }
    final candidates = <DateTime>[];
    for (final year in {context.periodStart!.year, context.periodEnd!.year}) {
      final candidate = DateTime.tryParse(
        '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
      );
      if (candidate != null &&
          candidate.year == year &&
          candidate.month == month &&
          candidate.day == day &&
          !candidate.isBefore(context.periodStart!) &&
          !candidate.isAfter(context.periodEnd!)) {
        candidates.add(candidate);
      }
    }
    return candidates.length == 1 ? candidates.single : null;
  }

  static DateTime? _interpretSaleDate(
    String value,
    DateTime? posting,
    StatementExtractionContext context,
  ) {
    final direct = _interpretDate(value, context);
    final start = context.periodStart;
    final end = context.periodEnd;
    if (direct != null ||
        posting == null ||
        start == null ||
        end == null ||
        posting.isBefore(start) ||
        posting.isAfter(end)) {
      return direct;
    }

    // A sale can post into the next billing cycle. Resolve only an adjacent
    // earlier short date using its independently established posting date.
    final shortDate = RegExp(r'^(\d{1,2})[/\-](\d{1,2})$').firstMatch(value);
    if (shortDate == null) return null;
    for (final year in [posting.year, posting.year - 1]) {
      final candidate = parseDate(
        '${shortDate.group(1)}/${shortDate.group(2)}/$year',
      );
      if (candidate != null &&
          candidate.isBefore(start) &&
          posting.difference(candidate) <= const Duration(days: 7)) {
        return candidate;
      }
    }
    return null;
  }

  static StatementExtractionContext _context(
    String text,
    List<OcrObservation> observations, {
    required int? confirmedYear,
    required String? confirmedCurrency,
  }) {
    final columns = _columns(
      observations.isEmpty ? _lineObservations(text) : observations,
    );
    final explicitYears = RegExp(
      r'^\s*statement\s+year\s*:?\s*(20\d{2})\s*$',
      caseSensitive: false,
      multiLine: true,
    ).allMatches(text).map((match) => int.parse(match.group(1)!)).toSet();
    final yearEvidence = RegExp(
      r'\b(20\d{2})\s+totals\s+year.to.date\b',
      caseSensitive: false,
    ).allMatches(text).map((match) => int.parse(match.group(1)!)).toSet();
    final page = _pageLabel.firstMatch(text);
    final costcoVisa = _costcoVisaBranding.hasMatch(text);
    final periodEnd = _period(text, false);
    final isCreditCard =
        costcoVisa ||
        RegExp(
          r'(?:^[ \t]*(?:(?:account[ \t]+type[ \t]*:?[ \t]*)|citibank[ \t]+|citi[ \t]+)?credit[ \t]+card(?:[ \t]+statement)?[ \t]*$|\bDiscover\s+More\s+Card\b)',
          caseSensitive: false,
          multiLine: true,
        ).hasMatch(text);
    final currencyLabels = RegExp(
      r'^[ \t]*(?:(?:billing|statement|account)[ \t]+)?currency\b[^\r\n]*',
      caseSensitive: false,
      multiLine: true,
    ).allMatches(text).map((match) => match.group(0)!).join('\n');
    final currencyEvidence = _currencies(currencyLabels).isNotEmpty
        ? currencyLabels
        : isCreditCard
        ? RegExp(
            r'^[ \t]*(?:(?:statement|account)[ \t]+(?:total[ \t]+)?)?new[ \t]+charges\b[^\r\n]*',
            caseSensitive: false,
            multiLine: true,
          ).allMatches(text).map((match) => match.group(0)!).join('\n')
        : '';
    return StatementExtractionContext(
      confirmedYear: confirmedYear,
      product: costcoVisa ? 'Costco Anywhere Visa' : null,
      isCreditCard: isCreditCard,
      statementYear:
          periodEnd?.year ??
          (explicitYears.length == 1
              ? explicitYears.single
              : explicitYears.isEmpty && yearEvidence.length == 1
              ? yearEvidence.single
              : null),
      pageNumber: page == null ? null : int.tryParse(page.group(1)!),
      pageCount: page == null ? null : int.tryParse(page.group(2)!),
      institution: _institution(text),
      maskedAccountIdentifier: _maskedAccountIdentifier(text),
      periodStart: _period(text, true),
      periodEnd: periodEnd,
      defaultCurrency: _currency(
        currencyEvidence,
        confirmedCurrency ??
            (RegExp(
                  r'\bDiscover\s+More\s+Card\b',
                  caseSensitive: false,
                ).hasMatch(text)
                ? 'USD'
                : null),
      ),
      columns: columns,
      profile: _profile(text),
    );
  }

  static StatementLayoutProfile? _profile(String text) =>
      RegExp(
        r'\b(?:purchase|transaction|posting|post)\s+date\b',
        caseSensitive: false,
      ).hasMatch(text)
      ? const StatementLayoutProfile(
          id: 'generic-date-posting-amount',
          version: 1,
        )
      : null;

  static List<StatementColumn> _columns(List<OcrObservation> observations) {
    final output = <StatementColumn>[];
    String label(OcrObservation observation) =>
        observation.text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    final prefixes = observations
        .where(
          (value) => RegExp(
            r'^(?:sale|transaction|purchase|post|posting)$',
          ).hasMatch(label(value)),
        )
        .toList();
    for (final observation in observations) {
      var value = label(observation);
      if (value == 'date') {
        final prefix = prefixes
            .where(
              (candidate) =>
                  candidate.pageIndex == observation.pageIndex &&
                  candidate.height > 0 &&
                  observation.top > candidate.top &&
                  observation.top - candidate.top <=
                      (candidate.height + observation.height) * 2 &&
                  (candidate.left - observation.left).abs() <=
                      candidate.height + observation.height,
            )
            .firstOrNull;
        if (prefix != null) value = '${label(prefix)} date';
      }
      final role =
          RegExp(r'^(?:sale|transaction|purchase)\s+date$').hasMatch(value)
          ? StatementColumnRole.transactionDate
          : RegExp(
              r'^post(?:ing)?\s+date(?:\s+description(?:\s+amount)?)?$',
            ).hasMatch(value)
          ? StatementColumnRole.postingDate
          : value == 'date'
          ? StatementColumnRole.transactionDate
          : value.contains('description') || value.contains('merchant')
          ? StatementColumnRole.description
          : value == 'amount'
          ? StatementColumnRole.amount
          : value == 'debit'
          ? StatementColumnRole.debit
          : value == 'credit'
          ? StatementColumnRole.credit
          : null;
      if (role != null) {
        output.add(
          StatementColumn(
            role,
            observation.left,
            pageIndex: observation.pageIndex,
          ),
        );
      }
    }
    return output;
  }

  static DateTime? _period(String text, bool first) {
    const date = r'(\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[/-]\d{1,2}[/-]\d{2,4})';
    final match =
        RegExp(
          r'\b(?:statement|billing)\s+period\s*:?\s*' +
              date +
              r'\s*(?:-|–|to|through)\s*' +
              date,
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'\bOPEN\s+TO\s+CLOSE\s+DATE\s*:?\s*' +
              date +
              r'\s*(?:-|–|to|through)\s*' +
              date,
          caseSensitive: false,
        ).firstMatch(text);
    if (match == null) {
      if (!RegExp(
        r'\b(?:statement|billing|period|cycle|from|through)\b',
        caseSensitive: false,
      ).hasMatch(text)) {
        return null;
      }
      final fallback = RegExp(
        r'\b(\d{1,2}[/-]\d{1,2}[/-]\d{2,4})\s*(?:-|–|to|through)\s*'
        r'(\d{1,2}[/-]\d{1,2}[/-]\d{2,4})\b',
        caseSensitive: false,
      ).firstMatch(text);
      if (fallback == null) return null;
      final start = parseDate(fallback.group(1)!);
      final end = parseDate(fallback.group(2)!);
      if (start == null || end == null || end.isBefore(start)) return null;
      return first ? start : end;
    }
    final start = parseDate(match.group(1)!);
    final end = parseDate(match.group(2)!);
    if (start == null || end == null || end.isBefore(start)) return null;
    return first ? start : end;
  }

  static DateTime? parseDate(String input) {
    final parts = input.replaceAll('/', '-').split('-');
    if (parts.length != 3) return null;
    var year = int.tryParse(parts[0].length == 4 ? parts[0] : parts[2]);
    if (year != null && year < 100) year += 2000;
    final month = int.tryParse(parts[0].length == 4 ? parts[1] : parts[0]);
    final day = int.tryParse(parts[0].length == 4 ? parts[2] : parts[1]);
    if (year == null || month == null || day == null) return null;
    final value = DateTime.tryParse(
      '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
    );
    return value != null &&
            value.year == year &&
            value.month == month &&
            value.day == day
        ? value
        : null;
  }

  static final _currencyPatterns = <String, RegExp>{
    'USD': RegExp(r'\bUSD\b|US\$', caseSensitive: false),
    'EUR': RegExp(r'\bEUR\b|€', caseSensitive: false),
    'GBP': RegExp(r'\bGBP\b|£', caseSensitive: false),
    'CAD': RegExp(r'\bCAD\b|CA\$', caseSensitive: false),
    'AUD': RegExp(r'\bAUD\b|AU\$', caseSensitive: false),
    'CNY': RegExp(r'\bCNY\b|CN¥', caseSensitive: false),
  };

  static final _currencyCodeEvidence = RegExp(
    r'\b('
    '${StatementSectionTableInterpreter.currencyCodePattern}'
    r')\b[ \t]*[-−+($€£]*[ \t]*\d[\d,]*\.\d{2}\b|\d\.\d{2}[ \t]*\)?[ \t]+('
    '${StatementSectionTableInterpreter.currencyCodePattern}'
    r')\b|\bcurrency\s*[:\-]?\s*('
    '${StatementSectionTableInterpreter.currencyCodePattern}'
    r')\b',
    caseSensitive: false,
  );

  static List<String> _currencies(String text) => {
    for (final entry in _currencyPatterns.entries)
      if (entry.value.hasMatch(text)) entry.key,
    for (final match in _currencyCodeEvidence.allMatches(text))
      (match.group(1) ?? match.group(2) ?? match.group(3)!).toUpperCase(),
  }.toList(growable: false);

  static String? _currency(String text, [String? fallback]) {
    final candidates = _currencies(text);
    return switch (candidates) {
      [final single] => single,
      [] => fallback,
      _ => null,
    };
  }

  static String? _maskedAccountIdentifier(String text) {
    final match = RegExp(
      r'(?:account|acct|card|ending(?:\s+in)?|last\s*4)[^\d]{0,20}(\d{4})(?!\d)',
      caseSensitive: false,
    ).firstMatch(text);
    return match == null ? null : '••••${match.group(1)}';
  }

  static final _pageLabel = RegExp(
    r'\bpage\s+(\d+)\s*(?:of|/)\s*(\d+)\b',
    caseSensitive: false,
  );

  static final _costcoVisaBranding = RegExp(
    r'^[ \t]*(?:citi[ \t]+)?costco[ \t]+anywhere[ \t]+visa(?:[ \t]*[®™])?'
    r'(?:[ \t]+card[ \t]+by\b|(?:[ \t]+card)?[ \t]*$)',
    multiLine: true,
    caseSensitive: false,
  );

  static String? _institution(String text) {
    final labeled = RegExp(
      r'^(?:institution|bank|issuer)\s*[:\-]\s*(.+)$',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text)?.group(1)?.trim();
    if (labeled != null) return labeled;
    if (_costcoVisaBranding.hasMatch(text) ||
        RegExp(
          r'^[ \t]*(?:citi(?:bank)?(?:[ \t]+(?:checking|credit[ \t]+card(?:[ \t]+statement)?|statement))?|(?:www\.)?citi\.com)[ \t]*$',
          caseSensitive: false,
          multiLine: true,
        ).hasMatch(text)) {
      return 'Citi';
    }
    if (RegExp(
      r'\bDiscover\s+More\s+Card\b',
      caseSensitive: false,
    ).hasMatch(text)) {
      return 'Discover';
    }
    return null;
  }
}

extension on num {
  double min(num other) => this < other ? toDouble() : other.toDouble();
  double max(num other) => this > other ? toDouble() : other.toDouble();
}
