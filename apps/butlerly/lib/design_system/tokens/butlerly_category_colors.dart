import 'package:flutter/material.dart';

/// Persistent category identity colors. These are deliberately independent of
/// ButlerlySemanticColors: application theme describes surfaces, while this
/// palette describes the category itself.
enum ButlerlyCategoryColorId {
  coral,
  orange,
  green,
  blue,
  purple,
  teal,
  gold,
  slate,
}

abstract final class ButlerlyCategoryColors {
  static const palette = <ButlerlyCategoryColorId, Color>{
    ButlerlyCategoryColorId.coral: Color(0xFFB42333),
    ButlerlyCategoryColorId.orange: Color(0xFFC65D00),
    ButlerlyCategoryColorId.green: Color(0xFF2F855A),
    ButlerlyCategoryColorId.blue: Color(0xFF2878B5),
    ButlerlyCategoryColorId.purple: Color(0xFF6B4FA1),
    ButlerlyCategoryColorId.teal: Color(0xFF007C83),
    ButlerlyCategoryColorId.gold: Color(0xFF8A6411),
    ButlerlyCategoryColorId.slate: Color(0xFF4B5563),
  };

  // Chart presentation only. Persistent category identity remains unchanged.
  static const navyChartPalette = <ButlerlyCategoryColorId, Color>{
    ButlerlyCategoryColorId.coral: Color(0xFFF07883),
    ButlerlyCategoryColorId.orange: Color(0xFFF4A261),
    ButlerlyCategoryColorId.green: Color(0xFF62CD90),
    ButlerlyCategoryColorId.blue: Color(0xFF79B8ED),
    ButlerlyCategoryColorId.purple: Color(0xFFB39DDB),
    ButlerlyCategoryColorId.teal: Color(0xFF53C9CB),
    ButlerlyCategoryColorId.gold: Color(0xFFE4C16E),
    ButlerlyCategoryColorId.slate: Color(0xFFA5B4C7),
  };

  static const darkChartSlate = Color(0xFFB4B4B4);

  static Color chartColor(ButlerlyCategoryColorId id, Color surface) {
    if (surface.computeLuminance() > 0.5) return color(id);
    if (id == ButlerlyCategoryColorId.slate &&
        surface.r == surface.g &&
        surface.g == surface.b) {
      return darkChartSlate;
    }
    return navyChartPalette[id]!;
  }

  static const whiteGlyph = Colors.white;

  static Color color(ButlerlyCategoryColorId id) => palette[id]!;
}
