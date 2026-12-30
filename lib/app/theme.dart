import 'package:flutter/material.dart';

import 'palette.dart';

export 'palette.dart';

/// Colours of the chosen theme. See docs/ARCHITECTURE.md, section 2.
///
/// Read them while building or painting. The app rebuilds everything when the
/// theme changes, so they may be used without a `BuildContext`.
abstract final class Brand {
  static Palette get palette => _palette;
  static Palette _palette = Palette.of(ThemeColour.burgundy, dark: true);

  /// Fewer shadows and textures, for slow devices.
  static bool lite = false;

  static bool get isDark => palette.isDark;

  /// Only for the app itself, which rebuilds the interface afterwards.
  static void use(Palette palette) => _palette = palette;

  static Color get night => _palette.night;
  static Color get nightDeep => _palette.nightDeep;
  static Color get glow => _palette.glow;
  static Color get slate => _palette.slate;
  static Color get slateHi => _palette.slateHi;
  static Color get line => _palette.line;
  static Color get text => _palette.text;
  static Color get mist => _palette.mist;
  static Color get brass => _palette.accent;
  static Color get brassHi => _palette.accentHi;
  static Color get brassDeep => _palette.accentDeep;
  static Color get chosen => _palette.chosen;
  static Color get danger => _palette.danger;
  static Color get good => _palette.good;

  /// Text on accent surfaces.
  static Color get onBrass => _palette.onAccent;

  static LinearGradient get brassGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [_palette.accentTop, _palette.accentBottom],
  );
}

/// Colours of things that lie on the felt. The same in every theme.
abstract final class Felt {
  static const brass = Color(0xFFD9A441);
  static const brassHi = Color(0xFFF2CD7E);
  static const brassDeep = Color(0xFFA9762A);
  static const onBrass = Color(0xFF22180A);
  static const ivory = Color(0xFFF6EFDF);
  static const garnet = Color(0xFFB3324A);
  static const garnetHi = Color(0xFFE77D8F);
  static const mist = Color(0xFFB9A8AB);

  /// Cloth shown behind a card back that is still loading.
  static const cloth = Color(0xFF7A2238);
}

/// [shadow], unless the player asked for lighter graphics.
List<BoxShadow>? softShadow(BoxShadow shadow) => Brand.lite ? null : [shadow];

/// Spacing steps used throughout the interface.
abstract final class Gap {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

/// Smallest comfortable touch target.
const kTouchTarget = 48.0;

const _condensed = 'RobotoCondensed';
const _tabular = [FontFeature.tabularFigures()];

/// Text styles that are not part of the Material text theme.
abstract final class Type {
  /// Chip counts and other figures on the felt.
  static const number = TextStyle(
    fontFamily: _condensed,
    fontWeight: FontWeight.w700,
    fontFeatures: _tabular,
    color: Felt.ivory,
    height: 1.1,
  );

  /// The same on pages and panels.
  static TextStyle get figure => number.copyWith(color: Brand.text);

  /// Small capitals-like label above a group.
  static TextStyle get overline => TextStyle(
    fontFamily: _condensed,
    fontWeight: FontWeight.w700,
    fontSize: 13,
    letterSpacing: 1.1,
    color: Brand.brass,
    height: 1.2,
  );

  static TextStyle get caption => TextStyle(
    fontFamily: 'Roboto',
    fontSize: 13,
    height: 1.35,
    color: Brand.mist,
  );
}

ThemeData buildTheme() {
  final brightness = Brand.palette.isDark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: Brand.brass,
    onPrimary: Brand.onBrass,
    secondary: Brand.brassDeep,
    onSecondary: Brand.onBrass,
    error: Brand.danger,
    onError: Brand.night,
    surface: Brand.slate,
    onSurface: Brand.text,
    onSurfaceVariant: Brand.mist,
    outline: Brand.line,
    outlineVariant: Brand.slateHi,
  );

  TextStyle heading(double size, {double height = 1.15}) => TextStyle(
    fontFamily: _condensed,
    fontWeight: FontWeight.w700,
    fontSize: size,
    height: height,
    color: Brand.text,
  );
  TextStyle body(double size, {FontWeight weight = FontWeight.w400}) =>
      TextStyle(
        fontFamily: 'Roboto',
        fontWeight: weight,
        fontSize: size,
        height: 1.4,
        color: Brand.text,
      );

  final text = TextTheme(
    displayLarge: heading(48),
    displayMedium: heading(40),
    displaySmall: heading(34),
    headlineLarge: heading(30),
    headlineMedium: heading(26),
    headlineSmall: heading(22),
    titleLarge: heading(20),
    titleMedium: heading(18),
    titleSmall: heading(16),
    bodyLarge: body(16),
    bodyMedium: body(15),
    bodySmall: body(13).copyWith(color: Brand.mist),
    labelLarge: body(15, weight: FontWeight.w500),
    labelMedium: body(13, weight: FontWeight.w500),
    labelSmall: body(11.5, weight: FontWeight.w500),
  );

  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: Brand.night,
    fontFamily: 'Roboto',
    textTheme: text,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dividerTheme: DividerThemeData(
      color: Brand.slateHi,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Brand.nightDeep,
      hintStyle: body(15).copyWith(color: Brand.mist),
      labelStyle: body(15).copyWith(color: Brand.mist),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(Brand.line),
      enabledBorder: border(Brand.line),
      focusedBorder: border(Brand.brass, 1.5),
      errorBorder: border(Brand.danger),
      focusedErrorBorder: border(Brand.danger, 1.5),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Brand.brass,
      selectionColor: Brand.brass.withValues(alpha: 0.35),
      selectionHandleColor: Brand.brass,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Brand.brassHi : Brand.mist,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Brand.brassDeep
            : Brand.nightDeep,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Brand.brassDeep : Brand.line,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: Brand.brass,
      inactiveTrackColor: Brand.line,
      thumbColor: Brand.brassHi,
      overlayColor: Brand.brass.withValues(alpha: 0.2),
      trackHeight: 5,
      // Discrete steps are obvious from the value, dots would be noise.
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(Brand.mist.withValues(alpha: 0.4)),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(
        color: Brand.slateHi,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Brand.line),
      ),
      textStyle: body(13),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Brand.slateHi,
      contentTextStyle: body(15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Brand.line),
      ),
    ),
  );
}
