import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/otp/totp.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../theme/minta_theme.dart';
import '../../widgets/minta_ui.dart';
import 'widgets.dart';

/// Baut jede Sekunde neu (für laufende 2FA-Codes).
class _Ticking extends StatefulWidget {
  const _Ticking({required this.builder});

  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<_Ticking> createState() => _TickingState();
}

class _TickingState extends State<_Ticking> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}

TotpConfig? _tryParse(String uri) {
  try {
    return TotpConfig.parse(uri);
  } on FormatException {
    return null;
  }
}

Future<void> _copy(BuildContext context, String code) async {
  await MintaScope.of(context).clipboard.copySecret(code);
  if (context.mounted) showToast(context, 'Code kopiert · wird in 30 s gelöscht');
}

/// Laufender Code mit Countdown-Ring (Detail und Formular).
class TotpCard extends StatelessWidget {
  const TotpCard({super.key, required this.uri});

  final String uri;

  @override
  Widget build(BuildContext context) => _CodeCard(uri: uri, label: '2FA-Code');
}

/// Karte im Reiter „2FA“: Name und Konto, Tippen kopiert.
class TotpListCard extends StatelessWidget {
  const TotpListCard({super.key, required this.entry, required this.onOpen});

  final VaultEntry entry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => _CodeCard(
    uri: entry.otp,
    label: [
      if (entry.title.isEmpty) 'Ohne Titel' else entry.title,
      entry.username,
    ].where((s) => s.isNotEmpty).join(' · '),
    onOpen: onOpen,
  );
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.uri, required this.label, this.onOpen});

  final String uri;
  final String label;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final cfg = _tryParse(uri);
    final open = onOpen == null
        ? null
        : IconButton(
            tooltip: 'Eintrag öffnen',
            onPressed: onOpen,
            icon: Icon(MintaIcons.chevronRight, size: 20, color: c.textMuted),
          );
    if (cfg == null) {
      return MintaCard(
        radius: 18,
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$label: 2FA-Schlüssel ist beschädigt.',
                style: TextStyle(color: c.dangerText),
              ),
            ),
            ?open,
          ],
        ),
      );
    }
    return _Ticking(
      builder: (context, now) {
        final code = cfg.codeAt(now);
        final left = cfg.secondsLeft(now);
        final urgent = left <= 5;
        return MintaCard(
          radius: 18,
          onTap: () => _copy(context, code),
          padding: EdgeInsets.fromLTRB(16, 14, open == null ? 16 : 4, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 0.3),
                              end: Offset.zero,
                            ).animate(a),
                            child: child,
                          ),
                        ),
                        child: Text(
                          formatOtp(code),
                          key: ValueKey(code),
                          style: TextStyle(
                            fontFamily: MintaFonts.mono,
                            fontSize: 26,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 3,
                            height: 1.25,
                            color: urgent ? c.dangerText : c.accentText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              CountdownRing(left: left, period: cfg.period, size: 38),
              ?open,
            ],
          ),
        );
      },
    );
  }
}

/// Ring, der mit der Restzeit kleiner wird.
class CountdownRing extends StatelessWidget {
  const CountdownRing({super.key, required this.left, required this.period, this.size = 38});

  final int left;
  final int period;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final color = left <= 5 ? c.dangerText : c.mintStrong;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: left / period),
      duration: const Duration(milliseconds: 900),
      builder: (context, v, _) => CustomPaint(
        size: Size.square(size),
        painter: _RingPainter(value: v, color: color, track: c.disabled),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: Text(
              '$left',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: size * 0.31,
                fontWeight: FontWeight.w500,
                color: left <= 5 ? c.dangerText : c.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color, required this.track});

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.1;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    canvas.drawArc(
      r,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0, 1),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}
