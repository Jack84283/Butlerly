import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

/// Canonical display label for a payment source.
///
/// Card digits are never invented. When a valid stored last-four value exists,
/// it is shown consistently everywhere the payment source is presented.
String paymentSourceDisplayLabel(PaymentSource source) {
  final identity = (source.displayIdentity ?? source.name).trim();
  final lastFour = source.lastFour;
  return lastFour == null ? identity : '$identity •••• $lastFour';
}

/// Credit cards must have four stored digits before they can be saved from UI.
bool paymentSourceRequiresLastFour(PaymentSourceType type) =>
    type == PaymentSourceType.card;


/// Shorten known issuer/product names only when the stored last four is
/// available. Keep custom names intact and fall back on label collisions.
Map<String, String> compactPaymentSourceLabels(List<PaymentSource> sources) {
  final candidates = <String, String>{};
  for (final source in sources) {
    final full = paymentSourceDisplayLabel(source);
    final lastFour = source.lastFour;
    final identity = (source.displayIdentity ?? source.name).trim();
    final normalized = identity.toLowerCase();
    final short = switch (normalized) {
      'citi costco' => 'Citi',
      'discover card' => 'Discover',
      _ => identity,
    };
    candidates[source.id.value] = lastFour == null
        ? full
        : '$short •$lastFour';
  }
  final counts = <String, int>{};
  for (final label in candidates.values) {
    final key = label.toLowerCase();
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return {
    for (final source in sources)
      source.id.value:
          counts[candidates[source.id.value]!.toLowerCase()] == 1
          ? candidates[source.id.value]!
          : paymentSourceDisplayLabel(source),
  };
}
