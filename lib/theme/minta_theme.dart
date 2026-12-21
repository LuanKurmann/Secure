import 'package:material_ui/material_ui.dart';

import 'minta_colors.dart';

/// Schriften aus dem Prototyp (variable Fonts, OFL-lizenziert).
abstract final class MintaFonts {
  static const body = 'Inter';
  static const display = 'SpaceGrotesk';
  static const mono = 'JetBrainsMono';
}

/// Baut das Material-Theme aus den Minta-Tokens.
ThemeData buildMintaTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? MintaColors.dark : MintaColors.light;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.mint,
    onPrimary: c.onMint,
    primaryContainer: c.mintTint,
    onPrimaryContainer: c.accentText,
    secondary: c.inverse,
    onSecondary: c.onInverse,
    error: c.dangerText,
    onError: c.surface,
    errorContainer: c.dangerBg,
    onErrorContainer: c.dangerText,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.textMuted,
    surfaceContainerHighest: c.surfaceMuted,
    outline: c.border,
    outlineVariant: c.divider,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    fontFamily: MintaFonts.body,
    scaffoldBackgroundColor: c.background,
    splashFactory: InkSparkle.splashFactory,
    extensions: [c],
  );

  final text = base.textTheme.apply(bodyColor: c.text, displayColor: c.text);

  return base.copyWith(
    textTheme: text.copyWith(
      displaySmall: text.displaySmall?.copyWith(
        fontFamily: MintaFonts.display,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
      ),
      headlineMedium: text.headlineMedium?.copyWith(
        fontFamily: MintaFonts.display,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      ),
      headlineSmall: text.headlineSmall?.copyWith(
        fontFamily: MintaFonts.display,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodyMedium: text.bodyMedium?.copyWith(color: c.textSecondary),
      bodySmall: text.bodySmall?.copyWith(color: c.textMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.inverse,
        foregroundColor: c.onInverse,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: MintaFonts.body,
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
      ),
    ),
    // Textknöpfe in gut lesbarem Dunkel-Mint (helles Mint ist auf Weiss zu blass).
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accentText,
        textStyle: const TextStyle(fontFamily: MintaFonts.body, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        side: BorderSide(color: c.border),
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: MintaFonts.body,
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c.mintStrong, width: 2),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.mint,
      foregroundColor: c.onMint,
      focusColor: c.mintStrong,
      elevation: 2,
      focusElevation: 2,
      hoverElevation: 3,
      highlightElevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: MintaFonts.display,
        fontWeight: FontWeight.w700,
        fontSize: 20,
        color: c.text,
      ),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.border),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
