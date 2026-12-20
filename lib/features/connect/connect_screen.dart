import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/storage/stick_monitor.dart';
import '../../theme/minta_colors.dart';
import '../../widgets/minta_logo.dart';

/// Warte-Bildschirm: Stick anstecken. Pulsierende Ringe um das Logo.
class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    final monitor = MintaScope.of(context).monitor;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
          child: Column(
            children: [
              Row(
                children: [
                  Text('Minta', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  _Chip(icon: Icons.wifi_off_rounded, label: 'Offline'),
                ],
              ),
              const Spacer(),
              const _PulsingLogo(),
              const SizedBox(height: 40),
              Text(
                'USB-C-Stick anstecken',
                style: text.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Dein Tresor liegt nur auf dem Stick.\nOhne ihn ist auf diesem Handy nichts gespeichert.',
                style: text.bodyMedium?.copyWith(height: 1.5),
                textAlign: TextAlign.center,
              ),
              const Spacer(),
              if (monitor is FakeStickMonitor) ...[
                FilledButton.icon(
                  onPressed: () => monitor.insert(
                    const StickInfo(id: 'sim-1', label: 'MINTA-VAULT', hasVault: true),
                  ),
                  icon: const Icon(Icons.usb_rounded),
                  label: const Text('Tresor-Stick simulieren'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Nur im Debug-Build sichtbar',
                  style: text.bodySmall?.copyWith(color: c.textMuted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: c.mintTint, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c.accentText),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: c.accentText, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _PulsingLogo extends StatefulWidget {
  const _PulsingLogo();

  @override
  State<_PulsingLogo> createState() => _PulsingLogoState();
}

class _PulsingLogoState extends State<_PulsingLogo> with SingleTickerProviderStateMixin {
  late final _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))
    ..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mint = MintaColors.of(context).mint;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return SizedBox.square(
      dimension: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!reduceMotion)
            AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) => CustomPaint(
                size: const Size.square(220),
                painter: _RingsPainter(_ctrl.value, mint),
              ),
            ),
          const MintaLogo(size: 88),
        ],
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      final eased = Curves.easeOut.transform(p);
      final radius = 48 + eased * (size.width / 2 - 48);
      final opacity = math.max(0.0, 1 - p) * 0.55;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: opacity),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.t != t;
}
