import 'package:flutter/material.dart';

/// Digits keep one width (Inter and Space Grotesk both ship `tnum`), so
/// amounts, kilometres and countdowns line up and do not jitter as they change.
const tabularFigures = [FontFeature.tabularFigures()];

/// Bundled faces: Inter for reading, Space Grotesk for measurements.
abstract final class GarajFonts {
  static const text = 'Inter';
  static const numbers = 'SpaceGrotesk';
}

/// What a colour means. Status tones stay apart from the accent, so "fine"
/// never looks like a button and a button never looks like a status.
enum Tone { neutral, accent, ok, warn, danger, info }

/// The "Gösterge" palettes. Light is tuned for daylight at the pump and dark
/// for night driving; each is designed on its own, not inverted from the other.
@immutable
class GarajPalette extends ThemeExtension<GarajPalette> {
  const GarajPalette({
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.raised,
    required this.line,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.onAccent,
    required this.ok,
    required this.warn,
    required this.danger,
    required this.info,
    required this.categories,
  });

  final Brightness brightness;

  /// Page background.
  final Color canvas;

  /// Cards, sheets and the navigation bar.
  final Color surface;

  /// Inputs and selected segments: one step above [surface].
  final Color raised;

  /// Hairline borders and dividers.
  final Color line;
  final Color ink;
  final Color inkMuted;

  /// Actions only: buttons, links, the selected tab.
  final Color accent;
  final Color onAccent;
  final Color ok;
  final Color warn;
  final Color danger;
  final Color info;

  /// Expense categories in [categoryOrder] order (charts and legends).
  final List<Color> categories;

  bool get isDark => brightness == Brightness.dark;

  static const categoryOrder = [
    'fuel',
    'service',
    'insurance',
    'tax_fees',
    'parking_toll',
    'wash',
    'fines',
    'other',
  ];

  Color category(String key) {
    final index = categoryOrder.indexOf(key);
    return categories[index < 0 ? categories.length - 1 : index];
  }

  Color tone(Tone tone) => switch (tone) {
    Tone.neutral => inkMuted,
    Tone.accent => accent,
    Tone.ok => ok,
    Tone.warn => warn,
    Tone.danger => danger,
    Tone.info => info,
  };

  /// A colour's tinted fill on [surface]: pills, notices and icon wells.
  Color soft(Color color) =>
      Color.alphaBlend(color.withValues(alpha: isDark ? .16 : .10), surface);

  static const dark = GarajPalette(
    brightness: Brightness.dark,
    canvas: Color(0xFF0E1113),
    surface: Color(0xFF161A1E),
    raised: Color(0xFF1F252A),
    line: Color(0xFF2B3238),
    ink: Color(0xFFEEF2F4),
    inkMuted: Color(0xFF9BA6AE),
    accent: Color(0xFF7FA8FF),
    onAccent: Color(0xFF0B1A33),
    ok: Color(0xFF4FD18B),
    warn: Color(0xFFF3B94D),
    danger: Color(0xFFFF7B7B),
    info: Color(0xFF6FC3FF),
    categories: [
      Color(0xFF7FA8FF),
      Color(0xFF3FC7B0),
      Color(0xFFB59BFF),
      Color(0xFFF08BC0),
      Color(0xFFF4A259),
      Color(0xFFA3D86A),
      Color(0xFFFF7B7B),
      Color(0xFF8E99A1),
    ],
  );

