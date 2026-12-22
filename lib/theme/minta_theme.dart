import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'minta_colors.dart';
import 'minta_icons.dart';

/// Schriften aus dem Prototyp (variable Fonts, OFL-lizenziert).
abstract final class MintaFonts {
  static const body = 'Inter';
  static const display = 'SpaceGrotesk';
  static const mono = 'JetBrainsMono';
}

/// Durchsichtige Statusleiste und Gestenleiste mit lesbaren Symbolen.
SystemUiOverlayStyle mintaSystemBars(Brightness brightness) {
  final icons = brightness == Brightness.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: brightness,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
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

  // Ohne Ligaturen: In Passwörtern muss jedes Zeichen einzeln lesbar sein
  // (JetBrains Mono macht sonst aus „==“ oder „!=“ ein einziges Zeichen).
  TextStyle? plain(TextStyle? s, [double? spacing]) => s?.copyWith(
    letterSpacing: spacing,
    fontFeatures: const [FontFeature.disable('calt'), FontFeature.disable('liga')],
  );
  final applied = base.textTheme.apply(bodyColor: c.text, displayColor: c.text);
  final text = applied.copyWith(
    displaySmall: plain(applied.displaySmall),
    headlineMedium: plain(applied.headlineMedium),
    headlineSmall: plain(applied.headlineSmall),
    titleLarge: plain(applied.titleLarge, 0),
    titleMedium: plain(applied.titleMedium, 0),
    titleSmall: plain(applied.titleSmall, 0),
    bodyLarge: plain(applied.bodyLarge, 0),
    bodyMedium: plain(applied.bodyMedium, 0),
    bodySmall: plain(applied.bodySmall, 0),
    labelLarge: plain(applied.labelLarge, 0),
    labelMedium: plain(applied.labelMedium, 0),
    labelSmall: plain(applied.labelSmall, 0),
  );

  return base.copyWith(
    textTheme: text.copyWith(
      displaySmall: text.displaySmall?.copyWith(
        fontFamily: MintaFonts.display,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
      ),
      headlineMedium: text.headlineMedium?.copyWith(
        fontFamily: MintaFonts.display,
        fontWeight: FontWeight.w600,
        fontSize: 28,
        letterSpacing: -0.5,
      ),
      headlineSmall: text.headlineSmall?.copyWith(
        fontFamily: MintaFonts.display,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodySmall: text.bodySmall?.copyWith(color: c.textMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.inverse,
        foregroundColor: c.onInverse,
        disabledBackgroundColor: c.disabled,
        disabledForegroundColor: c.textMuted,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: MintaFonts.body,
          fontWeight: FontWeight.w600,
          fontSize: 15,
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
        backgroundColor: c.surface,
        side: BorderSide(color: c.outline, width: 1.5),
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: MintaFonts.body,
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: TextStyle(color: c.textMuted, fontSize: 15),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c.outline, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c.outline, width: 1.5),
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
      systemOverlayStyle: mintaSystemBars(brightness),
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: MintaFonts.display,
        fontWeight: FontWeight.w600,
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
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: c.outline,
      dragHandleSize: const Size(40, 4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: c.mintStrong,
      thumbColor: c.mintStrong,
      inactiveTrackColor: c.outline,
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(MintaIcons.back),
      closeButtonIconBuilder: (_) => const Icon(MintaIcons.close),
    ),
    iconTheme: IconThemeData(color: c.textSecondary, size: 22),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
