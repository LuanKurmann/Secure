import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/minta_colors.dart';
import '../theme/minta_icons.dart';
import '../theme/minta_theme.dart';

/// Gemeinsame Bausteine im Stil des Prototyps.

/// Knopf in Mint (Hauptaktion).
ButtonStyle mintButton(BuildContext context, {double height = 52}) {
  final c = MintaColors.of(context);
  return FilledButton.styleFrom(
    backgroundColor: c.mint,
    foregroundColor: c.onMint,
    minimumSize: Size.fromHeight(height),
  );
}

/// Kleinerer Knopf innerhalb einer Karte.
ButtonStyle get cardButton => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size.fromHeight(46)),
  shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
  textStyle: const WidgetStatePropertyAll(
    TextStyle(fontFamily: MintaFonts.body, fontWeight: FontWeight.w600, fontSize: 14),
  ),
);

/// Gibt beim Antippen leicht nach (wie `.tap` im Prototyp).
class TapScale extends StatefulWidget {
  const TapScale({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Einblenden mit kleinem Weg nach oben; [index] versetzt mehrere Teile.
class Enter extends StatelessWidget {
  const Enter({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index.clamp(0, 8) * 50),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 14), child: child),
      ),
      child: child,
    );
  }
}

/// Weisse Fläche mit Rand – Grundlage fast aller Karten.
class MintaCard extends StatelessWidget {
  const MintaCard({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 20,
    this.padding = EdgeInsets.zero,
    this.borderColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final body = Padding(padding: padding, child: child);
    return TapScale(
      enabled: onTap != null,
      child: Material(
        color: c.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: borderColor ?? c.border),
        ),
        child: onTap == null
            ? body
            : Semantics(
                container: true,
                button: true,
                child: InkWell(onTap: onTap, child: body),
              ),
      ),
    );
  }
}

/// Mehrere Zeilen in einer Karte, getrennt durch feine Linien.
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.children, this.radius = 20});

  final List<Widget> children;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return MintaCard(
      radius: radius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.divider),
            child,
          ],
        ],
      ),
    );
  }
}

/// Symbol auf getöntem, abgerundetem Quadrat.
class IconBox extends StatelessWidget {
  const IconBox(
    this.icon, {
    super.key,
    this.size = 42,
    this.radius = 13,
    this.color,
    this.background,
  });

  final IconData icon;
  final double size;
  final double radius;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background ?? c.mintTint,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, size: size * 0.48, color: color ?? c.accentText),
    );
  }
}

/// Quadratischer Symbolknopf (Kopieren, Anzeigen, Schliessen …).
class SquareButton extends StatelessWidget {
  const SquareButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 44,
    this.radius = 13,
    this.outlined = false,
    this.color,
    this.background,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double radius;
  final bool outlined;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return TapScale(
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: size * 0.43),
        style: IconButton.styleFrom(
          fixedSize: Size.square(size),
          minimumSize: Size.square(size),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: color ?? c.textSecondary,
          backgroundColor: background ?? (outlined ? c.surface : c.surfaceMuted),
          side: outlined ? BorderSide(color: c.border) : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        ),
      ),
    );
  }
}

/// Gestrichelter Knopf: etwas hinzufügen oder vorschlagen.
class DashedButton extends StatelessWidget {
  const DashedButton({super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Semantics(
      container: true,
      button: true,
      child: TapScale(
        child: CustomPaint(
          foregroundPainter: _DashPainter(c.dashBorder),
          child: Material(
            color: c.dashBg,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 18, color: c.accentText),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: c.accentText,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius((Offset.zero & size).deflate(0.75), const Radius.circular(15.25)),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final ui.PathMetric m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, d + 4.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Kleine Überschrift in Grossbuchstaben.
class SectionCaption extends StatelessWidget {
  const SectionCaption(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      label.toUpperCase(),
      semanticsLabel: label,
      style: TextStyle(
        color: MintaColors.of(context).textMuted,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
      ),
    ),
  );
}

/// „Name …… Wert“ in einer Karte.
class KeyValueRow extends StatelessWidget {
  const KeyValueRow(this.name, this.value, {super.key, this.mono = true, this.color});

  final String name;
  final String value;
  final bool mono;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: TextStyle(color: c.textMuted, fontSize: 13)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontFamily: mono ? MintaFonts.mono : null,
                fontSize: mono ? 12 : 13,
                fontWeight: mono ? null : FontWeight.w500,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Vier Balken für die Passwort-Stärke.
class StrengthBars extends StatelessWidget {
  const StrengthBars({super.key, required this.level, this.barWidth});

  final int level;

  /// Feste Breite je Balken; sonst füllen sie die Zeile.
  final double? barWidth;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final on = MintaColors.strength(level);
    return Row(
      mainAxisSize: barWidth == null ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          _flex(
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: barWidth,
              height: 6,
              decoration: BoxDecoration(
                color: i < level ? on : c.disabled,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _flex(Widget w) => barWidth == null ? Expanded(child: w) : w;
}

/// Beschriftung über einem Eingabefeld.
class Labeled extends StatelessWidget {
  const Labeled({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: TextStyle(
          color: MintaColors.of(context).textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 7),
      child,
    ],
  );
}

/// Umschalter mit zwei oder drei Möglichkeiten.
class Segments<T> extends StatelessWidget {
  const Segments({super.key, required this.options, required this.value, required this.onChanged});

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          for (final MapEntry(key: k, value: label) in options.entries)
            Expanded(
              child: Semantics(
                container: true,
                button: true,
                selected: k == value,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(k),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: k == value ? c.surface : c.surface.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(11),
                      boxShadow: [
                        if (k == value) const BoxShadow(color: Color(0x140E1512), blurRadius: 6),
                      ],
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: k == value ? c.text : c.textMuted,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Oranger, roter oder mintfarbener Hinweis; mit [onTap] führt er weiter.
class NoticeBar extends StatelessWidget {
  const NoticeBar({
    super.key,
    required this.text,
    this.icon = MintaIcons.warning,
    this.danger = false,
    this.onTap,
  });

  final String text;
  final IconData icon;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final fg = danger ? c.dangerText : c.warningText;
    return Semantics(
      container: true,
      button: onTap != null,
      child: TapScale(
        enabled: onTap != null,
        child: Material(
          color: danger ? c.dangerBg : c.warningBg,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: fg),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                  ),
                  if (onTap != null) Icon(MintaIcons.chevronRight, size: 18, color: fg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Weicher Mint-Schein im Hintergrund.
class MintGlow extends StatelessWidget {
  const MintGlow({
    super.key,
    required this.child,
    this.center = const Alignment(0, -0.32),
    this.radius = 0.92,
    this.opacity = 0.18,
  });

  final Widget child;
  final Alignment center;

  /// Anteil an der kürzeren Seite.
  final double radius;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final mint = MintaColors.of(context).mint;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: center,
          radius: radius,
          colors: [
            mint.withValues(alpha: opacity),
            mint.withValues(alpha: 0),
          ],
          stops: const [0, 0.7],
        ),
      ),
      child: child,
    );
  }
}

/// Kopfzeile für schwarze Vollbild-Seiten (Kamera, Zuschneiden, Bildansicht).
AppBar darkAppBar({required String title, List<Widget>? actions}) => AppBar(
  backgroundColor: Colors.transparent,
  foregroundColor: Colors.white,
  systemOverlayStyle: mintaSystemBars(Brightness.dark),
  titleTextStyle: const TextStyle(
    fontFamily: MintaFonts.display,
    fontWeight: FontWeight.w600,
    fontSize: 20,
    color: Colors.white,
  ),
  title: Text(title),
  actions: actions,
);
