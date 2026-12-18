import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 17);
  final source = PaymentSourceId('card');
  const descriptor = 'COSTCO WHSE #0422';

  Merchant owner(String id, {PaymentSourceId? scope, bool inferred = false}) {
    final merchantId = MerchantId(id);
    return Merchant(
      id: merchantId,
      name: id,
      normalizationPatterns: [
        MerchantNormalizationPattern(
          id: MerchantNormalizationPatternId('pattern.$id'),
          merchantId: merchantId,
          pattern: confirmedMerchantRegexCandidate('COSTCO WHSE #0147')!,
          kind: MerchantPatternKind.regex,
          paymentSourceId: scope,
          provenance: inferred
              ? MerchantAliasProvenance.inferred
              : MerchantAliasProvenance.userConfirmed,
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );
  }

  test(
    'scoped regex precedes global regex and preserves business variants',
    () {
      final scoped = owner('scoped', scope: source);
      final global = owner('global');
      final values = [scoped, global];
      expect(
        resolveMerchantFromEvidence(
          values,
          descriptor,
          paymentSourceId: source,
        ),
        scoped,
      );
      expect(resolveMerchantFromEvidence(values, descriptor), global);
      expect(resolveMerchantFromEvidence(values, 'COSTCO GAS #0422'), isNull);
    },
  );

  test('inactive source cannot apply scoped regex', () {
    final scoped = owner('scoped', scope: source);
    final global = owner('global');
    expect(
      resolveMerchantFromEvidence(
        [scoped, global],
        descriptor,
        paymentSourceId: source,
        allowScopedRegex: false,
      ),
      global,
    );
  });

  test('resolver checks persisted payment source status', () async {
    final scoped = owner('scoped', scope: source);
    final sources = _Sources(
      PaymentSource(id: source, name: 'Card', type: PaymentSourceType.card),
    );
    final resolver = MerchantResolutionService(
      _Catalog([scoped]),
      paymentSources: sources,
    );
    expect(await resolver.resolve(descriptor, paymentSourceId: source), scoped);
    sources.value = PaymentSource(
      id: source,
      name: 'Card',
      type: PaymentSourceType.card,
      status: PaymentSourceStatus.archived,
    );
    expect(await resolver.resolve(descriptor, paymentSourceId: source), isNull);
  });

  test('competing regex owners block fallback', () {
    final a = owner('alpha', scope: source);
    final b = owner('beta', scope: source);
    expect(
      hasAmbiguousMerchantOwnership(
        [a, b],
        descriptor,
        paymentSourceId: source,
      ),
      isTrue,
    );
    expect(
      resolveMerchantFromEvidence(
        [a, b],
        descriptor,
        paymentSourceId: source,
        fallback: () => a,
      ),
      isNull,
    );
  });

  test('inferred regex is not authoritative', () {
    expect(
      resolveMerchantFromEvidence([owner('guess', inferred: true)], descriptor),
      isNull,
    );
  });

  test('exact ownership precedes conflicting regex rules', () {
    final exact = Merchant(id: MerchantId('exact'), name: 'COSTCO WHSE');
    expect(
      resolveMerchantFromEvidence([owner('regex'), exact], descriptor),
      exact,
    );
  });
}

final class _Sources implements PaymentSourceRepository {
  _Sources(this.value);

  PaymentSource value;

  @override
  Future<PaymentSource?> findById(PaymentSourceId id) async =>
      id == value.id ? value : null;

  @override
  Future<List<PaymentSource>> listAll() async => [value];

  @override
  Future<void> save(PaymentSource source) async {
    value = source;
  }
}

final class _Catalog implements MerchantRepository {
  _Catalog(this.values);

  final List<Merchant> values;

  @override
  Future<Merchant?> findById(MerchantId id) async =>
      values.where((value) => value.id == id).firstOrNull;

  @override
  Future<List<Merchant>> listAll() async => values;

  @override
  Future<void> save(Merchant merchant) async {}
}
