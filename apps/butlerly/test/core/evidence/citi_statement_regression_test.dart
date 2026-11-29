import 'package:butlerly/core/evidence/ocr_contract.dart';
import 'package:butlerly/core/evidence/statement_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

const statement = r'''
Costco Anywhere Visa Card by Citi
Page 3 of 4
Account number ending in: 1234
CARDHOLDER SUMMARY
New Charges USD 36.81
ACCOUNT SUMMARY
Sale Date Post Date Description Amount
Payments, Credits and Adjustments
    11/15 AUTOPAY -$542.90
Standard Purchases
10/20 10/21 EXAMPLE MARKET $22.82
11/17 11/17 EXAMPLE FUEL $13.99
Fees Charged
TOTAL FEES FOR THIS PERIOD $0.00
Interest Charged
TOTAL INTEREST FOR THIS PERIOD $0.00
2026 totals year-to-date
Interest charge calculation
PURCHASES
Standard Purch 18.99% $0.00 $0.00
''';

const reference = r'''
Costco Anywhere Visa Card by Citi
Page 3 of 4
Account number ending in: 1234
CARDHOLDER SUMMARY
New Charges USD 1,066.53
ACCOUNT SUMMARY
Sale Date Post Date Description Amount
Payments, Credits and Adjustments
    11/15 AUTOPAY -$542.90
Standard Purchases
10/20 10/21 MARKET ONE $14.59
10/20 10/21 POSTAL SERVICES $23.15
10/23 10/23 GROCERY SHOP $22.75
10/29 10/29 MARKET ONE $14.82
10/29 10/29 GROCERY SHOP $20.26
10/30 10/30 GROCERY SHOP $13.66
11/01 11/01 HARDWARE STORE $93.32
11/01 11/01 WHOLESALE SHOP $392.81
11/04 11/04 MARKET ONE $14.82
11/06 11/06 GROCERY SHOP $41.91
11/11 11/11 GROCERY SHOP $14.47
11/12 11/12 MARKET ONE $14.82
11/13 11/13 GROCERY SHOP $39.39
11/13 11/13 DIGITAL SHOP $2.99
11/16 11/16 SUBSCRIPTION $20.00
11/17 11/17 ROAD SERVICE $226.98
11/17 11/17 FUEL SHOP $13.99
11/17 11/17 FUEL SHOP $81.80
Fees Charged
TOTAL FEES FOR THIS PERIOD $0.00
Interest Charged
TOTAL INTEREST FOR THIS PERIOD $0.00
2026 totals year-to-date
Interest charge calculation
Standard Purch 18.99% $0.00 $0.00
''';

List<OcrObservation> structured(String text) {
  final output = <OcrObservation>[];
  var top = .02;
  void add(String text, double left, double width) {
    output.add(
      OcrObservation(
        text: text,
        left: left,
        top: top,
        width: width,
        height: .009,
        confidence: .99,
        order: output.length,
      ),
    );
  }

  final date = RegExp(
    r'^(\d+/\d+)\s+(?:(\d+/\d+)\s+)?(.+?)\s+(-?\$)([\d,.]+)$',
  );
  for (final line in text.trim().split('\n')) {
    if (line.startsWith('Sale Date ')) {
      add('Sale', .05, .05);
      add('Post', .17, .05);
      top += .014;
      add('Date', .05, .05);
      add('Date', .17, .05);
      add('Description', .27, .20);
      add('Amount', .92, .07);
    } else if (date.firstMatch(line.trim()) case final matched?) {
      final postingOnly = line.startsWith(' ');
      if (matched.group(3) == 'POSTAL SERVICES') add('000000', .01, .02);
      add(matched.group(1)!, postingOnly ? .17 : .05, .06);
      if (matched.group(2) case final posting?) add(posting, .17, .06);
      add(matched.group(3)!, .27, .40);
      if (matched.group(4) == r'-$') add('-', .88, .01);
      add(r'$', .90, .01);
      add(matched.group(5)!, .92, .07);
    } else {
      add(line, .05, .75);
    }
    top += .022;
  }
  return output;
}

