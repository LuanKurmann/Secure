import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/security/lock_controller.dart';
import '../../core/crypto/vault_crypto.dart';
import '../../core/vault/vault.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import 'recovery_panel.dart';

enum _Step { read, derive, open }

/// Master-Passwort eingeben. Nichts wird auf dem Handy gespeichert.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key});

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> with SingleTickerProviderStateMixin {
  final _password = TextEditingController();
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  bool _obscure = true;
  bool _busy = false;
  _Step? _step;
  String? _error;
  bool _recovery = false;

  @override
  void dispose() {
    _password
      ..clear()
      ..dispose();
    _shake.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final services = MintaScope.of(context);
    final stick = services.lock.stick;
    if (_busy || stick == null || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _step = _Step.read;
    });
    try {
      final header = await services.repository.readHeader(stick);
      if (!mounted) return;
      setState(() => _step = _Step.derive);
      final watch = Stopwatch()..start();
      final vault = await services.keys.unlockWithPassword(header, _password.text);
      watch.stop();
      if (!mounted) {
        vault.lock();
        return;
      }
      setState(() => _step = _Step.open);
      final VaultContents contents;
      try {
        contents = await VaultContents.load(vault, services.repository, stick);
      } on Object {
        vault.lock();
        rethrow;
      }
      if (!mounted) {
        contents.close();
        vault.lock();
        return;
      }
      _password.clear();
      services.lock.unlocked(vault, contents, kdfDuration: watch.elapsed);
    } on WrongCredentials {
      _fail('Passwort stimmt nicht.');
    } on FormatException catch (e) {
      _fail(e.message);
    } on DecryptionFailed {
      _fail('Die Einträge auf dem Stick sind beschädigt oder wurden verändert.');
    } on Exception catch (e) {
      _fail('Stick konnte nicht gelesen werden: $e');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _step = null;
      _error = message;
    });
    _shake.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final lock = MintaScope.of(context).lock;
    final reason = switch (lock.lastReason) {
      LockReason.appLeft => 'Gesperrt, weil du die App verlassen hast.',
      LockReason.manual => 'Tresor gesperrt.',
      LockReason.syncTimeout => 'Abgleich-Zeit abgelaufen – gesperrt.',
      _ => null,
    };

    final Widget view;
    if (_step case final step?) {
      view = _Unlocking(key: const ValueKey('busy'), current: step);
    } else if (_recovery) {
      view = ListView(
        key: const ValueKey('recovery'),
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
        children: [RecoveryPanel(onCancel: () => setState(() => _recovery = false))],
      );
    } else {
      view = _form(reason);
    }
    return Scaffold(
      body: MintGlow(
        center: const Alignment(0, -0.85),
        radius: 0.85,
        opacity: _step == null ? 0.25 : 0,
        child: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            child: view,
          ),
        ),
      ),
    );
  }

  Widget _form(String? reason) {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    final lock = MintaScope.of(context).lock;
    return LayoutBuilder(
      key: const ValueKey('password'),
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: IntrinsicHeight(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1F0F766E),
                            blurRadius: 24,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: IconBox(
                        MintaIcons.stickCheck,
                        size: 64,
                        radius: 20,
                        background: c.surface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Stick erkannt', style: text.headlineMedium),
                  const SizedBox(height: 6),
                  Text(
                    '${lock.stick?.label ?? 'Stick'} · verschlüsselt',
                    style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12, color: c.textMuted),
                  ),
                  if (reason != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      reason,
                      style: text.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 13.5),
                    ),
                  ],
                  const SizedBox(height: 32),
                  Labeled(
                    label: 'Master-Passwort',
                    child: AnimatedBuilder(
                      animation: _shake,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(
                          math.sin(_shake.value * math.pi * 6) * 10 * (1 - _shake.value),
                          0,
                        ),
                        child: child,
                      ),
                      child: TextField(
                        controller: _password,
                        obscureText: _obscure,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        keyboardType: TextInputType.visiblePassword,
                        autofillHints: const <String>[],
                        textInputAction: TextInputAction.go,
                        onSubmitted: (_) => _unlock(),
                        style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 15),
                        decoration: InputDecoration(
                          hintText: '••••••••••••',
                          errorText: _error,
                          errorMaxLines: 4,
                          suffixIcon: IconButton(
                            tooltip: _obscure ? 'Anzeigen' : 'Verbergen',
                            icon: Icon(_obscure ? MintaIcons.eye : MintaIcons.eyeOff, size: 20),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(MintaIcons.shield, size: 16, color: c.accentText),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Wird bei jedem Öffnen abgefragt. Kein Schlüssel bleibt auf dem Handy.',
                          style: text.bodySmall?.copyWith(fontSize: 12.5, height: 1.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  const Spacer(),
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _recovery = true),
                      child: const Text(
                        'Passwort vergessen? Notfall-Wörter verwenden',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [
                        BoxShadow(color: Color(0x3314B8A6), blurRadius: 24, offset: Offset(0, 10)),
                      ],
                    ),
                    child: TapScale(
                      child: FilledButton.icon(
                        style: mintButton(context, height: 56),
                        onPressed: _unlock,
                        icon: const Icon(MintaIcons.unlock, size: 19),
                        label: const Text('Entsperren'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ring mit Schloss und die drei echten Schritte beim Entsperren.
class _Unlocking extends StatelessWidget {
  const _Unlocking({super.key, required this.current});

  final _Step current;

  static const _labels = {
    _Step.read: ('Tresor-Kopf lesen', 'vom Stick'),
    _Step.derive: ('Schlüssel ableiten', 'Argon2id'),
    _Step.open: ('Einträge entschlüsseln', 'XChaCha20-Poly1305'),
  };

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            SizedBox.square(
              dimension: 92,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    strokeWidth: 3,
                    color: c.mintStrong,
                    backgroundColor: c.border,
                  ),
                  Center(child: Icon(MintaIcons.lock, size: 28, color: c.accentText)),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'Tresor wird entschlüsselt',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 22),
            ),
            const SizedBox(height: 26),
            MintaCard(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Column(
                children: [
                  for (final step in _Step.values)
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 250),
                      opacity: step.index <= current.index ? 1 : 0.45,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: 20,
                              child: step.index < current.index
                                  ? Icon(MintaIcons.check, size: 20, color: c.accentText)
                                  : step == current
                                  ? Padding(
                                      padding: const EdgeInsets.all(1),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: c.mintStrong,
                                        backgroundColor: c.border,
                                      ),
                                    )
                                  : Center(
                                      child: Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: c.textMuted,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _labels[step]!.$1,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    _labels[step]!.$2,
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 11,
                                      color: c.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
