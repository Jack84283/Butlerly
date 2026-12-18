import 'dart:collection';

import '../errors/domain_error.dart';
import '../value_objects/domain_id.dart';

enum MerchantMatchingStatus { active, archived }

enum MerchantAliasProvenance { unknown, userConfirmed, manual, inferred }

final class MerchantAlias {
  MerchantAlias({
    required this.id,
    required this.merchantId,
    required String alias,
    String? normalizedAlias,
    this.paymentSourceId,
    this.provenance = MerchantAliasProvenance.unknown,
    this.status = MerchantMatchingStatus.active,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : alias = _required(alias, 'alias'),
       normalizedAlias = _normalized(normalizedAlias, alias),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc() {
    if (this.normalizedAlias.isEmpty) {
      invalid(
        code: DomainErrorCode.emptyValue,
        field: 'normalizedAlias',
        message: 'A merchant alias must contain matchable text.',
      );
    }
  }

  final MerchantAliasId id;
  final MerchantId merchantId;
  final String alias;
  final String normalizedAlias;

  /// Null aliases are global. A value scopes this alias to that stable source.
  final PaymentSourceId? paymentSourceId;
  final MerchantAliasProvenance provenance;
  final MerchantMatchingStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  MerchantAlias archive(DateTime at) => MerchantAlias(
    id: id,
    merchantId: merchantId,
    alias: alias,
    normalizedAlias: normalizedAlias,
    paymentSourceId: paymentSourceId,
    provenance: provenance,
    status: MerchantMatchingStatus.archived,
    createdAt: createdAt,
    updatedAt: at,
  );
}

enum MerchantPatternKind { substring, regex }

final class MerchantNormalizationPattern {
  MerchantNormalizationPattern({
    required this.id,
    required this.merchantId,
    required String pattern,
    String? normalizedPattern,
    this.kind = MerchantPatternKind.substring,
    this.paymentSourceId,
    this.provenance = MerchantAliasProvenance.unknown,
    this.status = MerchantMatchingStatus.active,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : pattern = _required(pattern, 'pattern'),
       normalizedPattern = kind == MerchantPatternKind.regex
           ? pattern.trim()
           : _normalized(normalizedPattern, pattern),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc() {
    if (kind == MerchantPatternKind.substring && paymentSourceId != null) {
      invalid(
        code: DomainErrorCode.invalidState,
        field: 'paymentSourceId',
        message: 'Substring patterns cannot be scoped to a payment source.',
      );
    }
    if (this.normalizedPattern.isEmpty) {
      invalid(
        code: DomainErrorCode.emptyValue,
        field: 'normalizedPattern',
        message: 'A normalization pattern must contain matchable text.',
      );
    }
  }

  final MerchantNormalizationPatternId id;
  final MerchantId merchantId;
  final String pattern;
  final String normalizedPattern;
  final MerchantPatternKind kind;
  final PaymentSourceId? paymentSourceId;
  final MerchantAliasProvenance provenance;
  final MerchantMatchingStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  MerchantNormalizationPattern archive(DateTime at) =>
      MerchantNormalizationPattern(
        id: id,
        merchantId: merchantId,
        pattern: pattern,
        normalizedPattern: normalizedPattern,
        kind: kind,
        paymentSourceId: paymentSourceId,
        provenance: provenance,
        status: MerchantMatchingStatus.archived,
        createdAt: createdAt,
        updatedAt: at,
      );
}

UnmodifiableListView<MerchantAlias> immutableAliases(
  Iterable<MerchantAlias> values,
) => UnmodifiableListView(List.of(values));

UnmodifiableListView<MerchantNormalizationPattern> immutablePatterns(
  Iterable<MerchantNormalizationPattern> values,
) => UnmodifiableListView(List.of(values));

String normalizeMerchantName(String value) {
  var normalized = value.toLowerCase().trim();
  // Square statement descriptors use an explicit `SQ *` marker. Strip only
  // that marker, not a bare `sq`, so legitimate merchant names stay intact.
  normalized = normalized.replaceFirst(RegExp(r'^sq\s*\*\s*'), '');
  // Remove store/location identifiers only when the source marks them as
  // identifiers. Standalone numbers can be business-significant (for example,
  // Studio 54 or 76 Gas) and must remain part of the merchant identity.
  normalized = normalized.replaceAll(
    RegExp(r'\b(?:store|location)\s*#?\s*\d{2,}\b'),
    ' ',
  );
  normalized = normalized.replaceAll(RegExp(r'#\s*\d{2,}\b'), ' ');
  // Unmarked trailing statement IDs are commonly store or terminal numbers.
  // Preserve shorter and non-trailing numbers that can identify the business.
  normalized = normalized.replaceFirst(RegExp(r'\b\d{3,}$'), '');
  // Keep non-Latin merchant text intact; never transliterate into English.
  normalized = normalized.replaceAll(
    RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    ' ',
  );
  return normalized.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Reconstructs keys produced before database version 25.
///
/// Migration and historical backup restore use this only to distinguish
/// derived legacy keys from explicit user-provided normalized values.
String normalizeLegacyMerchantNameV24(String value) {
  var normalized = value.toLowerCase().trim();
  normalized = normalized.replaceAll(
    RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    ' ',
  );
  normalized = normalized.replaceAll(
    RegExp(r'\b(store|location|#)?\s*\d{2,}\b'),
    ' ',
  );
  return normalized.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _normalized(String? value, String fallback) => normalizeMerchantName(
  value == null || value.trim().isEmpty ? fallback : value,
);

String _required(String value, String field) {
  final normalized = value.trim();
  if (normalized.isEmpty) {
    invalid(
      code: DomainErrorCode.emptyValue,
      field: field,
      message: '$field is required.',
    );
  }
  return normalized;
}

/// Conservative candidate generation for explicitly confirmed descriptors.
/// Only marked numeric store identifiers are generalized. The remaining
/// descriptor is escaped literally, retaining business-significant words.
String? confirmedMerchantRegexCandidate(String descriptor) {
  final text = descriptor.trim();
  if (text.length > 256 || text.contains('\n') || text.contains('\r')) {
    return null;
  }
  final marker = RegExp(
    r'^(.*?)(\s+#\s*|\s+(?:store|location)\s*#?\s*)(\d{2,12})$',
    caseSensitive: false,
  ).firstMatch(text);
  if (marker == null) return null;
  final prefix = marker.group(1)!;
  if (normalizeMerchantName(prefix).length < 5 ||
      !RegExp(r'\p{L}', unicode: true).hasMatch(prefix)) {
    return null;
  }
  return '^${RegExp.escape(prefix)}${RegExp.escape(marker.group(2)!)}'
      r'\d{2,12}$';
}

/// Accept only the bounded, anchored grammar emitted by candidate generation.
/// Decode the escaped literal prefix and regenerate the expression. Arbitrary
/// imported regex syntax is never executed.
final _confirmedRegexCache = <String, RegExp?>{};

RegExp? compileConfirmedMerchantRegex(String expression) {
  if (expression.length > 512) return null;
  if (_confirmedRegexCache.containsKey(expression)) {
    final cached = _confirmedRegexCache.remove(expression);
    _confirmedRegexCache[expression] = cached;
    return cached;
  }
  final result = _compileConfirmedMerchantRegex(expression);
  if (_confirmedRegexCache.length >= 256) {
    _confirmedRegexCache.remove(_confirmedRegexCache.keys.first);
  }
  _confirmedRegexCache[expression] = result;
  return result;
}

RegExp? _compileConfirmedMerchantRegex(String expression) {
  const suffix = r'\d{2,12}$';
  if (!expression.startsWith('^') ||
      !expression.endsWith(suffix) ||
      expression.length > 512) {
    return null;
  }
  final escaped = expression.substring(1, expression.length - suffix.length);
  final literal = StringBuffer();
  for (var index = 0; index < escaped.length; index++) {
    if (escaped[index] == r'\') {
      if (++index >= escaped.length) return null;
    }
    literal.write(escaped[index]);
  }
  if (confirmedMerchantRegexCandidate('${literal}12') != expression) {
    return null;
  }
  return RegExp(expression, caseSensitive: false, unicode: true);
}

bool matchesConfirmedMerchantRegex(String expression, String descriptor) {
  final text = descriptor.trim();
  if (text.length > 256 || text.contains('\n') || text.contains('\r')) {
    return false;
  }
  return compileConfirmedMerchantRegex(expression)?.hasMatch(text) ?? false;
}
