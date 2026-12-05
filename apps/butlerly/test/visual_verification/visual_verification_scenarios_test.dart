import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/visual_verification_scenarios.dart';

void main() {
  test('matrix covers approved appearances, accents, locales, and widths', () {
    expect(visualVerificationSeedVersion, 'quiet-ledger-v1');
    expect(
      visualVerificationScenarios
          .map((scenario) => scenario.appearance)
          .toSet(),
      {'light', 'navy', 'dark'},
    );
    expect(
      visualVerificationScenarios.map((scenario) => scenario.accent).toSet(),
      {'butlerRed', 'skyBlue', 'green'},
    );
    expect(
      visualVerificationScenarios.map((scenario) => scenario.locale).toSet(),
      {'en', 'es', 'zh'},
    );
    expect(
      visualVerificationScenarios
          .map((scenario) => scenario.textScale)
          .where((scale) => scale > 1)
          .toSet(),
      {1.3},
    );

    final sizes = visualVerificationScenarios
        .map((scenario) => scenario.viewport)
        .toSet();
    expect(sizes.any((size) => size.width == 320), isTrue);
    expect(sizes.any((size) => size.width == 390), isTrue);
    expect(sizes.any((size) => size.width == 834), isTrue);
    expect(sizes.any((size) => size.width == 1024), isTrue);
    expect(sizes.any((size) => size.width == 1280), isTrue);
    expect(sizes.any((size) => size.width == 1440), isTrue);
    expect(
      visualVerificationScenarios.any(
        (scenario) => scenario.layout == 'wide-promoted-tablet-landscape',
      ),
      isTrue,
    );
  });

  test('matrix covers all nine independent appearance/accent resolutions', () {
    final resolutions = visualVerificationScenarios
        .map((scenario) => '${scenario.appearance}/${scenario.accent}')
        .toSet();
    expect(resolutions, {
      'light/butlerRed',
      'light/skyBlue',
      'light/green',
      'navy/butlerRed',
      'navy/skyBlue',
      'navy/green',
      'dark/butlerRed',
      'dark/skyBlue',
      'dark/green',
    });
  });

  test('selection is ordered and rejects unknown scenario identifiers', () {
    final selected = selectVisualVerificationScenarios(
      'wide-1440-dark-red-review-en,compact-320-light-red-home-en',
    );
    expect(selected.map((scenario) => scenario.id), [
      'compact-320-light-red-home-en',
      'wide-1440-dark-red-review-en',
    ]);
    expect(
      () => selectVisualVerificationScenarios('unknown-scenario'),
      throwsArgumentError,
    );
  });

  test('metadata records every reproducibility field', () {
    final metadata = visualVerificationScenarios.first.metadata(
      commitSha: 'abc123',
      platform: 'macOS',
      captureTarget: 'macos',
    );
    expect(metadata, containsPair('commitSha', 'abc123'));
    expect(metadata, containsPair('dataSeed', visualVerificationSeedVersion));
    expect(metadata, containsPair('viewportWidth', 320));
    expect(metadata, containsPair('viewportHeight', 700));
    expect(metadata, containsPair('appearance', 'light'));
    expect(metadata, containsPair('accent', 'butlerRed'));
    expect(metadata, containsPair('locale', 'en'));
    expect(metadata, containsPair('textScale', 1));
    expect(metadata, containsPair('applicationState', isNotEmpty));
    expect(metadata, containsPair('route', '/'));
  });
}
