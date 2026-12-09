import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iPad landscape uses wide even below desktop breakpoint', () {
    expect(
      ButlerlyLayout.modeForWidth(980, tabletLandscape: true),
      ButlerlyLayoutMode.wide,
    );
    expect(ButlerlyLayout.modeForWidth(744), ButlerlyLayoutMode.compact);
    expect(ButlerlyLayout.modeForWidth(980), ButlerlyLayoutMode.medium);
    expect(ButlerlyLayout.modeForWidth(1100), ButlerlyLayoutMode.wide);
  });

  testWidgets('tablet promotion respects both exact viewport boundaries', (
    tester,
  ) async {
    for (final (size, expected) in [
      (const Size(800, 500), ButlerlyLayoutMode.compact),
      (const Size(801, 499), ButlerlyLayoutMode.medium),
      (const Size(801, 500), ButlerlyLayoutMode.wide),
      (const Size(834, 600), ButlerlyLayoutMode.wide),
      (const Size(834, 834), ButlerlyLayoutMode.medium),
      (const Size(834, 1112), ButlerlyLayoutMode.medium),
      (const Size(1023, 499), ButlerlyLayoutMode.medium),
      (const Size(1024, 499), ButlerlyLayoutMode.wide),
    ]) {
      ButlerlyLayoutMode? mode;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size),
          child: Builder(
            builder: (context) {
              mode = effectiveButlerlyLayoutMode(context, size.width);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(mode, expected, reason: '$size');
    }
  });

  testWidgets('shared motion respects the disabled-animation preference', (
    tester,
  ) async {
    for (final disabled in [false, true, false]) {
      final durations = <Duration>[];
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: disabled),
          child: Builder(
            builder: (context) {
              for (final duration in [
                ButlerlyMotion.fast,
                ButlerlyMotion.standard,
                ButlerlyMotion.deliberate,
              ]) {
                durations.add(ButlerlyMotion.responsive(context, duration));
              }
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(
        durations,
        disabled
            ? List<Duration>.filled(3, Duration.zero)
            : const [
                Duration(milliseconds: 120),
                Duration(milliseconds: 200),
                Duration(milliseconds: 300),
              ],
      );
    }
  });
}
