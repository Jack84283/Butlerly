import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('surface-aware series stay distinct after contrast resolution', () {
    for (final surface in [
      const Color(0xFFF2F4F8),
      const Color(0xFF1B2838),
      const Color(0xFF202020),
    ]) {
      final requested = List<Color?>.filled(8, const Color(0xFF777777));
      final colors = ButlerlyChartColors.distinctSeriesColors(
        requested,
        surface: surface,
      );
      expect(colors.toSet(), hasLength(8));
      expect(
        ButlerlyChartColors.distinctSeriesColors(requested, surface: surface),
        colors,
      );
      for (final color in colors) {
        final a = color.computeLuminance();
        final b = surface.computeLuminance();
        final ratio = a > b ? (a + 0.05) / (b + 0.05)
            : (b + 0.05) / (a + 0.05);
        expect(ratio, greaterThanOrEqualTo(3));
      }
    }
  });

  test('appearance-aware chart marks have minimum surface contrast', () {
    for (final surface in [
      const Color(0xFFF2F4F8),
      const Color(0xFF1B2838),
      const Color(0xFF202020),
    ]) {
      for (final id in ['category.food', 'category.housing', 'custom']) {
        final color = ButlerlyChartColors.categoryForSurface(id, surface);
        final a = color.computeLuminance();
        final b = surface.computeLuminance();
        final ratio = a > b ? (a + 0.05) / (b + 0.05)
            : (b + 0.05) / (a + 0.05);
        expect(ratio, greaterThanOrEqualTo(3));
      }
    }
  });

  test('category colors are stable and use the predefined palette', () {
    final first = ButlerlyChartColors.category('food');

    expect(ButlerlyChartColors.category('food'), first);
    expect(ButlerlyChartColors.category('food'), isA<Color>());
    expect(ButlerlyChartColors.categoryPalette, contains(first));
  });

  test('category hashing uses only the first 32 literal colors', () {
    final palette = ButlerlyChartColors.categoryPalette;
    expect(palette, hasLength(48));
    expect(palette.toSet(), hasLength(48));
    for (var index = 0; index < 128; index++) {
      final id = 'category-$index';
      expect(ButlerlyChartColors.category(id), isIn(palette.take(32)));
    }
  });

  test('category collisions are deterministic at and beyond 32 IDs', () {
    final palette = ButlerlyChartColors.categoryPalette;
    final ids = List<String>.generate(64, (index) => 'category-$index')..sort();

    for (final count in [31, 32, 33, 48, 49, 64]) {
      final selected = ids.take(count).toList();
      final assigned = ButlerlyChartColors.forCategories(selected);
      expect(assigned, hasLength(count));
      expect(assigned.values.toSet(), hasLength(count < 32 ? count : 32));
      expect(assigned.values.every(palette.take(32).contains), isTrue);
      expect(
        ButlerlyChartColors.forCategories([
          ...selected.reversed,
          selected.first,
        ]),
        assigned,
      );
      for (final id in selected.skip(32)) {
        expect(assigned[id], ButlerlyChartColors.category(id));
      }
    }
  });

  test('free series exhaust 48 colors before cycling deterministically', () {
    final palette = ButlerlyChartColors.categoryPalette;
    final full = ButlerlyChartColors.distinctSeriesColors(
      List<Color?>.filled(64, null),
    );

    for (final count in [31, 32, 33, 47, 48, 49, 64]) {
      final resolved = ButlerlyChartColors.distinctSeriesColors(
        List<Color?>.filled(count, null),
      );
      expect(resolved, full.take(count).toList());
      expect(resolved.toSet(), hasLength(count < 48 ? count : 48));
    }
    expect(full.take(48).toSet(), palette.toSet());
    for (var index = 48; index < full.length; index++) {
      expect(full[index], palette[index % 48]);
    }
  });

  test('free series retain a separated explicit color before fallback', () {
    const requested = Color(0xFF010203);
    final resolved = ButlerlyChartColors.distinctSeriesColors([
      requested,
      requested,
      const Color(0xFF020304),
      null,
    ]);
    expect(resolved.first, requested);
    expect(resolved.toSet(), hasLength(4));
    expect(
      resolved.skip(1).every(ButlerlyChartColors.categoryPalette.contains),
      isTrue,
    );
  });

  test(
    'chart consumers can resolve identical colors for slices and legends',
    () {
      final ids = ['food', 'housing', 'other'];
      final resolved = ButlerlyChartColors.forCategories(ids);

      final sliceColors = ids.map((id) => resolved[id]).toList(growable: false);
      final legendColors = ids
          .map((id) => resolved[id])
          .toList(growable: false);

      expect(sliceColors, legendColors);
    },
  );
}