void main() {
  for (final withGeometry in [false, true]) {
    test('exact reference totals with geometry=$withGeometry', () {
      final text = '$reference\nBilling period: 10/19/2026 - 11/18/2026';
      final result = LocalStatementExtractor.fromObservations(
        text,
        withGeometry ? structured(text) : [],
      );
      expect(result.rows, hasLength(19));
      final summary = result.reconciliation!;
      expect(summary.status, StatementReconciliationStatus.matched);
      expect(summary.completeDocument, isFalse);
      expect(summary.purchaseCount, 18);
      expect(summary.purchases.toString(), '1066.53');
      expect(summary.paymentCount, 1);
      expect(summary.payments.toString(), '542.9');
      expect(summary.fees.toString(), '0');
      expect(summary.interest.toString(), '0');
      expect(summary.netActivity.toString(), '523.63');
      final payment = result.rows.singleWhere(
        (row) => row.direction == 'transfer',
      );
      expect(payment.date, isNull);
      expect(payment.postingDate, DateTime(2026, 11, 15));
      expect(payment.effectiveDate, payment.postingDate);
      expect(result.rows[1].date, DateTime(2026, 10, 20));
      expect(result.rows[1].postingDate, DateTime(2026, 10, 21));
      expect(result.rows.where((row) => row.amount == '14.82'), hasLength(3));
      expect(
        result.rows.where((row) => row.description == 'FUEL SHOP'),
        hasLength(2),
      );
    });
  }

  test('only a confirmed year or explicit period resolves short dates', () {
    final noCurrency = reference.replaceFirst('USD ', '');
    final ambiguous = LocalStatementExtractor.fromObservations(
      '$noCurrency\n2025 totals year-to-date',
      [],
    );
    expect(ambiguous.context.statementYear, isNull);
    expect(ambiguous.context.defaultCurrency, isNull);
    final confirmed = LocalStatementExtractor.fromObservations(
      noCurrency,
      [],
      confirmedYear: 2026,
      confirmedCurrency: 'USD',
    );
    expect(confirmed.rows.every((row) => !row.isUnresolved), isTrue);
    expect(
      confirmed.reconciliation!.status,
      StatementReconciliationStatus.matched,
    );
  });

  test('cross-year period resolves each date independently', () {
    const text =
        'Costco Anywhere Visa Card by Citi\n'
        'Billing period 12/19/2025 - 01/18/2026\n'
        'Sale Date Post Date Description Amount\n'
        'Purchases\n'
        '12/31 01/02 MARKET USD 10.00\n';
    final row = LocalStatementExtractor.parse(text).single;
    expect(row.date, DateTime(2025, 12, 31));
    expect(row.postingDate, DateTime(2026, 1, 2));
  });

  test(
    'a second page continues the section and keeps ambiguous credit in review',
    () {
      final first = structured(reference.split('Fees Charged').first);
      final second = structured(
        '11/18 11/18 LAST MARKET \$15.01\n'
        'Payments and Credits\n'
        '11/18 11/18 MARKET REFUND -\$3.30\n'
        '11/18 11/18 ADJUSTMENT -\$2.17\n'
        'Fees Charged\n'
        '11/18 11/18 RETURNED PAYMENT FEE \$25.00\n'
        'Interest Charged\n'
        '11/18 11/18 PURCHASE INTEREST \$2.72\n'
        'Interest charge calculation\n'
        'Standard Purch 18.99% \$0.00 \$0.00',
      );
      final result = LocalStatementExtractor.fromObservations(reference, [
        ...first,
        for (final value in second)
          OcrObservation(
            text: value.text,
            confidence: value.confidence,
            left: value.left,
            top: value.top,
            width: value.width,
            height: value.height,
            order: first.length + value.order,
            pageIndex: 1,
          ),
      ], confirmedYear: 2026);
      final tail = result.rows.skip(19).toList();
      expect(tail.map((row) => row.direction), [
        'expense',
        'refund',
        null,
        'expense',
        'expense',
      ]);
      expect(
        tail[2].unresolvedReason,
        StatementUnresolvedReason.unresolvedDirection,
      );
      expect(result.reconciliation!.fees.toString(), '25');
      expect(result.reconciliation!.interest.toString(), '2.72');
      expect(result.reconciliation!.netActivity, isNull);
    },
  );

  test(
    'known card without section evidence does not infer expenses from a sign',
    () {
      final result = LocalStatementExtractor.fromObservations(
        'Credit card statement\n2026-11-17 ADJUSTMENT -\$23.20 USD',
        [],
      );
      final row = result.rows.single;
      expect(row.direction, isNull);
      expect(
        row.unresolvedReason,
        StatementUnresolvedReason.unresolvedDirection,
      );
      expect(
        result.reconciliation!.status,
        StatementReconciliationStatus.insufficientInformation,
      );
    },
  );

  test(
    'currency mentions in card descriptions do not resolve billed dollars',
    () {
      final text = reference
          .replaceFirst('USD ', '')
          .replaceFirst('POSTAL SERVICES', 'POSTAL SERVICES EUR BRANCH')
          .replaceFirst(
            'CARDHOLDER SUMMARY',
            'Original amount EUR 10.00\nCARDHOLDER SUMMARY',
          );
      final unconfirmed = LocalStatementExtractor.fromObservations(
        text,
        [],
        confirmedYear: 2026,
      );
      expect(unconfirmed.context.defaultCurrency, isNull);
      expect(unconfirmed.rows.every((row) => row.currency == null), isTrue);
      final confirmed = LocalStatementExtractor.fromObservations(
        text,
        [],
        confirmedYear: 2026,
        confirmedCurrency: 'USD',
      );
      expect(confirmed.rows.every((row) => row.currency == 'USD'), isTrue);
    },
  );

  test('trailing billing currency preserves payment and refund signs', () {
    const text =
        'Costco Anywhere Visa Card by Citi\n'
        'Sale Date Post Date Description Amount\n'
        'Standard Purchases\n'
        '11/10 11/11 STORE REFUND 10.00 CR USD\n'
        'Payments and Credits\n'
        '11/15 AUTOPAY 542.90 CR USD';
    final result = LocalStatementExtractor.fromObservations(
      text,
      [],
      confirmedYear: 2026,
    );
    expect(result.rows.map((row) => row.direction), ['refund', 'transfer']);
    expect(result.rows.map((row) => row.currency), ['USD', 'USD']);
  });

  test('unsigned refund and misplaced payment stay out of purchases', () {
    const text =
        'Costco Anywhere Visa Card by Citi\n'
        'Billing Currency USD\n'
        'Sale Date Post Date Description Amount\n'
        'Standard Purchases\n'
        '11/15 11/16 EXAMPLE MERCHANT REFUND \$20.00\n'
        '11/17 11/18 AUTOPAY \$542.90';
    final rows = LocalStatementExtractor.fromObservations(
      text,
      [],
      confirmedYear: 2026,
    ).rows;
    expect(rows, hasLength(2));
    expect(rows.map((row) => row.direction), everyElement(isNull));
    expect(rows.map((row) => row.isUnresolved), everyElement(isTrue));
  });

  test('in-period posting date resolves an adjacent prior-cycle sale date', () {
    const text =
        'Costco Anywhere Visa Card by Citi\n'
        'Billing Period 01/01/2026 - 01/31/2026\nBilling Currency USD\n'
        'Sale Date Post Date Description Amount\n'
        'Purchases\n12/31 01/02 MARKET \$12.00\n'
        'Payments and Credits\n12/31 01/02 AUTOPAY -\$542.90';
    final rows = LocalStatementExtractor.fromObservations(text, []).rows;
    expect(rows.map((row) => row.date), everyElement(DateTime(2025, 12, 31)));
    expect(
      rows.map((row) => row.postingDate),
      everyElement(DateTime(2026, 1, 2)),
    );
    expect(rows.last.effectiveDate, DateTime(2025, 12, 31));
  });

  test('generic payment tables retain posting-only date provenance', () {
    const text =
        'Credit Card Statement\nBilling Currency USD\n'
        'Sale Date Post Date Description Amount\n'
        '    11/15 AUTOPAY -\$542.90';
    final bounded = LocalStatementExtractor.fromObservations(
      text,
      structured(text),
      confirmedYear: 2026,
      confirmedCurrency: 'USD',
    ).rows.single;
    expect(bounded.direction, 'transfer');
    expect(bounded.date, isNull);
    expect(bounded.postingDate, DateTime(2026, 11, 15));
    expect(bounded.isUnresolved, isFalse);
    final textual = LocalStatementExtractor.fromObservations(
      'Credit Card Statement\nBilling Currency USD\n'
      'Post Date Description Amount\n2026-11-15 AUTOPAY -\$542.90',
      [],
    ).rows.single;
    expect(textual.date, isNull);
    expect(textual.postingDate, DateTime(2026, 11, 15));
  });

  test('posting-only card tables still classify their named sections', () {
    const text =
        'Citi Credit Card Statement\nBilling Currency USD\n'
        'Post Date Description Amount\n'
        'Payments, Credits and Adjustments\n11/15 AUTOPAY -\$542.90\n'
        'Standard Purchases\n11/17 MARKET \$14.82\n'
        'Fees Charged\n11/17 RETURNED PAYMENT FEE \$10.00\n'
        'Interest Charged\n11/17 PURCHASE INTEREST \$3.00';
    final observations =
        structured(
          text
              .replaceFirst('Post Date', 'Sale Date Post Date')
              .replaceAllMapped(
                RegExp(r'^11/', multiLine: true),
                (_) => '    11/',
              ),
        )..removeWhere(
          (cell) => cell.left == .05 && ['Sale', 'Date'].contains(cell.text),
        );
    for (final input in [<OcrObservation>[], observations]) {
      final result = LocalStatementExtractor.fromObservations(
        text,
        input,
        confirmedYear: 2026,
      );
      expect(result.rows.map((row) => row.kind.name), [
        'payment',
        'purchase',
        'fee',
        'interest',
      ]);
      expect(result.rows.map((row) => row.date), everyElement(isNull));
      expect(
        result.rows.map((row) => row.postingDate),
        everyElement(isNotNull),
      );
      expect(result.rows.first.effectiveDate, DateTime(2026, 11, 15));
      expect(
        result.rows.skip(1).map((row) => row.isUnresolved),
        everyElement(isTrue),
      );
      expect(result.reconciliation!.purchaseCount, 1);
    }
  });

  test('single payment dates in text preserve visible column evidence', () {
    const text =
        'Costco Anywhere Visa Card by Citi\n'
        'Billing Currency USD\n'
        'Sale Date  Post Date  Description  Amount\n'
        'Payments and Credits\n'
        '11/15                 AUTOPAY     -\$542.90\n'
        '           11/16      AUTOPAY     -\$542.90\n'
        '11/17 AUTOPAY -\$542.90';
    final rows = LocalStatementExtractor.fromObservations(
      text,
      [],
      confirmedYear: 2026,
    ).rows;
    expect(rows.map((row) => row.date), [DateTime(2026, 11, 15), null, null]);
    expect(rows.map((row) => row.postingDate), [
      null,
      DateTime(2026, 11, 16),
      null,
    ]);
    expect(rows.last.isUnresolved, isTrue);
  });

  test('a recognized bank-side Citi card payment stays out of expenses', () {
    final row = LocalStatementExtractor.parse(
      '2026-11-17 CITIBANK CREDIT CARD PAYMENT -\$542.90 USD',
    ).single;
    expect(row.direction, 'transfer');
  });

  test(
    'issuer-prefixed card statement heading keeps adjustments unresolved',
    () {
      for (final issuer in ['Citi', 'Citibank']) {
        final result = LocalStatementExtractor.fromObservations(
          '$issuer Credit Card Statement\n2026-11-17 ADJUSTMENT -\$23.20 USD',
          [],
        );
        expect(result.institution, 'Citi');
        expect(result.context.isCreditCard, isTrue);
        expect(result.rows.single.direction, isNull);
      }
    },
  );

  test('ordinary bank debit card purchases remain expenses', () {
    final row = LocalStatementExtractor.parse(
      r'2026-11-17 DEBIT CARD PURCHASE MARKET -$42.90 USD',
    ).single;
    expect(row.direction, 'expense');
  });

  test('bank amount currency markers take precedence over billing currency', () {
    for (final (amount, currency) in [
      (r'US$42.90', 'USD'),
      (r'CA$42.90', 'CAD'),
      (r'AU$42.90', 'AUD'),
      ('€42.90', 'EUR'),
      ('£42.90', 'GBP'),
    ]) {
      final result = LocalStatementExtractor.fromObservations(
        'Billing Currency CNY\n2026-11-17 DEBIT CARD PURCHASE MARKET $amount DR',
        [],
      );
      expect(result.rows.single.currency, currency);
      expect(result.rows.single.amount, '42.9');
      expect(result.rows.single.description, 'DEBIT CARD PURCHASE MARKET');
      expect(result.rows.single.direction, 'expense');
    }
  });

  test('bank merchant words next to dates are not currency evidence', () {
    const rowText = '04/11/2026 ALL STAR MARKET -25.00';
    for (final (heading, currency) in [
      ('Billing Currency USD\n', 'USD'),
      ('', null),
    ]) {
      final result = LocalStatementExtractor.fromObservations(
        '$heading$rowText',
        [],
      );
      expect(result.rows.single.currency, currency);
      expect(result.rows.single.description, 'ALL STAR MARKET');
    }
  });

  test(
    'bank row currencies do not fill other rows or borrow merchant cells',
    () {
      const text =
          '2026-11-17 FIRST MARKET CHF 25.00 DR\n'
          '2026-11-18 SECOND MARKET -15.00';
      final unconfirmed = LocalStatementExtractor.fromObservations(text, []);
      expect(unconfirmed.rows.map((row) => row.currency), ['CHF', null]);
      final confirmed = LocalStatementExtractor.fromObservations(
        text,
        [],
        confirmedCurrency: 'USD',
      );
      expect(confirmed.rows.map((row) => row.currency), ['CHF', 'USD']);
      const observations = [
        OcrObservation(
          text: '2026-11-17',
          confidence: .99,
          left: .05,
          top: .2,
          width: .12,
          height: .02,
          order: 0,
        ),
        OcrObservation(
          text: 'ALL',
          confidence: .99,
          left: .27,
          top: .2,
          width: .05,
          height: .02,
          order: 1,
        ),
        OcrObservation(
          text: '-25.00',
          confidence: .99,
          left: .9,
          top: .2,
          width: .08,
          height: .02,
          order: 2,
        ),
      ];
      final bounded = LocalStatementExtractor.fromObservations(
        'Billing Currency USD\n2026-11-17 ALL -25.00',
        observations,
      );
      expect(bounded.rows.single.currency, 'USD');
      expect(bounded.rows.single.description, 'ALL');
    },
  );
  test('bank card payment evidence works in either descriptor order', () {
    for (final (text, direction) in [
      (r'2026-11-17 AUTOPAY TO CITIBANK CREDIT CARD -$542.90 USD', 'transfer'),
      (r'2026-11-17 CREDIT CARD PAYMENT -$542.90 USD', 'transfer'),
      (r'2026-11-17 CITI CARD PYMT -$542.90 USD', 'transfer'),
      (r'2026-11-17 CITICARD PAYMENT -$542.90 USD', 'transfer'),
      (r'2026-11-17 CITI CARD PYMT RETURNED -$542.90 USD', null),
      (r'2026-11-17 CREDIT CARD ADJUSTMENT -$542.90 USD', null),
      (r'2026-11-17 CITIBANK PERSONAL LOAN PAYMENT -$542.90 USD', null),
      (r'2026-11-17 DEBIT CARD PAYMENT TO MARKET -$42.90 USD', null),
      (r'2026-11-17 CITI CARD PYMT RETURNED +$542.90 USD', null),
      (r'2026-11-17 CITI CARD PYMT RETURNED $542.90 CR USD', null),
      (r'2026-11-17 CITI CARD PYMT -$542.90 CR USD', null),
    ]) {
      final row = LocalStatementExtractor.fromObservations(
        text,
        [],
      ).rows.single;
      expect(row.direction, direction, reason: text);
      if (direction == null) expect(row.isUnresolved, isTrue);
    }
  });

  test('sectionless receiving card payments accept explicit credit markers', () {
    for (final (marker, direction) in [
      ('CR', 'transfer'),
      ('CREDIT', 'transfer'),
      ('DR', null),
    ]) {
      final result = LocalStatementExtractor.fromObservations(
        'Citi Credit Card Statement\n2026-11-17 PAYMENT RECEIVED \$542.90 $marker USD',
        [],
      );
      expect(result.rows.single.direction, direction);
      expect(result.rows.single.isUnresolved, direction == null);
    }
  });

  test('card autopay reversals stay unresolved in both parser profiles', () {
    for (final text in [
      'Credit Card Statement\n2026-11-17 AUTOPAY REVERSAL -\$542.90 USD',
      'Costco Anywhere Visa Card by Citi\n'
          'Billing Currency USD\nSale Date Post Date Description Amount\n'
          'Payments and Credits\n    11/17 AUTOPAY RETURNED -\$542.90',
    ]) {
      final row = LocalStatementExtractor.fromObservations(
        text,
        [],
        confirmedYear: 2026,
      ).rows.single;
      expect(row.direction, isNull);
      expect(row.isUnresolved, isTrue);
    }
  });

  test('explicit foreign amounts take precedence over card currency', () {
    const text =
        'Citi Credit Card Statement\nBilling Currency USD\n'
        'Sale Date Post Date Description Amount\nPurchases\n'
        '11/17 11/18 FIRST MARKET CHF 42.90\n'
        '11/19 11/20 SECOND MARKET 22.34 CHF';
    final result = LocalStatementExtractor.fromObservations(
      text,
      [],
      confirmedYear: 2026,
    );
    expect(result.rows.map((row) => row.currency), ['CHF', 'CHF']);
    expect(result.rows.map((row) => row.description), [
      'FIRST MARKET',
      'SECOND MARKET',
    ]);
    expect(result.rows.map((row) => row.amount), ['42.90', '22.34']);
    for (final (summary, status) in [
      (
        r'New Charges $65.24',
        StatementReconciliationStatus.insufficientInformation,
      ),
      ('New Charges CHF 65.24', StatementReconciliationStatus.matched),
    ]) {
      final withSummary = LocalStatementExtractor.fromObservations(
        text.replaceFirst(
          'Sale Date',
          'Cardholder Summary\n$summary\nSale Date',
        ),
        [],
        confirmedYear: 2026,
      );
      expect(withSummary.context.defaultCurrency, 'USD');
      expect(withSummary.reconciliation!.status, status);
    }
  });

  test(
    'standalone credit and adjustment headers isolate ambiguous credits',
    () {
      const text =
          'Citi Credit Card Statement\nBilling Currency USD\n'
          'Sale Date Post Date Description Amount\n'
          'Credits\n11/16 11/16 BONUS \$5.00\n'
          'Standard Purchases\n11/17 11/17 MARKET \$14.82\n'
          'Adjustments\n11/18 11/18 PROMOTIONAL CREDIT \$25.00';
      for (final observations in [<OcrObservation>[], structured(text)]) {
        final result = LocalStatementExtractor.fromObservations(
          text,
          observations,
          confirmedYear: 2026,
        );
        expect(result.rows.map((row) => row.direction), [
          null,
          'expense',
          null,
        ]);
        expect(result.reconciliation!.purchaseCount, 1);
        expect(result.reconciliation!.purchases.toString(), '14.82');
      }
    },
  );

  test('signed merchant returns differ from returned payments', () {
    const text =
        'Costco Anywhere Visa Card by Citi\n'
        'Billing Currency USD\n'
        'Sale Date Post Date Description Amount\n'
        'Standard Purchases\n'
        '11/15 11/16 EXAMPLE STORE RETURN -\$35.00\n'
        'Payments and Credits\n'
        '11/17 11/18 RETURNED PAYMENT -\$35.00';
    final rows = LocalStatementExtractor.fromObservations(
      text,
      [],
      confirmedYear: 2026,
    ).rows;
    expect(rows.map((row) => row.direction), ['refund', null]);
  });

  test('a combined OCR header still identifies the Citi card product', () {
    final result = LocalStatementExtractor.fromObservations(
      'Costco Anywhere Visa Card by C1t1 OTHER VISA',
      [],
    );
    expect(result.institution, 'Citi');
    expect(result.context.product, 'Costco Anywhere Visa');
    expect(result.context.isCreditCard, isTrue);
  });

  test('Citi payment text cannot change the bank statement issuer', () {
    final result = LocalStatementExtractor.fromObservations(
      'CHASE CHECKING\nAccount ending in 1234\n'
      r'2026-11-17 CITI CARD EPAY -$542.90 USD',
      [],
    );
    expect(result.institution, isNull);
    expect(result.maskedAccountIdentifier, '••••1234');
    expect(result.rows.single.direction, 'transfer');
  });

  test('partial New Charges scope comes from the containing summary', () {
    for (final (heading, status) in [
      ('Cardholder Summary', StatementReconciliationStatus.matched),
      (
        'Account Summary',
        StatementReconciliationStatus.insufficientInformation,
      ),
      (
        'Statement Overview',
        StatementReconciliationStatus.insufficientInformation,
      ),
    ]) {
      final text = statement.replaceFirst('CARDHOLDER SUMMARY', heading);
      for (final input in [<OcrObservation>[], structured(text)]) {
        final result = LocalStatementExtractor.fromObservations(
          text,
          input,
          confirmedYear: 2026,
        );
        expect(result.reconciliation!.status, status, reason: heading);
      }
    }
  });

  test(
    'complete statement with unclassified credit is insufficient, not mismatch',
    () {
      const text =
          'Citi Credit Card Statement\nBilling Currency USD\nPage 1 of 1\n'
          'Statement Total New Charges USD 14.82\n'
          'Sale Date Post Date Description Amount\nPurchases\n'
          '11/04 11/05 MARKET \$14.82\n'
          'Payments, Credits and Adjustments\n11/06 11/07 UNSPECIFIED CREDIT -\$3.00';
      final result = LocalStatementExtractor.fromObservations(
        text,
        structured(text),
        confirmedYear: 2026,
      );
      expect(result.reconciliation!.completeDocument, isTrue);
      expect(result.rows.last.direction, isNull);
      expect(
        result.reconciliation!.status,
        StatementReconciliationStatus.insufficientInformation,
      );
    },
  );

  test('geometry attaches New Charges to the matching summary amount', () {
    final observations = structured(reference);
    final index = observations.indexWhere(
      (value) => value.text.startsWith('New Charges'),
    );
    final original = observations.removeAt(index);
    observations.addAll([
      OcrObservation(
        text: 'New Charges',
        left: .06,
        top: original.top + .004,
        width: .12,
        height: .009,
        confidence: .90,
        order: original.order,
      ),
      OcrObservation(
        text: r'$1,066.53',
        left: .87,
        top: original.top,
        width: .07,
        height: .013,
        confidence: .9,
        order: observations.length + 1,
      ),
      OcrObservation(
        text: 'Card ending in 1234',
        left: .81,
        top: original.top - .009,
        width: .13,
        height: .009,
        confidence: .93,
        order: observations.length + 2,
      ),
    ]);
    final result = LocalStatementExtractor.fromObservations(
      reference,
      observations,
    );
    expect(
      result.reconciliation!.status,
      StatementReconciliationStatus.matched,
    );
  });

  test(
    'an explicit statement-wide summary reconciles complete captured pages',
    () {
      for (final (reported, secondPage, expected) in [
        ('21.03', 2, StatementReconciliationStatus.matched),
        ('22.00', 2, StatementReconciliationStatus.mismatch),
        ('21.03', 1, StatementReconciliationStatus.insufficientInformation),
      ]) {
        final first =
            'Costco Anywhere Visa Card by Citi\n'
            'Page 1 of 2\n'
            'Statement Total New Charges USD $reported\n'
            'Sale Date Post Date Description Amount\n'
            'Purchases\n'
            '11/04 11/05 FIRST SHOP \$14.82';
        final second =
            'Page $secondPage of 2\n'
            'Sale Date Post Date Description Amount\n'
            'Purchases\n'
            '11/17 11/18 NEXT SHOP \$6.21';
        final result =
            LocalStatementExtractor.fromObservations('$first\n$second', [
              ...structured(first),
              for (final cell in structured(second))
                OcrObservation(
                  text: cell.text,
                  confidence: cell.confidence,
                  left: cell.left,
                  top: cell.top,
                  width: cell.width,
                  height: cell.height,
                  pageIndex: 1,
                  order: 100 + cell.order,
                ),
            ], confirmedYear: 2026);
        expect(result.rows, hasLength(2));
        expect(result.reconciliation!.status, expected);
      }
    },
  );

  test('indented OCR text retains merchant details and a wrapped amount', () {
    const text =
        'Costco Anywhere Visa Card by Citi\n'
        'Billing Currency USD\nSale Date Post Date Description Amount\n'
        'Purchases\n'
        '01/03 01/04 FIRST SHOP 10.00\n'
        '    BRANCH DETAILS\n'
        '01/05 01/06 SECOND SHOP\n'
        '    BRANCH DETAILS 12.00';
    final rows = LocalStatementExtractor.fromObservations(
      text,
      [],
      confirmedYear: 2026,
    ).rows;
    expect(rows.map((row) => row.description), [
      'FIRST SHOP BRANCH DETAILS',
      'SECOND SHOP BRANCH DETAILS',
    ]);
    expect(rows.map((row) => row.amount), ['10.00', '12.00']);
    expect(rows.map((row) => row.direction), ['expense', 'expense']);
  });

  test('dated balances and summary sections cannot become purchase rows', () {
    const text =
        'Citi Credit Card Statement\nBilling Currency USD\n'
        'Sale Date Post Date Description Amount\nPurchases\n'
        '11/04 11/05 TOTAL WINE \$14.82\n'
        '11/05 11/05 STATEMENT BALANCE \$25.00\n'
        '11/05 11/05 STATEMENT TOTAL NEW CHARGES \$17.54\n'
        '11/05 11/05 TOTAL PURCHASES \$17.54\n'
        'Account Summary\n11/06 11/07 BILLING DETAILS \$20.00\n'
        'Purchases\n11/07 11/08 MARKET \$2.72';
    for (final input in [<OcrObservation>[], structured(text)]) {
      final result = LocalStatementExtractor.fromObservations(
        text,
        input,
        confirmedYear: 2026,
      );
      expect(result.rows.map((row) => row.description), [
        'TOTAL WINE',
        'MARKET',
      ]);
      expect(result.reconciliation!.purchases.toString(), '17.54');
    }
  });

  test('combined charge section classifies a wrapped fee and interest', () {
    const text =
        'Citi Credit Card Statement\nBilling Currency USD\n'
        'Page 1 of 1\nStatement Total New Charges USD 42.54\n'
        'Sale Date Post Date Description Amount\n'
        'Purchases\n11/04 11/05 MARKET 14.82\n'
        'Fees and Interest Charged\n11/06 11/07 RETURNED PAYMENT\n'
        '    FEE 25.00\n11/07 11/08 PURCHASE INTEREST 2.72\n'
        'TOTAL INTEREST FOR THIS PERIOD 2.72';
    final extraction = LocalStatementExtractor.fromObservations(
      text,
      [],
      confirmedYear: 2026,
    );
    expect(extraction.rows.map((row) => row.kind.name), [
      'purchase',
      'fee',
      'interest',
    ]);
    expect(extraction.reconciliation!.fees.toString(), '25');
    expect(extraction.reconciliation!.interest.toString(), '2.72');
    expect(extraction.rows.every((row) => !row.isUnresolved), isTrue);
    expect(extraction.reconciliation!.completeDocument, isTrue);
    expect(
      extraction.reconciliation!.status,
      StatementReconciliationStatus.insufficientInformation,
    );
  });

  for (final indented in [false, true]) {
    test(
      'bounded OCR handles a trailing amount with indentation=$indented',
      () {
        const text =
            'Costco Anywhere Visa Card by Citi\n'
            'Billing Currency USD\nSale Date Post Date Description Amount\n'
            'Purchases\n'
            '01/03 01/04 FIRST SHOP \$10.00';
        final observations = structured(text);
        final merchant = observations.singleWhere(
          (cell) => cell.text == 'FIRST SHOP',
        );
        final amount = observations.singleWhere((cell) => cell.text == '10.00');
        observations.removeWhere((cell) => cell.text == r'$');
        observations.remove(amount);
        for (final (value, left, width) in [
          (
            indented ? 'BRANCH DETAILS' : 'SECOND SHOP',
            merchant.left + (indented ? .007 : 0),
            merchant.width,
          ),
          (amount.text, amount.left, amount.width),
        ]) {
          observations.add(
            OcrObservation(
              text: value,
              confidence: .98,
              left: left,
              width: width,
              top: merchant.top + .016,
              height: merchant.height,
              order: observations.length,
            ),
          );
        }
        final rows = LocalStatementExtractor.fromObservations(
          text,
          observations,
          confirmedYear: 2026,
        ).rows;
        if (!indented) {
          expect(rows.map((row) => row.description), [
            'FIRST SHOP',
            'SECOND SHOP',
          ]);
          expect(rows.map((row) => row.amount), [null, '10.00']);
          expect(rows.every((row) => row.isUnresolved), isTrue);
          return;
        }
        final row = rows.single;
        expect(row.description, 'FIRST SHOP BRANCH DETAILS');
        expect(row.amount, '10.00');
        expect(row.direction, 'expense');
      },
    );
  }

  test(
    'a description-only observation is retained without altering the prior purchase',
    () {
      const text =
          'Citi Credit Card Statement\nBilling Currency USD\n'
          'Sale Date Post Date Description Amount\nPurchases\n'
          '01/03 01/04 FIRST SHOP \$10.00';
      final observations = structured(text);
      final original = observations.singleWhere(
        (cell) => cell.text == 'FIRST SHOP',
      );
      observations.add(
        OcrObservation(
          text: 'SECOND SHOP',
          confidence: .98,
          left: original.left,
          top: original.top + .016,
          width: original.width,
          height: original.height,
          order: observations.length,
        ),
      );
      final rows = LocalStatementExtractor.fromObservations(
        text,
        observations,
        confirmedYear: 2026,
      ).rows;
      expect(rows.map((row) => row.description), ['FIRST SHOP', 'SECOND SHOP']);
      expect(rows.first.isUnresolved, isFalse);
      expect(rows.last.amount, isNull);
      expect(rows.last.isUnresolved, isTrue);
    },
  );

  test('a wrapped payment classifies using its complete description', () {
    const text =
        'Costco Anywhere Visa Card by Citi\n'
        'Billing Currency USD\n'
        'Sale Date Post Date Description Amount\n'
        'Payments and Credits\n'
        '    11/15 PAYMENT -\$542.90';
    final observations = structured(text);
    final merchant = observations.singleWhere((cell) => cell.text == 'PAYMENT');
    observations.add(
      OcrObservation(
        text: 'THANK YOU',
        confidence: .98,
        left: merchant.left + .007,
        top: merchant.top + .016,
        width: .18,
        height: .009,
        order: observations.length,
      ),
    );
    final row = LocalStatementExtractor.fromObservations(
      text,
      observations,
      confirmedYear: 2026,
    ).rows.single;
    expect(row.description, 'PAYMENT THANK YOU');
    expect(row.direction, 'transfer');
    expect(row.postingDate, DateTime(2026, 11, 15));
  });

  test('side-by-side transaction tables keep their rows independent', () {
    const left =
        'New Charges USD 14.82\n'
        'Sale Date Post Date Description Amount\n'
        'Purchases\n'
        '11/04 11/05 LEFT SHOP \$14.82';
    const right =
        'Sale Date Post Date Description Amount\n'
        'Payments and Credits\n'
        '    11/15 AUTOPAY -\$542.90';
    List<OcrObservation> band(String text, double start, int order) => [
      for (final cell in structured(text))
        OcrObservation(
          text: cell.text,
          confidence: cell.confidence,
          left: start + cell.left * .42,
          top: cell.top,
          width: cell.width * .42,
          height: cell.height,
          order: order + cell.order,
        ),
    ];
    const unlabelled =
        'Sale Date Post Date Description Amount\n'
        '11/04 11/05 RIGHT SHOP \$18.10';
    final shared = LocalStatementExtractor.fromObservations(
      'Billing Currency USD\n$left\n$unlabelled',
      [...band(left, .03, 0), ...band(unlabelled, .53, 100)],
      confirmedYear: 2026,
    );
    expect(shared.rows.map((row) => row.description), [
      'LEFT SHOP',
      'RIGHT SHOP',
    ]);
    expect(shared.rows.last.isUnresolved, isTrue);
    final laterPage = structured(
      'Sale Date Post Date Description Amount\n'
      'Purchases\n'
      '11/17 11/18 NEXT PAGE SHOP \$6.21',
    );
    final result = LocalStatementExtractor.fromObservations(
      'Credit card statement USD\n$left\n$right',
      [
        ...band(left, .03, 0),
        ...band(right, .53, 100),
        for (final value in laterPage)
          OcrObservation(
            text: value.text,
            confidence: value.confidence,
            left: value.left,
            top: value.top,
            width: value.width,
            height: value.height,
            order: 200 + value.order,
            pageIndex: 1,
          ),
      ],
      confirmedYear: 2026,
    );
    expect(result.rows.map((row) => row.description), [
      'LEFT SHOP',
      'NEXT PAGE SHOP',
      'AUTOPAY',
    ]);
    expect(result.rows.map((row) => row.direction), [
      'expense',
      'expense',
      'transfer',
    ]);
    expect(result.rows.last.postingDate, DateTime(2026, 11, 15));
    expect(
      result.reconciliation!.status,
      StatementReconciliationStatus.insufficientInformation,
    );
  });

  test('an incomplete page cannot establish a shortage', () {
    final partial = reference.replaceFirst('1,066.53', '1,066.54');
    final full = partial.replaceFirst('Page 3 of 4', 'Page 1 of 1');
    expect(
      LocalStatementExtractor.fromObservations(
        partial,
        [],
      ).reconciliation!.status,
      StatementReconciliationStatus.insufficientInformation,
    );
    expect(
      LocalStatementExtractor.fromObservations(full, []).reconciliation!.status,
      StatementReconciliationStatus.mismatch,
    );
  });

  test('full-width card text preserves payment and purchases only', () {
    final result = LocalStatementExtractor.fromObservations(statement, []);
    final rows = result.rows;
    expect(rows.map((row) => (row.description, row.amount, row.direction)), [
      ('AUTOPAY', '542.90', 'transfer'),
      ('EXAMPLE MARKET', '22.82', 'expense'),
      ('EXAMPLE FUEL', '13.99', 'expense'),
    ]);
    expect(result.institution, 'Citi');
    expect(result.context.statementYear, 2026);

    expect(result.context.periodStart, isNull);
    expect(rows.first.date, isNull);
  });
}
