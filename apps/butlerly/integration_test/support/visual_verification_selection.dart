const visualVerificationScenarioIds = <String>[
  'compact-320-light-red-home-en',
  'compact-390-light-blue-transactions-es',
  'medium-834-light-green-analysis-zh',
  'promoted-834x600-navy-red-review-en',
  'wide-1024-navy-blue-transactions-zh',
  'wide-1280-navy-green-transactions-es-large',
  'wide-1440-dark-red-review-en',
  'compact-390-dark-blue-home-zh-large',
  'compact-390-navy-green-home-es',
  'wide-1024-dark-green-transactions-es',
  'feedback-compact-320-light-red-success-en',
  'feedback-compact-390-navy-green-information-es',
  'feedback-medium-834-dark-green-warning-zh',
  'feedback-wide-1024-navy-blue-error-en',
  'feedback-wide-1280-dark-green-action-es',
  'feedback-compact-390-dark-blue-multiline-zh-large',
  'feedback-wide-1440-light-red-persistent-en',
  'feedback-wide-1024-dark-red-persistent-toast-protected-en',
];

List<String> selectVisualVerificationScenarioIds(String selection) {
  final normalized = selection.trim();
  if (normalized.isEmpty || normalized == 'all') {
    return visualVerificationScenarioIds;
  }
  final tokens = normalized.split(',').map((value) => value.trim()).toList();
  if (tokens.any((value) => value.isEmpty)) {
    throw ArgumentError.value(
      selection,
      'selection',
      'Visual-verification scenario identifiers cannot be empty.',
    );
  }
  final requested = <String>{};
  final duplicates = <String>{};
  for (final token in tokens) {
    if (!requested.add(token)) duplicates.add(token);
  }
  if (duplicates.isNotEmpty) {
    throw ArgumentError.value(
      selection,
      'selection',
      'Duplicate visual-verification scenarios: ${duplicates.join(', ')}',
    );
  }
  final unknown = requested.difference(visualVerificationScenarioIds.toSet());
  if (unknown.isNotEmpty) {
    throw ArgumentError.value(
      selection,
      'selection',
      'Unknown visual-verification scenarios: ${unknown.join(', ')}',
    );
  }
  final selected = visualVerificationScenarioIds
      .where(requested.contains)
      .toList(growable: false);
  if (selected.isEmpty) {
    throw ArgumentError.value(
      selection,
      'selection',
      'At least one visual-verification scenario is required.',
    );
  }
  return selected;
}
