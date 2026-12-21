import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/security/lock_controller.dart';
import '../../core/storage/stick_monitor.dart';
import '../../core/storage/stick_storage.dart';
import '../../core/vault/vault_repository.dart';
import '../../theme/minta_colors.dart';
import '../../widgets/minta_logo.dart';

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
          body: SafeArea(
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
                              Text(
                                'Minta',
                                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const Spacer(),
                              const _Chip(icon: Icons.wifi_off_rounded, label: 'Offline'),
                            ],
                          ),
                          const Spacer(),
                          const _PulsingLogo(),
                          const SizedBox(height: 40),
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
                                  style: text.bodyMedium?.copyWith(height: 1.5),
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
                                child: Text('Erkannt: ${lock.stick!.label}', style: text.bodySmall),
                              ),
                            FilledButton.icon(
                              onPressed: _requesting ? null : _requestAccess,
                              icon: const Icon(Icons.usb_rounded),
                              label: const Text('Stick auswählen'),
                            ),
                          ] else if (state == VaultLockState.noStick &&
                              services.monitor is StickDiagnostics) ...[
                            TextButton.icon(
                              onPressed: () =>
                                  _showDiagnostics(services.monitor as StickDiagnostics),
                              icon: const Icon(Icons.bug_report_outlined, size: 18),
                              label: const Text('Stick wird nicht erkannt? Diagnose'),
                            ),
                          ] else if (state == VaultLockState.noStick &&
                              services.simulation != null) ...[
                            FilledButton.icon(
                              onPressed: () => _simulate(withVault: true),
                              icon: const Icon(Icons.usb_rounded),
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
                        ],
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
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Bericht kopieren'),
              ),
            ),
          ],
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
