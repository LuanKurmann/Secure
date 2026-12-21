import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/otp/totp.dart';
import '../../theme/minta_colors.dart';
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

/// Großer Code mit Countdown-Ring (Detailansicht).
class TotpCard extends StatelessWidget {
  const TotpCard({super.key, required this.uri});

  final String uri;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final cfg = _tryParse(uri);
    if (cfg == null) {
      return Text('2FA-Schlüssel ist beschädigt.', style: TextStyle(color: c.dangerText));
    }
    return _Ticking(
      builder: (context, now) {
        final code = cfg.codeAt(now);
        final left = cfg.secondsLeft(now);
        final urgent = left <= 5;
        return Material(
          color: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: c.border),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _copy(context, code),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('2FA-Code', style: TextStyle(color: c.textMuted, fontSize: 12)),
                        const SizedBox(height: 2),
                        AnimatedSwitcher(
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
                              fontFamily: 'JetBrainsMono',
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                              color: urgent ? c.warningText : null,
                            ),
                          ),
                        ),
                        if (urgent)
                          Text(
                            'Nächster: ${formatOtp(cfg.codeAt(now.add(Duration(seconds: left))))}',
                            style: TextStyle(color: c.textMuted, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                  CountdownRing(left: left, period: cfg.period, size: 40),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Code kopieren',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () => _copy(context, code),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Kleiner Code für Listen.
class TotpInline extends StatelessWidget {
  const TotpInline({super.key, required this.uri});

  final String uri;

  @override
  Widget build(BuildContext context) {
    final cfg = _tryParse(uri);
    if (cfg == null) return const SizedBox.shrink();
    final c = MintaColors.of(context);
    return _Ticking(
      builder: (context, now) {
        final code = cfg.codeAt(now);
        final left = cfg.secondsLeft(now);
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _copy(context, code),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatOtp(code),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: left <= 5 ? c.warningText : c.accentText,
                  ),
                ),
                const SizedBox(width: 8),
                CountdownRing(left: left, period: cfg.period, size: 22, showNumber: false),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Ring, der mit der Restzeit kleiner wird.
class CountdownRing extends StatelessWidget {
  const CountdownRing({
    super.key,
    required this.left,
    required this.period,
    this.size = 40,
    this.showNumber = true,
  });

  final int left;
  final int period;
  final double size;
  final bool showNumber;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final color = left <= 5 ? c.warningText : c.mintStrong;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: left / period),
      duration: const Duration(milliseconds: 900),
      builder: (context, v, _) => CustomPaint(
        size: Size.square(size),
        painter: _RingPainter(value: v, color: color, track: c.divider),
        child: SizedBox.square(
          dimension: size,
          child: showNumber
              ? Center(
                  child: Text(
                    '$left',
                    style: TextStyle(
                      fontSize: size * 0.32,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                )
              : null,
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
