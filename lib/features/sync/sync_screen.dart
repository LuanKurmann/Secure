import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/storage/stick_storage.dart';
import '../../core/vault/backup_sync.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';

/// Abgleich mit dem Backup-Stick. Der Tresor bleibt offen, solange das
/// 60-Sekunden-Fenster läuft.
class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lock = MintaScope.of(context).lock;
    final sync = lock.sync;
    if (sync == null) return const SizedBox.shrink();
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: ListenableBuilder(
            listenable: sync,
            builder: (context, _) {
              final (icon, title, body) = _copy(sync);
              final waiting = switch (sync.step) {
                SyncStep.removeOrigin ||
                SyncStep.insertOther ||
                SyncStep.reinsertOrigin ||
                SyncStep.done => true,
                _ => false,
              };
              return Padding(
                padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text('Backup abgleichen', style: text.titleMedium),
                        const Spacer(),
                        if (sync.step != SyncStep.done)
                          TextButton(onPressed: lock.endSync, child: const Text('Abbrechen')),
                      ],
                    ),
                    const Spacer(),
                    _Countdown(
                      remaining: sync.remaining,
                      total: sync.window,
                      active: waiting,
                      busy: sync.step == SyncStep.working,
                      icon: icon,
                    ),
                    const SizedBox(height: 32),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Column(
                        key: ValueKey('${sync.step}${sync.message}'),
                        children: [
                          Text(title, style: text.headlineSmall, textAlign: TextAlign.center),
                          const SizedBox(height: 10),
                          Text(
                            body,
                            style: text.bodyMedium?.copyWith(color: c.textSecondary, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    ..._actions(context, sync, c),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  (IconData, String, String) _copy(BackupSync s) => switch (s.step) {
    SyncStep.removeOrigin => (
      MintaIcons.eject,
      'Stick abziehen',
      s.message ?? 'Zieh den Stick „${s.origin.label}“ ab. Der Tresor bleibt dabei offen.',
    ),
    SyncStep.insertOther => (
      MintaIcons.stick,
      'Zweiten Stick anstecken',
      s.message ?? 'Steck jetzt den Backup-Stick an. Ein leerer Stick wird zum Backup.',
    ),
    SyncStep.otherNeedsAccess => (
      MintaIcons.folderOpen,
      'Zweiten Stick freigeben',
      'Wähle im nächsten Fenster den Stick selbst (oberste Ebene) und tippe auf '
          '„Zugriff erlauben“.',
    ),
    SyncStep.confirmDirection => (
      MintaIcons.swap,
      'Der zweite Stick ist neuer',
      'Zweiter Stick: Version ${s.theirVersion} mit ${s.theirCount} Einträgen.\n'
          'Dieser Tresor: Version ${s.ourVersion}.\n\n'
          'Welcher Stand soll auf beiden Sticks gelten?',
    ),
    SyncStep.reinsertOrigin => (
      MintaIcons.stick,
      'Ersten Stick wieder anstecken',
      'Damit auch „${s.origin.label}“ den neueren Stand bekommt.',
    ),
    SyncStep.working => (MintaIcons.refresh, 'Einen Moment …', s.message ?? ''),
    SyncStep.done => (
      MintaIcons.check,
      'Abgeglichen',
      '${s.message}\n\nSteck „${s.origin.label}“ wieder an, um weiterzuarbeiten.',
    ),
    SyncStep.failed => (MintaIcons.alert, 'Abgleich gestoppt', s.message ?? ''),
  };

  List<Widget> _actions(BuildContext context, BackupSync s, MintaColors c) {
    final lock = MintaScope.of(context).lock;
    return switch (s.step) {
      SyncStep.otherNeedsAccess => [
        FilledButton.icon(
          onPressed: () async {
            final r = await s.requestOtherAccess();
            if (r == AccessResult.wrongFolder || r == AccessResult.wrongVolume) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Bitte den Stick selbst wählen (oberste Ebene).')),
                );
              }
            }
          },
          icon: const Icon(MintaIcons.stick),
          label: const Text('Stick auswählen'),
        ),
      ],
      SyncStep.confirmDirection => [
        FilledButton(
          onPressed: () => s.chooseTheirs(true),
          child: const Text('Neueren Stand übernehmen'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () => s.chooseTheirs(false),
          child: const Text('Diesen Stand behalten'),
        ),
      ],
      SyncStep.done || SyncStep.failed => [
        FilledButton.icon(
          onPressed: lock.endSync,
          icon: const Icon(MintaIcons.lock),
          label: const Text('Fertig – sperren'),
        ),
      ],
      _ => [const SizedBox(height: 54)],
    };
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({
    required this.remaining,
    required this.total,
    required this.active,
    required this.busy,
    required this.icon,
  });

  final Duration remaining;
  final Duration total;
  final bool active;
  final bool busy;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final fraction = remaining.inMilliseconds / total.inMilliseconds;
    return SizedBox.square(
      dimension: 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (busy)
            SizedBox.square(
              dimension: 172,
              child: CircularProgressIndicator(strokeWidth: 6, color: c.mintStrong),
            )
          else
            TweenAnimationBuilder<double>(
              tween: Tween(end: active ? fraction : 1),
              duration: const Duration(milliseconds: 900),
              builder: (context, v, _) => CustomPaint(
                size: const Size.square(180),
                painter: _RingPainter(v, active ? c.mintStrong : c.border, c.divider),
              ),
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: c.accentText),
              if (active) ...[
                const SizedBox(height: 6),
                Text(
                  '${remaining.inSeconds} s',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontWeight: FontWeight.w600,
                    color: c.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track);

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect.deflate(4), 0, math.pi * 2, false, p..color = track);
    canvas.drawArc(rect.deflate(4), -math.pi / 2, math.pi * 2 * value, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}
