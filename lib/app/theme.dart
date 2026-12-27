import 'package:flutter/material.dart';

/// Brand colours. See docs/ARCHITECTURE.md, section 3.
abstract final class Brand {
  static const night = Color(0xFF0B1418);
  static const nightDeep = Color(0xFF070D10);
  static const slate = Color(0xFF16242A);
  static const slateHi = Color(0xFF21343C);
  static const line = Color(0xFF2C434C);
  static const felt = Color(0xFF0F4A45);
  static const feltHi = Color(0xFF1B6A61);
  static const brass = Color(0xFFD9A441);
  static const brassHi = Color(0xFFF2CD7E);
  static const brassDeep = Color(0xFFA9762A);
  static const ivory = Color(0xFFF6EFDF);
  static const garnet = Color(0xFFB3324A);
  static const garnetHi = Color(0xFFE77D8F);
  static const mist = Color(0xFF8FA3A5);

  /// Text on brass surfaces.
  static const onBrass = Color(0xFF22180A);

  static const brassGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFEBC06A), Color(0xFFCF9836)],
  );
}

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
  /// Chip counts and other figures.
  static const number = TextStyle(
    fontFamily: _condensed,
    fontWeight: FontWeight.w700,
    fontFeatures: _tabular,
    color: Brand.ivory,
    height: 1.1,
  );

  /// Small capitals-like label above a group.
  static const overline = TextStyle(
    fontFamily: _condensed,
    fontWeight: FontWeight.w700,
    fontSize: 13,
    letterSpacing: 1.1,
    color: Brand.brass,
    height: 1.2,
  );

  static const caption = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 13,
    height: 1.35,
    color: Brand.mist,
  );
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: Brand.brass,
    onPrimary: Brand.onBrass,
    secondary: Brand.feltHi,
    onSecondary: Brand.ivory,
    error: Brand.garnetHi,
    onError: Brand.night,
    surface: Brand.slate,
    onSurface: Brand.ivory,
    onSurfaceVariant: Brand.mist,
    outline: Brand.line,
    outlineVariant: Brand.slateHi,
  );

  TextStyle heading(double size, {double height = 1.15}) => TextStyle(
    fontFamily: _condensed,
    fontWeight: FontWeight.w700,
    fontSize: size,
    height: height,
    color: Brand.ivory,
  );
  TextStyle body(double size, {FontWeight weight = FontWeight.w400}) =>
      TextStyle(
        fontFamily: 'Roboto',
        fontWeight: weight,
        fontSize: size,
        height: 1.4,
        color: Brand.ivory,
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
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Brand.night,
    fontFamily: 'Roboto',
    textTheme: text,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dividerTheme: const DividerThemeData(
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
      errorBorder: border(Brand.garnetHi),
      focusedErrorBorder: border(Brand.garnetHi, 1.5),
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
    sliderTheme: const SliderThemeData(
      activeTrackColor: Brand.brass,
      inactiveTrackColor: Brand.line,
      thumbColor: Brand.brassHi,
      overlayColor: Color(0x33D9A441),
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
        side: const BorderSide(color: Brand.line),
      ),
    ),
  );
}