  static const light = GarajPalette(
    brightness: Brightness.light,
    canvas: Color(0xFFF2F4F6),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFEEF1F4),
    line: Color(0xFFDCE1E6),
    ink: Color(0xFF121619),
    inkMuted: Color(0xFF5A6570),
    accent: Color(0xFF2D5BD8),
    onAccent: Color(0xFFFFFFFF),
    ok: Color(0xFF187A4A),
    warn: Color(0xFF8F5300),
    danger: Color(0xFFC42B2B),
    info: Color(0xFF1F6FB2),
    categories: [
      Color(0xFF2D5BD8),
      Color(0xFF0F8C78),
      Color(0xFF7350D6),
      Color(0xFFC13C7E),
      Color(0xFFC2650F),
      Color(0xFF4A8A1C),
      Color(0xFFC42B2B),
      Color(0xFF6B7681),
    ],
  );

  static GarajPalette of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  @override
  GarajPalette copyWith({Brightness? brightness}) =>
      brightness == null ? this : of(brightness);

  @override
  GarajPalette lerp(GarajPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return GarajPalette(
      brightness: t < .5 ? brightness : other.brightness,
      canvas: mix(canvas, other.canvas),
      surface: mix(surface, other.surface),
      raised: mix(raised, other.raised),
      line: mix(line, other.line),
      ink: mix(ink, other.ink),
      inkMuted: mix(inkMuted, other.inkMuted),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      ok: mix(ok, other.ok),
      warn: mix(warn, other.warn),
      danger: mix(danger, other.danger),
      info: mix(info, other.info),
      categories: [
        for (var i = 0; i < categories.length; i++)
          mix(categories[i], other.categories[i]),
      ],
    );
  }
}

/// A Turkish number plate looks the same in both themes, like the object.
abstract final class PlateColors {
  static const body = Color(0xFFFFFFFF);
  static const ink = Color(0xFF101418);
  static const band = Color(0xFF1A49C7);
}

extension GarajThemeContext on BuildContext {
  GarajPalette get palette => Theme.of(this).extension<GarajPalette>()!;
  TextTheme get text => Theme.of(this).textTheme;
}

extension MeasurementText on TextStyle {
  /// Kilometres, money and countdowns: the instrument face, tabular digits.
  TextStyle get measurement =>
      copyWith(fontFamily: GarajFonts.numbers, fontFeatures: tabularFigures);
}

TextTheme _textTheme(GarajPalette p) {
  TextStyle text(
    double size,
    FontWeight weight, {
    double height = 1.35,
    double spacing = 0,
    Color? color,
  }) => TextStyle(
    fontFamily: GarajFonts.text,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    color: color ?? p.ink,
    fontFeatures: tabularFigures,
  );
  TextStyle measure(double size, {double spacing = 0}) => TextStyle(
    fontFamily: GarajFonts.numbers,
    fontSize: size,
    fontWeight: FontWeight.w600,
    height: 1.1,
    letterSpacing: spacing,
    color: p.ink,
    fontFeatures: tabularFigures,
  );
  // The scale: 44 · 34 · 24 measurements; 26 · 22 · 19 · 16 · 15 · 13 · 12
  // for words. Nothing in the app is set below 12.
  return TextTheme(
    displayLarge: measure(44, spacing: -1.2),
    displayMedium: measure(34, spacing: -.8),
    displaySmall: measure(24, spacing: -.3),
    headlineLarge: text(30, FontWeight.w700, height: 1.15, spacing: -.6),
    headlineMedium: text(26, FontWeight.w700, height: 1.2, spacing: -.5),
    headlineSmall: text(22, FontWeight.w700, height: 1.25, spacing: -.3),
    titleLarge: text(19, FontWeight.w600, height: 1.3, spacing: -.2),
    titleMedium: text(16, FontWeight.w600),
    titleSmall: text(15, FontWeight.w600),
    bodyLarge: text(16, FontWeight.w400, height: 1.5),
    bodyMedium: text(15, FontWeight.w400, height: 1.45),
    bodySmall: text(13, FontWeight.w400, height: 1.4, color: p.inkMuted),
    labelLarge: text(15, FontWeight.w600, height: 1.2),
    labelMedium: text(13, FontWeight.w600, height: 1.2),
    labelSmall: text(12, FontWeight.w600, height: 1.2, spacing: .6),
  );
}

