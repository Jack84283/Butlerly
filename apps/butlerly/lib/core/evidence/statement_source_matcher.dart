import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';

/// Returns a source only when statement evidence identifies one active source.
PaymentSource? confidentlyMatchStatementSource({
  required String? maskedAccountIdentifier,
  required String? institution,
  required Iterable<PaymentSource> sources,
}) {
  final lastFour = RegExp(
    r'(\d{4})$',
  ).firstMatch(maskedAccountIdentifier ?? '')?.group(1);
  if (lastFour == null) return null;
  final normalizedInstitution = _normalizeIssuer(institution);
  final identifierMatches = sources
      .where(
        (source) =>
            source.status == PaymentSourceStatus.active &&
            source.lastFour == lastFour,
      )
      .toList(growable: false);
  if (identifierMatches.length == 1) {
    final source = identifierMatches.single;
    final issuer = _normalizeIssuer(source.issuer);
    return normalizedInstitution == null ||
            issuer == null ||
            issuer == normalizedInstitution
        ? source
        : null;
  }
  if (normalizedInstitution == null) {
    return null;
  }
  final issuerMatches = identifierMatches
      .where(
        (source) => _normalizeIssuer(source.issuer) == normalizedInstitution,
      )
      .toList(growable: false);
  return issuerMatches.length == 1 ? issuerMatches.single : null;
}

String? _normalizeIssuer(String? value) {
  final issuer = value?.trim().toLowerCase();
  return switch (issuer) {
    null || '' => null,
    'citibank' || 'citi bank' => 'citi',
    _ => issuer,
  };
}
