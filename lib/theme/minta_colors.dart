import 'package:material_ui/material_ui.dart';

/// Design-Tokens aus dem Prototyp (hell + dunkel).
///
/// Alle Farben der App kommen von hier – nie direkt im Widget festlegen.
@immutable
class MintaColors extends ThemeExtension<MintaColors> {
  const MintaColors({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.divider,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.mint,
    required this.onMint,
    required this.mintTint,
    required this.mintStrong,
    required this.accentText,
    required this.inverse,
    required this.onInverse,
    required this.warningBg,
    required this.warningText,
    required this.dangerBg,
    required this.dangerText,
    required this.navActive,
    required this.dashBorder,
    required this.dashBg,
    required this.outline,
    required this.disabled,
    required this.payCard,
    required this.idCard,
  });

  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color divider;
  final Color text;
  final Color textSecondary;
  final Color textMuted;

  /// Marken-Mint (#5EEAD4) – Buttons, Ringe, Akzente.
  final Color mint;

  /// Text auf Mint (Kontrast ≥ 4.5:1).
  final Color onMint;
  final Color mintTint;
  final Color mintStrong;

  /// Mint als lesbare Textfarbe auf dem Hintergrund.
  final Color accentText;

  /// Starke Fläche (dunkle Buttons im Hellmodus, helle im Dunkelmodus).
  final Color inverse;
  final Color onInverse;
  final Color warningBg;
  final Color warningText;
  final Color dangerBg;
  final Color dangerText;

  /// Aktiver Punkt in der Leiste unten.
  final Color navActive;

  /// Gestrichelte Knöpfe (Rand / Fläche).
  final Color dashBorder;
  final Color dashBg;

  /// Rand von Feldern und Umriss-Knöpfen.
  final Color outline;
  final Color disabled;

  /// Zahlungskarte bzw. Ausweis als Bild.
  final Color payCard;
  final Color idCard;

  /// Farbe je Passwort-Stufe (0 = leer … 4 = sehr stark), wie im Prototyp.
  static Color strength(int level) => switch (level) {
    <= 1 => const Color(0xFFE5484D),
    2 => const Color(0xFFE8A317),
    3 => const Color(0xFF14B8A6),
    _ => const Color(0xFF0F766E),
  };

  static const light = MintaColors(
    background: Color(0xFFF7F9F8),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF2F5F6),
    border: Color(0xFFE4E8EB),
    divider: Color(0xFFF0F3F4),
    text: Color(0xFF0E1512),
    textSecondary: Color(0xFF3C464E),
    textMuted: Color(0xFF5B6670),
    mint: Color(0xFF5EEAD4),
    onMint: Color(0xFF042F2A),
    mintTint: Color(0xFFE6FBF6),
    mintStrong: Color(0xFF14B8A6),
    accentText: Color(0xFF0F766E),
    inverse: Color(0xFF0E1512),
    onInverse: Color(0xFFFFFFFF),
    warningBg: Color(0xFFFEF3E2),
    warningText: Color(0xFF8A4B0B),
    dangerBg: Color(0xFFFDECEC),
    dangerText: Color(0xFF8F1D21),
    navActive: Color(0xFFCCFBF1),
    dashBorder: Color(0xFF9FD9CF),
    dashBg: Color(0xFFF2FBF9),
    outline: Color(0xFFDDE3E6),
    disabled: Color(0xFFE4E8EB),
    payCard: Color(0xFF0E1512),
    idCard: Color(0xFFFFFFFF),
  );

  static const dark = MintaColors(
    background: Color(0xFF0B0F0E),
    surface: Color(0xFF141A19),
    surfaceMuted: Color(0xFF1C2322),
    border: Color(0xFF232B2A),
    divider: Color(0xFF1C2322),
    text: Color(0xFFE8ECEA),
    textSecondary: Color(0xFFC3CCC9),
    textMuted: Color(0xFF94A09C),
    mint: Color(0xFF5EEAD4),
    onMint: Color(0xFF042F2A),
    mintTint: Color(0xFF123A34),
    mintStrong: Color(0xFF14B8A6),
    accentText: Color(0xFF5EEAD4),
    inverse: Color(0xFFE8F0EE),
    onInverse: Color(0xFF0B0F0E),
    warningBg: Color(0xFF3A2A12),
    warningText: Color(0xFFF5C77E),
    dangerBg: Color(0xFF3B1616),
    dangerText: Color(0xFFF4A3A3),
    navActive: Color(0xFF134E46),
    dashBorder: Color(0xFF2F6B61),
    dashBg: Color(0xFF10221F),
    outline: Color(0xFF2C3534),
    disabled: Color(0xFF232B2A),
    payCard: Color(0xFF1F2B29),
    idCard: Color(0xFFE8ECEA),
  );

  static MintaColors of(BuildContext context) =>
      Theme.of(context).extension<MintaColors>() ?? light;

  @override
  MintaColors copyWith() => this;

  @override
  MintaColors lerp(ThemeExtension<MintaColors>? other, double t) {
    if (other is! MintaColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return MintaColors(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceMuted: l(surfaceMuted, other.surfaceMuted),
      border: l(border, other.border),
      divider: l(divider, other.divider),
      text: l(text, other.text),
      textSecondary: l(textSecondary, other.textSecondary),
      textMuted: l(textMuted, other.textMuted),
      mint: l(mint, other.mint),
      onMint: l(onMint, other.onMint),
      mintTint: l(mintTint, other.mintTint),
      mintStrong: l(mintStrong, other.mintStrong),
      accentText: l(accentText, other.accentText),
      inverse: l(inverse, other.inverse),
      onInverse: l(onInverse, other.onInverse),
      warningBg: l(warningBg, other.warningBg),
      warningText: l(warningText, other.warningText),
      dangerBg: l(dangerBg, other.dangerBg),
      dangerText: l(dangerText, other.dangerText),
      navActive: l(navActive, other.navActive),
      dashBorder: l(dashBorder, other.dashBorder),
      dashBg: l(dashBg, other.dashBg),
      outline: l(outline, other.outline),
      disabled: l(disabled, other.disabled),
      payCard: l(payCard, other.payCard),
      idCard: l(idCard, other.idCard),
    );
  }
}
