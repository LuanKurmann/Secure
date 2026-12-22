import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/bip39_english.dart';
import '../../core/vault/recovery_phrase.dart';
import '../../core/vault/vault.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
import '../../widgets/new_password_form.dart';

/// Passwort vergessen: mit den 24 Notfall-Wörtern öffnen und sofort ein
/// neues Master-Passwort festlegen.
class RecoveryPanel extends StatefulWidget {
  const RecoveryPanel({super.key, required this.onCancel});

  final VoidCallback onCancel;

  @override
  State<RecoveryPanel> createState() => _RecoveryPanelState();
}

class _RecoveryPanelState extends State<RecoveryPanel> {
  final _words = TextEditingController();
  final _focus = FocusNode();
  UnlockedVault? _vault;
  bool _busy = false;
  String? _error;

  static final _known = bip39English.toSet();

  @override
  void dispose() {
    _words
      ..clear()
      ..dispose();
    _focus.dispose();
    // Abbruch nach dem Öffnen, aber vor dem neuen Passwort: Schlüssel weg.
    _vault?.lock();
    super.dispose();
  }

  List<String> get _tokens =>
      _words.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  /// Vorschläge für das Wort, das gerade getippt wird.
  List<String> get _suggestions {
    final t = _words.text;
    if (t.isEmpty || t.endsWith(' ') || t.endsWith('\n')) return const [];
    final partial = _tokens.last;
    if (_known.contains(partial)) return const [];
    return bip39English.where((w) => w.startsWith(partial)).take(4).toList();
  }

  void _complete(String word) {
    final t = _words.text;
    final cut = t.lastIndexOf(RegExp(r'\s')) + 1;
    final next = '${t.substring(0, cut)}$word ';
    _words.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _focus.requestFocus();
  }

  Future<void> _open() async {
    final services = MintaScope.of(context);
    final stick = services.lock.stick;
    if (stick == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final phrase = await RecoveryPhrase.parse(_words.text);
      final header = await services.repository.readHeader(stick);
      final vault = await services.keys.unlockWithRecovery(header, phrase);
      phrase.wipe();
      _words.clear();
      if (!mounted) {
        vault.lock();
        return;
      }
      setState(() => _vault = vault);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    } on WrongCredentials {
      setState(() => _error = 'Diese Wörter gehören nicht zu diesem Tresor.');
    } on Object catch (e) {
      setState(() => _error = 'Stick konnte nicht gelesen werden: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setPassword(String password) async {
    final services = MintaScope.of(context);
    final stick = services.lock.stick;
    final vault = _vault;
    if (stick == null || vault == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final header = await services.repository.readHeader(stick);
      final next = await services.keys.changePassword(header, vault, password);
      await services.repository.writeHeader(stick, next);
      final back = await services.repository.readHeader(stick);
      if (!listEquals(back.serialize(), next.serialize())) {
        throw StateError('Gegenprobe fehlgeschlagen');
      }
      final contents = await VaultContents.load(vault, services.repository, stick);
      if (!mounted) {
        contents.close();
        return;
      }
      _vault = null; // gehört jetzt dem LockController
      services.lock.unlocked(vault, contents);
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Speichern fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: _vault == null ? _wordsStep(text) : _passwordStep(text),
    );
  }

  Widget _wordsStep(TextTheme text) {
    final c = MintaColors.of(context);
    return Column(
      key: const ValueKey('words'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Mit Notfall-Wörtern öffnen', style: text.headlineMedium),
        const SizedBox(height: 8),
        Text(
          'Gib die 24 Wörter von deinem Papier ein, in der richtigen Reihenfolge, getrennt '
          'durch Leerzeichen.',
          style: text.bodyMedium?.copyWith(color: c.textSecondary, height: 1.5),
        ),
        const SizedBox(height: 20),
        ListenableBuilder(
          listenable: _words,
          builder: (context, _) {
            final tokens = _tokens;
            final unknown = [
              for (final (i, w) in tokens.indexed)
                if (!_known.contains(w) && (i < tokens.length - 1 || _words.text.endsWith(' ')))
                  i + 1,
            ];
            final suggestions = _suggestions;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _words,
                  focusNode: _focus,
                  enabled: !_busy,
                  minLines: 4,
                  maxLines: 6,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  keyboardType: TextInputType.visiblePassword,
                  style: const TextStyle(fontFamily: 'JetBrainsMono', height: 1.5),
                  decoration: InputDecoration(
                    hintText: 'wort1 wort2 wort3 …',
                    errorText: _error,
                    errorMaxLines: 3,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      '${tokens.length} / 24 Wörter',
                      style: TextStyle(
                        color: tokens.length == 24 ? c.accentText : c.textMuted,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (unknown.isNotEmpty)
                      Expanded(
                        child: Text(
                          'Unbekannt: Wort ${unknown.join(', ')}',
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.dangerText, fontSize: 13),
                        ),
                      ),
                  ],
                ),
                if (suggestions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final w in suggestions)
                        ActionChip(
                          label: Text(w, style: const TextStyle(fontFamily: 'JetBrainsMono')),
                          onPressed: () => _complete(w),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: !_busy && tokens.length == 24 && unknown.isEmpty ? _open : null,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : const Text('Tresor öffnen'),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : widget.onCancel,
          child: const Text('Zurück zum Passwort'),
        ),
      ],
    );
  }

  Widget _passwordStep(TextTheme text) => Column(
    key: const ValueKey('password'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Neues Master-Passwort', style: text.headlineMedium),
      const SizedBox(height: 8),
      Text(
        'Die Wörter stimmen. Leg jetzt ein neues Passwort fest – das alte gilt danach nicht '
        'mehr. Die Notfall-Wörter bleiben gültig.',
        style: text.bodyMedium?.copyWith(color: MintaColors.of(context).textSecondary, height: 1.5),
      ),
      const SizedBox(height: 20),
      NewPasswordForm(busy: _busy, submitLabel: 'Speichern und öffnen', onSubmit: _setPassword),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: TextStyle(color: MintaColors.of(context).dangerText)),
      ],
    ],
  );
}
