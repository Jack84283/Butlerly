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
        expect(light.success, const Color(0xFF226D48));
        expect(light.warning, const Color(0xFF805B10));
        expect(light.error, const Color(0xFFA53C45));
        expect(light.info, const Color(0xFF2D638F));
        for (final colors in [navy, dark]) {
          expect(colors.success, const Color(0xFF62CD90));
          expect(colors.error, const Color(0xFFF49DA1));
        }
        expect(navy.warning, const Color(0xFFDFB76C));
        expect(dark.warning, const Color(0xFFD4A85B));
        expect(navy.info, const Color(0xFF8CC1FF));
        expect(dark.info, const Color(0xFF82B9E8));
      }
    },
  );
}