ThemeData garajTheme([Brightness brightness = Brightness.dark]) {
  final p = GarajPalette.of(brightness);
  final text = _textTheme(p);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.accent,
    onPrimary: p.onAccent,
    primaryContainer: p.soft(p.accent),
    onPrimaryContainer: p.ink,
    secondary: p.accent,
    onSecondary: p.onAccent,
    secondaryContainer: p.raised,
    onSecondaryContainer: p.ink,
    tertiary: p.ok,
    onTertiary: p.onAccent,
    error: p.danger,
    onError: p.isDark ? const Color(0xFF2A0B0B) : Colors.white,
    surface: p.surface,
    onSurface: p.ink,
    onSurfaceVariant: p.inkMuted,
    surfaceContainerLowest: p.canvas,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.raised,
    surfaceContainerHighest: p.raised,
    outline: p.line,
    outlineVariant: p.line,
    inverseSurface: p.ink,
    onInverseSurface: p.canvas,
    inversePrimary: p.isDark
        ? GarajPalette.light.accent
        : GarajPalette.dark.accent,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: p.line),
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    extensions: [p],
    scaffoldBackgroundColor: p.canvas,
    canvasColor: p.canvas,
    textTheme: text,
    iconTheme: IconThemeData(color: p.ink, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: p.canvas,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      iconColor: p.inkMuted,
      textColor: p.ink,
      titleTextStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w500),
      subtitleTextStyle: text.bodySmall,
      leadingAndTrailingTextStyle: text.bodySmall,
      minVerticalPadding: 12,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      // Light fields are white on the grey canvas; dark ones step up a tone.
      fillColor: p.isDark ? p.raised : p.surface,
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: p.accent, width: 1.6),
      ),
      errorBorder: field.copyWith(borderSide: BorderSide(color: p.danger)),
      focusedErrorBorder: field.copyWith(
        borderSide: BorderSide(color: p.danger, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: text.bodyMedium?.copyWith(color: p.inkMuted),
      floatingLabelStyle: text.bodySmall?.copyWith(color: p.accent),
      hintStyle: text.bodyMedium?.copyWith(color: p.inkMuted),
      suffixStyle: text.bodyMedium?.copyWith(color: p.inkMuted),
      helperStyle: text.bodySmall,
      errorStyle: text.bodySmall?.copyWith(color: p.danger),
      prefixIconColor: p.inkMuted,
      suffixIconColor: p.inkMuted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        disabledBackgroundColor: p.raised,
        disabledForegroundColor: p.inkMuted,
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: buttonShape,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        side: BorderSide(color: p.line),
        shape: buttonShape,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        minimumSize: const Size(48, 48),
        textStyle: text.labelLarge,
        shape: buttonShape,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: p.ink),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
        side: WidgetStatePropertyAll(BorderSide(color: p.line)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        textStyle: WidgetStatePropertyAll(text.labelMedium),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? p.soft(p.accent)
              : p.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? p.accent : p.inkMuted,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface,
      selectedColor: p.soft(p.accent),
      disabledColor: p.raised,
      checkmarkColor: p.accent,
      side: BorderSide(color: p.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      // Chips use this style as is, not merged with the text theme, so the
      // family must be named or labels fall back to the platform font.
      labelStyle: TextStyle(
        fontFamily: GarajFonts.text,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: p.ink,
        fontFeatures: tabularFigures,
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: GarajFonts.text,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: p.accent,
        fontFeatures: tabularFigures,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.onAccent : p.inkMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? p.accent : p.raised,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? p.accent : p.line,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? p.accent : null,
      ),
      checkColor: WidgetStatePropertyAll(p.onAccent),
      side: BorderSide(color: p.inkMuted, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.accent : p.inkMuted,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.accent,
      linearTrackColor: p.raised,
      circularTrackColor: Colors.transparent,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      inactiveTrackColor: p.raised,
      thumbColor: p.accent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.line,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: text.headlineSmall,
      contentTextStyle: text.bodyMedium?.copyWith(color: p.inkMuted),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.ink,
      contentTextStyle: text.bodyMedium?.copyWith(color: p.canvas),
      actionTextColor: p.isDark
          ? GarajPalette.light.accent
          : GarajPalette.dark.accent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: p.ink,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: text.bodySmall?.copyWith(color: p.canvas),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: p.danger,
      textColor: p.isDark ? const Color(0xFF2A0B0B) : Colors.white,
      textStyle: const TextStyle(
        fontFamily: GarajFonts.text,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
