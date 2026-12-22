import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/security/lock_controller.dart';
import '../../core/storage/stick_monitor.dart';
import '../../core/storage/stick_storage.dart';
import '../../core/vault/vault_repository.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_logo.dart';
import '../../widgets/minta_ui.dart';

/// Warte-Bildschirm: Stick anstecken → (einmalig) freigeben.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  bool _requesting = false;
  String? _accessError;

  Future<void> _requestAccess() async {
    final lock = MintaScope.of(context).lock;
    setState(() {
      _requesting = true;
      _accessError = null;
    });
    final result = await lock.requestAccess();
    if (!mounted) return;
    setState(() {
      _requesting = false;
      _accessError = switch (result) {
        AccessResult.granted || AccessResult.cancelled => null,
        AccessResult.wrongFolder =>
          'Bitte nicht einen Ordner wählen, sondern den Stick selbst (oberste Ebene).',
        AccessResult.wrongVolume => 'Das war ein anderer Speicher. Bitte den USB-Stick wählen.',
      };
    });
  }

  Future<void> _simulate({required bool withVault}) async {
    final services = MintaScope.of(context);
    final sim = services.simulation!;
    final monitor = services.monitor as FakeStickMonitor;
    if (withVault) {
      const stick = StickInfo(id: 'sim-vault', label: 'MINTA-VAULT');
      final created = await services.keys.create(
        password: SimulatedStickStorage.demoPassword,
        kdf: services.kdf,
      );
      created.vault.lock();
      created.recovery.wipe();
      sim.preload(stick.id, {VaultRepository.headerPath: created.header.serialize()});
      monitor.insert(stick);
    } else {
      monitor.insert(const StickInfo(id: 'sim-empty', label: 'SanDisk 64 GB'));
    }
  }

  Future<void> _showDiagnostics(StickDiagnostics diagnostics) async {
    final report = await diagnostics.diagnose();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _DiagnosticsSheet(report: report),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    final services = MintaScope.of(context);
    final lock = services.lock;

    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) {
        final state = lock.state;
        final (title, body) = switch (state) {
          VaultLockState.checking => ('Stick wird geprüft …', 'Einen Moment.'),
          VaultLockState.needsAccess => (
            'Stick freigeben',
            'Android fragt einmal pro Stick nach. Wähle im nächsten Fenster den Stick selbst '
                '(oberste Ebene) und tippe auf „Zugriff erlauben“.',
          ),
          _ => (
            'USB-C-Stick anstecken',
            'Dein Tresor liegt nur auf dem Stick.\nOhne ihn ist auf diesem Handy nichts gespeichert.',
          ),
        };
        final error = _accessError ?? lock.stickError;

        return Scaffold(
          body: MintGlow(
            child: SafeArea(
              // Scrollt nur, wenn der Platz nicht reicht (kleine Fenster, Autofill-Leiste).
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                const MintaLogo(size: 30),
                                const SizedBox(width: 9),
                                Text(
                                  'Minta',
                                  style: text.titleMedium?.copyWith(
                                    fontFamily: 'SpaceGrotesk',
                                    fontSize: 19,
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            const _PulsingStick(),
                            const SizedBox(height: 36),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: Column(
                                key: ValueKey(state),
                                children: [
                                  Text(
                                    title,
                                    style: text.headlineMedium,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    body,
                                    style: text.bodyMedium?.copyWith(
                                      height: 1.55,
                                      fontSize: 15,
                                      color: c.textMuted,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                            if (error != null) ...[
                              const SizedBox(height: 16),
                              Text(
                                error,
                                style: TextStyle(color: c.dangerText),
                                textAlign: TextAlign.center,
                              ),
                            ],
                            const Spacer(),
                            if (state == VaultLockState.needsAccess) ...[
                              if (lock.stick != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(
                                    'Erkannt: ${lock.stick!.label}',
                                    style: text.bodySmall,
                                  ),
                                ),
                              FilledButton.icon(
                                onPressed: _requesting ? null : _requestAccess,
                                icon: const Icon(MintaIcons.stick),
                                label: const Text('Stick auswählen'),
                              ),
                            ] else if (state == VaultLockState.noStick &&
                                services.monitor is StickDiagnostics) ...[
                              TextButton.icon(
                                onPressed: () =>
                                    _showDiagnostics(services.monitor as StickDiagnostics),
                                icon: const Icon(MintaIcons.bug, size: 18),
                                label: const Text('Stick wird nicht erkannt? Diagnose'),
                              ),
                            ] else if (state == VaultLockState.noStick &&
                                services.simulation != null) ...[
                              FilledButton.icon(
                                onPressed: () => _simulate(withVault: true),
                                icon: const Icon(MintaIcons.stick),
                                label: const Text('Tresor-Stick simulieren'),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                onPressed: () => _simulate(withVault: false),
                                child: const Text('Neuen Stick simulieren'),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Simulation · Passwort: ${SimulatedStickStorage.demoPassword}',
                                style: text.bodySmall?.copyWith(color: c.textMuted),
                              ),
                            ],
                            const SizedBox(height: 16),
                            Text(
                              'DATEN NUR AUF DEM STICK · OFFLINE',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 10.5,
                                letterSpacing: 0.6,
                                color: c.textMuted,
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
          ),
        );
      },
    );
  }
}

/// Technischer Bericht; enthält keine Tresor-Daten und darf kopiert werden.
class _DiagnosticsSheet extends StatelessWidget {
  const _DiagnosticsSheet({required this.report});

  final String report;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: SelectableText(
                  report,
                  style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12, color: c.text),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: report));
                  if (context.mounted) Navigator.pop(context);
                },
                icon: const Icon(MintaIcons.copy),
                label: const Text('Bericht kopieren'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Schwebender Stick mit Ringen, die nach aussen laufen.
class _PulsingStick extends StatefulWidget {
  const _PulsingStick();

  @override
  State<_PulsingStick> createState() => _PulsingStickState();
}

class _PulsingStickState extends State<_PulsingStick> with SingleTickerProviderStateMixin {
  // Gemeinsame Periode: zwei Ring-Durchläufe (2,6 s) je Auf-und-ab.
  late final _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200))
    ..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: 250,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, child) => CustomPaint(
              painter: _RingsPainter(still ? null : (_ctrl.value * 2) % 1, c.mint),
              child: Center(
                child: Container(
                  width: 134,
                  height: 134,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.surface,
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(color: Color(0x1F0F766E), blurRadius: 40, offset: Offset(0, 18)),
                    ],
                  ),
                  child: Transform.translate(
                    offset: Offset(0, still ? 0 : -4 * math.sin(_ctrl.value * 2 * math.pi)),
                    child: child,
                  ),
                ),
              ),
            ),
            child: CustomPaint(size: const Size(64, 104), painter: _StickPainter(c)),
          ),
        ),
      ),
    );
  }
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.c);

  final MintaColors c;

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color color, [double width = 2]) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    RRect box(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
    canvas
      ..drawRRect(box(20, 3, 24, 22, 5), line(c.textMuted))
      ..drawLine(const Offset(27, 13), const Offset(37, 13), line(c.textMuted))
      ..drawRRect(box(8, 23, 48, 78, 13), Paint()..color = c.surface)
      ..drawRRect(box(8, 23, 48, 78, 13), line(c.accentText))
      ..drawLine(const Offset(24, 47), const Offset(40, 47), line(c.outline))
      ..drawLine(const Offset(24, 55), const Offset(34, 55), line(c.outline))
      ..drawCircle(const Offset(32, 81), 5, Paint()..color = c.mint);
  }

  @override
  bool shouldRepaint(_StickPainter old) => old.c != c;
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.t, this.color);

  /// `null` = ruhender Ring (reduzierte Bewegung).
  final double? t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final base = size.width / 2;
    void ring(double scale, double alpha) => canvas.drawCircle(
      center,
      base * scale,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: alpha),
    );
    final now = t;
    if (now == null) return ring(1, 0.7);
    for (final shift in const [0.0, 0.5]) {
      final p = (now + shift) % 1.0;
      ring(0.55 + 1.15 * Curves.easeOut.transform(p), 0.8 * (1 - p));
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.t != t || old.color != color;
}
