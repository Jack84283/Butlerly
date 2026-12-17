import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:test/test.dart';

void main() {
  test('candidate generalizes marked identifiers without merging variants', () {
    final candidate = confirmedMerchantRegexCandidate('COSTCO WHSE #0147');
    expect(candidate, isNotNull);
    final regex = RegExp(candidate!, caseSensitive: false);
    expect(regex.hasMatch('Costco WHSE #0422'), isTrue);
    expect(regex.hasMatch('COSTCO GAS #0422'), isFalse);
    expect(regex.hasMatch('COSTCO WHSE #0422 EXTRA'), isFalse);
  });

  test('candidate escapes literal regex metacharacters', () {
    final candidate = confirmedMerchantRegexCandidate('SHOP (A)* STORE 123');
    expect(candidate, isNotNull);
    final regex = RegExp(candidate!);
    expect(regex.hasMatch('SHOP (A)* STORE 456'), isTrue);
    expect(regex.hasMatch('SHOP AAA STORE 456'), isFalse);
  });

  test('candidate rejects unmarked numbers and weak evidence', () {
    expect(confirmedMerchantRegexCandidate('Studio 54'), isNull);
    expect(confirmedMerchantRegexCandidate('76 Gas'), isNull);
    expect(confirmedMerchantRegexCandidate('ABC #123'), isNull);
    expect(confirmedMerchantRegexCandidate('COSTCO WHSE'), isNull);
  });
}
