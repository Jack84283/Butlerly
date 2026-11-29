import 'dart:io';

import 'package:butlerly/core/evidence/platform_ocr_recognizer.dart';
import 'package:butlerly/core/evidence/statement_extractor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const path = String.fromEnvironment('PRIVATE_STATEMENT_IMAGE');
  testWidgets('private statement image through the native OCR channel', (
    _,
  ) async {
    final file = File(path);
    if (Platform.isAndroid) {
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (!await file.exists() && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    expect(await file.exists(), isTrue, reason: 'Private fixture unavailable');
    final document = await const PlatformOcrRecognizer().recognize(
      OcrRequest(source: OcrSource.fromPath(path), intent: OcrIntent.statement),
    );
    final result = const LocalStatementExtractor().extractDocument(
      document,
      confirmedYear: 2026,
      confirmedCurrency: 'USD',
    );
    // ignore: avoid_print
    print(result.debugSummary);
    expect(result.institution, 'Citi');
    expect(result.context.product, 'Costco Anywhere Visa');
    expect(result.context.isCreditCard, isTrue);
    expect(result.context.pageNumber, 3);
    expect(result.context.pageCount, 4);
    expect(result.rows.where((row) => row.direction == 'expense').length, 18);
    expect(result.rows.where((row) => row.direction == 'transfer').length, 1);
    expect(result.rows.length, 19);
    expect(result.rows.every((row) => !row.isUnresolved), isTrue);
    expect(
      result.reconciliation!.status,
      StatementReconciliationStatus.matched,
    );
    expect(result.reconciliation!.purchases.toString(), '1066.53');
    expect(result.reconciliation!.payments.toString(), '542.9');
    expect(result.reconciliation!.netActivity.toString(), '523.63');
    final payment = result.rows.singleWhere(
      (row) => row.direction == 'transfer',
    );
    expect(payment.date, isNull);
    expect(payment.postingDate, DateTime(2026, 11, 15));
  }, skip: path.isEmpty);
}
