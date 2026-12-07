import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/visual_verification_scenarios.dart';
import '../../integration_test/support/visual_verification_selection.dart';

void main() {
  test('matrix covers approved appearances, accents, locales, and widths', () {
    expect(visualVerificationSeedVersion, 'quiet-ledger-v2');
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

  test(
    'pure host selection registry matches the Flutter scenario registry',
    () {
      expect(
        visualVerificationScenarios.map((scenario) => scenario.id),
        orderedEquals(visualVerificationScenarioIds),
      );
    },
  );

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

  test('focused Compact Home scenarios cover the Task 2 review matrix', () {
    final homeScenarios = visualVerificationScenarios
        .where((scenario) => scenario.applicationState.startsWith('home-'))
        .toList(growable: false);

    expect(homeScenarios.map((scenario) => scenario.viewport.width).toSet(), {
      320,
      390,
    });
    expect(homeScenarios.map((scenario) => scenario.appearance).toSet(), {
      'light',
      'navy',
      'dark',
    });
    expect(homeScenarios.map((scenario) => scenario.accent).toSet(), {
      'butlerRed',
      'skyBlue',
      'green',
    });
    expect(homeScenarios.map((scenario) => scenario.locale).toSet(), {
      'en',
      'es',
      'zh',
    });
    expect(homeScenarios.any((scenario) => scenario.textScale == 1.3), isTrue);
  });

  test('feedback subset covers every required rendered notification state', () {
    final feedbackScenarios = visualVerificationScenarios
        .where((scenario) => scenario.applicationState.startsWith('feedback-'))
        .toList(growable: false);

    expect(feedbackScenarios.map((scenario) => scenario.applicationState), {
      'feedback-success',
      'feedback-information',
      'feedback-warning',
      'feedback-error',
      'feedback-action',
      'feedback-multiline',
      'feedback-persistent-error',
      'feedback-persistent-toast-protected',
    });
    expect(
      feedbackScenarios.map((scenario) => scenario.viewport.width).toSet(),
      {320, 390, 834, 1024, 1280, 1440},
    );
    expect(feedbackScenarios.map((scenario) => scenario.appearance).toSet(), {
      'light',
      'navy',
      'dark',
    });
    expect(feedbackScenarios.map((scenario) => scenario.locale).toSet(), {
      'en',
      'es',
      'zh',
    });
    expect(
      feedbackScenarios.any((scenario) => scenario.textScale == 1.3),
      isTrue,
    );
  });

  test('default and all selections return the complete registry', () {
    expect(
      selectVisualVerificationScenarios(''),
      orderedEquals(visualVerificationScenarios),
    );
    expect(
      selectVisualVerificationScenarios('  '),
      orderedEquals(visualVerificationScenarios),
    );
    expect(
      selectVisualVerificationScenarios('all'),
      orderedEquals(visualVerificationScenarios),
    );
  });

  test('single and multiple selections retain registry ordering', () {
    expect(
      selectVisualVerificationScenarios(
        'compact-320-light-red-home-en',
      ).map((scenario) => scenario.id),
      ['compact-320-light-red-home-en'],
    );
    final selected = selectVisualVerificationScenarios(
      'wide-1440-dark-red-review-en,compact-320-light-red-home-en',
    );
    expect(selected.map((scenario) => scenario.id), [
      'compact-320-light-red-home-en',
      'wide-1440-dark-red-review-en',
    ]);
  });

  test(
    'selection rejects unknown, mixed invalid, and duplicate identifiers',
    () {
      expect(
        () => selectVisualVerificationScenarios('unknown-scenario'),
        throwsArgumentError,
      );
      expect(
        () => selectVisualVerificationScenarios(
          'compact-320-light-red-home-en,unknown-scenario',
        ),
        throwsArgumentError,
      );
      expect(
        () => selectVisualVerificationScenarios(
          'compact-320-light-red-home-en,compact-320-light-red-home-en',
        ),
        throwsArgumentError,
      );
    },
  );

  test('selection rejects malformed empty identifiers', () {
    for (final selection in const [
      ',',
      ' , ',
      ',,',
      'compact-320-light-red-home-en,',
    ]) {
      expect(
        () => selectVisualVerificationScenarios(selection),
        throwsArgumentError,
        reason: selection,
      );
    }
  });

  test('requested configuration records every scenario field', () {
    final metadata = visualVerificationScenarios.first.requestedConfiguration();
    expect(metadata, containsPair('viewportWidth', 320));
    expect(metadata, containsPair('viewportHeight', 700));
    expect(metadata, containsPair('layout', 'compact'));
    expect(metadata, containsPair('appearance', 'light'));
    expect(metadata, containsPair('accent', 'butlerRed'));
    expect(metadata, containsPair('locale', 'en'));
    expect(metadata, containsPair('formattingLocale', 'en-US'));
    expect(metadata, containsPair('textScale', 1));
    expect(metadata, containsPair('applicationState', isNotEmpty));
    expect(metadata, containsPair('route', '/'));
  });
}
