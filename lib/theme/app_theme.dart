import 'package:flutter/material.dart';

/// Colores neutros y un solo acento. Todo el color de la app sale de aquí.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color background;
  final Color surface;
  final Color text;
  final Color muted;
  final Color border;
  final Color accent;
  final Color onAccent;
  final Color danger;
  final Color warning;
  final Color ok;

  const AppPalette({
    required this.background,
    required this.surface,
    required this.text,
    required this.muted,
    required this.border,
    required this.accent,
    required this.onAccent,
    required this.danger,
    required this.warning,
    required this.ok,
  });

  static const light = AppPalette(
    background: Color(0xFFFAFAF9),
    surface: Color(0xFFFFFFFF),
    text: Color(0xFF18181B),
    muted: Color(0xFF52525B),
    border: Color(0xFFE4E4E7),
    accent: Color(0xFF0F766E),
    onAccent: Color(0xFFFFFFFF),
    danger: Color(0xFFB91C1C),
    warning: Color(0xFF92400E),
    ok: Color(0xFF0F766E),
  );

  static const dark = AppPalette(
    background: Color(0xFF111113),
    surface: Color(0xFF18181B),
    text: Color(0xFFFAFAFA),
    muted: Color(0xFFA1A1AA),
    border: Color(0xFF2E2E33),
    accent: Color(0xFF2DD4BF),
    onAccent: Color(0xFF042F2E),
    danger: Color(0xFFF87171),
    warning: Color(0xFFFBBF24),
    ok: Color(0xFF2DD4BF),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) => this;
}

extension PaletteOf on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

/// Tamaños de letra: 24 para el título, 15 para el texto, 13 para el detalle.
class AppText {
  static const title = 24.0;
  static const body = 15.0;
  static const small = 13.0;
}

class AppTheme {
  /// `null` = la fuente del sistema (en Windows, Segoe UI). Los tests de
  /// imágenes la fijan para que se lea el texto de verdad.
  static String? fontFamily;

  static ThemeData get lightTheme => _build(AppPalette.light, Brightness.light);
  static ThemeData get darkTheme => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness b) {
    final scheme = ColorScheme(
      brightness: b,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.accent,
      onSecondary: p.onAccent,
      error: p.danger,
      onError: b == Brightness.light ? Colors.white : const Color(0xFF450A0A),
      surface: p.surface,
      onSurface: p.text,
      outline: p.border,
      outlineVariant: p.border,
    );
    final base = ThemeData(
        brightness: b, useMaterial3: true, colorScheme: scheme, fontFamily: fontFamily);
    TextStyle t(double size, {FontWeight w = FontWeight.w400, Color? c}) =>
        TextStyle(
            fontFamily: fontFamily,
            fontSize: size,
            fontWeight: w,
            color: c ?? p.text,
            letterSpacing: 0,
            height: 1.4,
            leadingDistribution: TextLeadingDistribution.even);
    TextStyle? flat(TextStyle? s) => s?.copyWith(letterSpacing: 0);
    final t0 = base.textTheme;
    final flatBase = t0.copyWith(
      displayLarge: flat(t0.displayLarge), displayMedium: flat(t0.displayMedium),
      displaySmall: flat(t0.displaySmall), headlineLarge: flat(t0.headlineLarge),
      headlineMedium: flat(t0.headlineMedium), headlineSmall: flat(t0.headlineSmall),
      titleLarge: flat(t0.titleLarge), titleMedium: flat(t0.titleMedium),
      titleSmall: flat(t0.titleSmall), bodyLarge: flat(t0.bodyLarge),
      bodyMedium: flat(t0.bodyMedium), bodySmall: flat(t0.bodySmall),
      labelLarge: flat(t0.labelLarge), labelMedium: flat(t0.labelMedium),
      labelSmall: flat(t0.labelSmall),
    );
    final text = flatBase.copyWith(
      bodyLarge: t(AppText.body),
      headlineSmall: t(AppText.title, w: FontWeight.w600),
      titleMedium: t(AppText.body, w: FontWeight.w600),
      bodyMedium: t(AppText.body),
      bodySmall: t(AppText.small, c: p.muted),
      labelLarge: t(AppText.body, w: FontWeight.w600),
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    return base.copyWith(
      extensions: [p],
      scaffoldBackgroundColor: p.background,
      canvasColor: p.surface,
      textTheme: text,
      primaryTextTheme: text,
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      focusColor: p.accent.withValues(alpha: 0.18),
      hoverColor: p.text.withValues(alpha: 0.05),
      splashFactory: NoSplash.splashFactory,
      checkboxTheme: CheckboxThemeData(
        side: BorderSide(color: p.muted, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        fillColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.accent : Colors.transparent),
        checkColor: WidgetStatePropertyAll(p.onAccent),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          disabledBackgroundColor: p.border,
          disabledForegroundColor: p.muted,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: shape,
          textStyle: t(AppText.body, w: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          disabledForegroundColor: p.muted.withValues(alpha: 0.55),
          side: BorderSide(color: p.border),
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: shape,
          textStyle: t(AppText.body, w: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accent,
          disabledForegroundColor: p.muted.withValues(alpha: 0.55),
          minimumSize: const Size(0, 36),
          shape: shape,
          textStyle: t(AppText.body, w: FontWeight.w500),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.transparent,
        selectedColor: p.accent.withValues(alpha: 0.14),
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        labelStyle: t(AppText.body),
        showCheckmark: false,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.accent,
        linearTrackColor: p.border,
        linearMinHeight: 6,
      ),
      dropdownMenuTheme: DropdownMenuThemeData(textStyle: t(AppText.body)),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
            color: p.text, borderRadius: BorderRadius.circular(6)),
        textStyle: t(AppText.small, c: p.background),
      ),
    );
  }
}
