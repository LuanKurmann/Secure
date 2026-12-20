import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/security/lock_controller.dart';
import '../../core/crypto/vault_crypto.dart';
import '../../core/vault/vault.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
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
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    final lock = MintaScope.of(context).lock;
    final reason = switch (lock.lastReason) {
      LockReason.appLeft => 'Gesperrt, weil du die App verlassen hast.',
      LockReason.manual => 'Tresor gesperrt.',
      LockReason.syncTimeout => 'Abgleich-Zeit abgelaufen – gesperrt.',
      _ => null,
    };

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
          children: [
            _StickBadge(label: lock.stick?.label ?? 'Stick'),
            const SizedBox(height: 48),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              child: _recovery
                  ? RecoveryPanel(
                      key: const ValueKey('recovery'),
                      onCancel: () => setState(() => _recovery = false),
                    )
                  : Column(
                      key: const ValueKey('password'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Tresor entsperren', style: text.headlineMedium),
                        const SizedBox(height: 8),
                        Text(reason ?? 'Gib dein Master-Passwort ein.', style: text.bodyMedium),
                        const SizedBox(height: 28),
                        AnimatedBuilder(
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
                            enabled: !_busy,
                            obscureText: _obscure,
                            autocorrect: false,
                            enableSuggestions: false,
                            enableIMEPersonalizedLearning: false,
                            keyboardType: TextInputType.visiblePassword,
                            autofillHints: const <String>[],
                            textInputAction: TextInputAction.go,
                            onSubmitted: (_) => _unlock(),
                            decoration: InputDecoration(
                              hintText: 'Master-Passwort',
                              errorText: _error,
                              prefixIcon: const Icon(Icons.key_rounded),
                              suffixIcon: IconButton(
                                tooltip: _obscure ? 'Anzeigen' : 'Verbergen',
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_rounded
                                      : Icons.visibility_off_rounded,
                                ),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _busy ? null : _unlock,
                          child: const Text('Entsperren'),
                        ),
                        const SizedBox(height: 28),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          child: _step == null
                              ? const SizedBox(width: double.infinity)
                              : _Steps(current: _step!),
                        ),
                        Center(
                          child: TextButton(
                            onPressed: _busy ? null : () => setState(() => _recovery = true),
                            child: const Text('Passwort vergessen? Notfall-Wörter verwenden'),
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.memory_rounded, size: 16, color: c.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Der Schlüssel existiert nur im Arbeitsspeicher und wird beim Sperren überschrieben.',
                    style: text.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StickBadge extends StatelessWidget {
  const _StickBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: c.mintTint, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.usb_rounded, color: c.accentText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  'Verbunden · verschlüsselt',
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: c.mintStrong, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.current});

  final _Step current;

  static const _labels = {
    _Step.read: 'Tresor-Kopf vom Stick lesen',
    _Step.derive: 'Schlüssel ableiten (Argon2id)',
    _Step.open: 'Einträge entschlüsseln (XChaCha20-Poly1305)',
  };

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Column(
      children: [
        for (final step in _Step.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 20,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: step.index < current.index
                        ? Icon(
                            Icons.check_circle_rounded,
                            key: const ValueKey('done'),
                            size: 20,
                            color: c.mintStrong,
                          )
                        : step == current
                        ? CircularProgressIndicator(
                            key: const ValueKey('busy'),
                            strokeWidth: 2.4,
                            color: c.mintStrong,
                          )
                        : Icon(
                            Icons.circle_outlined,
                            key: const ValueKey('todo'),
                            size: 20,
                            color: c.border,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _labels[step]!,
                    style: TextStyle(
                      color: step.index <= current.index ? c.text : c.textMuted,
                      fontWeight: step == current ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
