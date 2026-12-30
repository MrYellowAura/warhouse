import 'package:flutter/painting.dart';

/// The colours a player can give the app. Each has a dark and a light version.
enum ThemeColour {
  burgundy('Burgundy', 344, 0.50),
  green('Green', 152, 0.44),
  red('Red', 2, 0.62),
  grey('Grey', 220, 0.05),
  black('Black', 0, 0),
  navy('Navy', 218, 0.46);

  const ThemeColour(this.label, this._hue, this._saturation);
  final String label;
  final double _hue;
  final double _saturation;
}

/// Cloth of a table: middle, edge, and the light it throws on the room.
typedef FeltColours = ({Color light, Color dark, Color glow});

/// Every colour of the interface around the table. What lies on the felt has
/// colours of its own, see `Felt`, because the felt is dark in every theme.
class Palette {
  const Palette._({
    required this.colour,
    required this.isDark,
    required this.night,
    required this.nightDeep,
    required this.glow,
    required this.slate,
    required this.slateHi,
    required this.line,
    required this.text,
    required this.mist,
    required this.accent,
    required this.accentHi,
    required this.accentDeep,
    required this.onAccent,
    required this.accentTop,
    required this.accentBottom,
    required this.chosen,
    required this.buttonTop,
    required this.buttonBottom,
    required this.buttonLine,
    required this.danger,
    required this.good,
    required this.plate,
    required this.plateHi,
    required this.plateLine,
    required this.felt,
  });

  final ThemeColour colour;
  final bool isDark;

  /// Background of the app, and the shade of fields sunk into it.
  final Color night;
  final Color nightDeep;

  /// Lamplight at the top of a page.
  final Color glow;

  /// Panels, raised controls and borders.
  final Color slate;
  final Color slateHi;
  final Color line;

  /// Main and secondary text.
  final Color text;
  final Color mist;

  /// Marks what matters: headings, selections, the main button.
  final Color accent;
  final Color accentHi;
  final Color accentDeep;
  final Color onAccent;
  final Color accentTop;
  final Color accentBottom;

  /// Background of something selected.
  final Color chosen;

  /// Ordinary buttons.
  final Color buttonTop;
  final Color buttonBottom;
  final Color buttonLine;

  /// Text that warns and text that reassures.
  final Color danger;
  final Color good;

  /// Name plates at the table, dark in every theme.
  final Color plate;
  final Color plateHi;
  final Color plateLine;

  /// The cloth that goes with this theme.
  final FeltColours felt;

  static final Map<(ThemeColour, bool), Palette> _made = {};

  factory Palette.of(ThemeColour colour, {required bool dark}) =>
      _made[(colour, dark)] ??= dark ? _dark(colour) : _light(colour);

  static Color _hsl(ThemeColour c, double lightness, [double saturate = 1]) =>
      HSLColor.fromAHSL(
        1,
        c._hue,
        (c._saturation * saturate).clamp(0, 1),
        lightness,
      ).toColor();

  static FeltColours _feltOf(ThemeColour c) => switch (c) {
    ThemeColour.black => (
      light: const Color(0xFF3A3A3D),
      dark: const Color(0xFF161617),
      glow: const Color(0xFF1B1B1D),
    ),
    ThemeColour.grey => (
      light: const Color(0xFF566070),
      dark: const Color(0xFF262B34),
      glow: const Color(0xFF2A2F38),
    ),
    _ => (
      light: _hsl(c, 0.33, 1.05),
      dark: _hsl(c, 0.15, 1.05),
      glow: _hsl(c, 0.16, 0.9),
    ),
  };

  static Palette _dark(ThemeColour c) {
    // Pure black saves power on OLED screens. The others keep some colour.
    final black = c == ThemeColour.black;
    final lift = c == ThemeColour.grey ? 0.05 : 0.0;
    return Palette._(
      colour: c,
      isDark: true,
      night: black ? const Color(0xFF000000) : _hsl(c, 0.065 + lift),
      nightDeep: black ? const Color(0xFF0A0A0A) : _hsl(c, 0.04 + lift),
      glow: _hsl(c, black ? 0.09 : 0.15 + lift),
      slate: _hsl(c, 0.115 + lift, 0.85),
      slateHi: _hsl(c, 0.18 + lift, 0.75),
      line: _hsl(c, 0.265 + lift, 0.65),
      text: const Color(0xFFF6EFDF),
      mist: _hsl(c, 0.70, 0.30),
      accent: const Color(0xFFD9A441),
      accentHi: const Color(0xFFF2CD7E),
      accentDeep: const Color(0xFFA9762A),
      onAccent: const Color(0xFF22180A),
      accentTop: const Color(0xFFEBC06A),
      accentBottom: const Color(0xFFCF9836),
      chosen: Color.lerp(
        _hsl(c, 0.13 + lift, 0.85),
        const Color(0xFFD9A441),
        0.16,
      )!,
      buttonTop: _hsl(c, 0.245 + lift, 0.75),
      buttonBottom: _hsl(c, 0.18 + lift, 0.8),
      buttonLine: _hsl(c, 0.34 + lift, 0.6),
      danger: const Color(0xFFF08A9A),
      good: const Color(0xFF7CC795),
      plate: _hsl(c, 0.105, 0.7),
      plateHi: _hsl(c, 0.17, 0.75),
      plateLine: _hsl(c, 0.27, 0.6),
      felt: _feltOf(c),
    );
  }

  static Palette _light(ThemeColour c) {
    final accent = switch (c) {
      ThemeColour.black => const Color(0xFF1C1C1E),
      ThemeColour.grey => const Color(0xFF47505E),
      _ => _hsl(c, 0.29, 1.15),
    };
    Color blend(Color to, double t) => Color.lerp(accent, to, t)!;
    const white = Color(0xFFFFFFFF);
    const ink = Color(0xFF000000);
    return Palette._(
      colour: c,
      isDark: false,
      night: _hsl(c, 0.945, 0.7),
      nightDeep: _hsl(c, 0.915, 0.6),
      glow: _hsl(c, 0.985, 0.8),
      slate: _hsl(c, 0.99, 0.6),
      slateHi: _hsl(c, 0.885, 0.6),
      line: _hsl(c, 0.79, 0.5),
      text: _hsl(c, 0.12, 0.7),
      mist: _hsl(c, 0.36, 0.4),
      accent: accent,
      accentHi: blend(ink, 0.12),
      accentDeep: blend(white, 0.25),
      onAccent: white,
      accentTop: blend(white, 0.12),
      accentBottom: blend(ink, 0.10),
      chosen: blend(white, 0.86),
      buttonTop: white,
      buttonBottom: _hsl(c, 0.93, 0.6),
      buttonLine: _hsl(c, 0.74, 0.45),
      danger: const Color(0xFFB3203B),
      good: const Color(0xFF1F7A43),
      plate: _hsl(c, 0.13, 0.7),
      plateHi: _hsl(c, 0.20, 0.75),
      plateLine: _hsl(c, 0.32, 0.6),
      felt: _feltOf(c),
    );
  }
}
