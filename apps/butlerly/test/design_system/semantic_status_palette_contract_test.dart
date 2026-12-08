import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'all nine palettes preserve approved accent-independent status roles',
    () {
      for (final accent in ButlerlyColorTheme.values) {
        final light = AppTheme.lightFor(
          accent,
        ).extension<ButlerlySemanticColors>()!;
        final navy = AppTheme.navyFor(
          accent,
        ).extension<ButlerlySemanticColors>()!;
        final dark = AppTheme.darkFor(
          accent,
        ).extension<ButlerlySemanticColors>()!;
        expect(light.success, const Color(0xFF287A52));
        expect(light.warning, const Color(0xFF916814));
        expect(light.error, const Color(0xFFB5444C));
        expect(light.info, const Color(0xFF356F9F));
        for (final colors in [navy, dark]) {
          expect(colors.success, const Color(0xFF4DBA7A));
          expect(colors.warning, const Color(0xFFD4A85B));
          expect(colors.error, const Color(0xFFE16C72));
        }
        expect(navy.info, const Color(0xFF8CC1FF));
        expect(dark.info, const Color(0xFF6DA7D8));
      }
    },
  );
}
