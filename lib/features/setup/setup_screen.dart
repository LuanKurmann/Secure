import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/generator/password_generator.dart';
import '../../core/vault/recovery_phrase.dart';
import '../../core/vault/vault.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import 'password_strength.dart';

enum _Step { intro, password, creating, words, check, saving, done }

/// Ersteinrichtung auf einem Stick ohne Tresor.
///
/// Reihenfolge mit Absicht: Der Tresor-Kopf wird erst geschrieben, wenn die
/// Notfall-Wörter abgeschrieben und geprüft sind. Bricht man vorher ab,
/// bleibt der Stick unverändert.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> with WidgetsBindingObserver {
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  final _checks = List.generate(3, (_) => TextEditingController());
  late final List<int> _checkPositions;

  _Step _step = _Step.intro;
  CreatedVault? _created;
  Duration? _kdfTime;
  bool _wordsVisible = false;
  String? _error;

  /// Wie oft eine Passphrase vorgeschlagen wurde (0 = nie).
  int _suggested = 0;
  String _phrase = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final rnd = Random.secure();
    final set = <int>{};
    while (set.length < 3) {
      set.add(rnd.nextInt(RecoveryPhrase.wordCount));
    }
    _checkPositions = set.toList()..sort();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Wörter verbergen, sobald die App den Vordergrund verliert.
    if (state != AppLifecycleState.resumed && _wordsVisible) {
      setState(() => _wordsVisible = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Abbruch (z. B. Stick ab): nichts im Speicher zurücklassen.
    if (_step != _Step.done) _created?.vault.lock();
    _created?.recovery.wipe();
    for (final c in [_pw, _pw2, ..._checks]) {
      c
        ..clear()
        ..dispose();
    }
    super.dispose();
  }

  void _go(_Step step) => setState(() {
    _error = null;
    _step = step;
  });

  Future<void> _create() async {
    _go(_Step.creating);
    final services = MintaScope.of(context);
    final watch = Stopwatch()..start();
    final created = await services.keys.create(password: _pw.text, kdf: services.kdf);
    watch.stop();
    if (!mounted) {
      created.vault.lock();
      created.recovery.wipe();
      return;
    }
    _pw.clear();
    _phrase = '';
    _pw2.clear();
    _created = created;
    _kdfTime = watch.elapsed;
    _go(_Step.words);
  }

  void _verify() {
    final words = _created!.recovery.words;
    for (var i = 0; i < 3; i++) {
      if (_checks[i].text.trim().toLowerCase() != words[_checkPositions[i]]) {
        setState(() => _error = 'Wort ${_checkPositions[i] + 1} stimmt nicht. Bitte nachsehen.');
        return;
      }
    }
    _save();
  }

  Future<void> _save() async {
    _go(_Step.saving);
    final services = MintaScope.of(context);
    final stick = services.lock.stick;
    try {
      if (stick == null) throw StateError('Stick wurde abgezogen.');
      await services.repository.writeHeader(stick, _created!.header);
      // Gegenprobe: zurücklesen und vergleichen.
      final back = await services.repository.readHeader(stick);
      if (!_sameBytes(back.serialize(), _created!.header.serialize())) {
        throw StateError('Gegenprobe fehlgeschlagen.');
      }
      _created!.recovery.wipe();
      for (final c in _checks) {
        c.clear();
      }
      if (mounted) _go(_Step.done);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _step = _Step.check;
        _error = 'Speichern auf dem Stick fehlgeschlagen: $e';
      });
    }
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _finish() async {
    final services = MintaScope.of(context);
    final stick = services.lock.stick;
    if (stick == null) return;
    final contents = await VaultContents.load(_created!.vault, services.repository, stick);
    services.lock.unlocked(_created!.vault, contents, kdfDuration: _kdfTime);
  }

  @override
  Widget build(BuildContext context) {
    final busy = _step == _Step.creating || _step == _Step.saving;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
                child: _Progress(step: _number, label: _stepLabel),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_step),
                    child: AbsorbPointer(absorbing: busy, child: _body()),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Sichtbarer Schritt 1–5; Warten zählt zum Schritt davor.
  int get _number => switch (_step) {
    _Step.intro => 1,
    _Step.password || _Step.creating => 2,
    _Step.words => 3,
    _Step.check || _Step.saving => 4,
    _Step.done => 5,
  };

  String get _stepLabel => switch (_number) {
    1 => 'Schritt 1 von 5 · Stick',
    2 => 'Schritt 2 von 5 · Master-Passwort',
    3 => 'Schritt 3 von 5 · Notfall-Wörter',
    4 => 'Schritt 4 von 5 · Prüfen',
    _ => 'Fertig',
  };

  Widget _body() => switch (_step) {
    _Step.intro => _intro(),
    _Step.password => _password(),
    _Step.creating => const _Busy(
      title: 'Schlüssel wird erzeugt',
      body: 'Argon2id mit 256 MiB Speicher – absichtlich langsam, damit Raten teuer wird.',
    ),
    _Step.words => _words(),
    _Step.check => _check(),
    _Step.saving => const _Busy(
      title: 'Wird auf den Stick geschrieben',
      body: 'Stick bitte nicht abziehen.',
    ),
    _Step.done => _done(),
  };

  Widget _page({
    required String title,
    required String body,
    required List<Widget> children,
    required Widget action,
    VoidCallback? onBack,
  }) {
    final text = Theme.of(context).textTheme;
    final c = MintaColors.of(context);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            children: [
              Text(title, style: text.headlineMedium),
              const SizedBox(height: 8),
              Text(body, style: text.bodyMedium?.copyWith(color: c.textSecondary, height: 1.5)),
              const SizedBox(height: 24),
              ...children,
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: TextStyle(color: c.dangerText)),
              ],
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(22, 0, 22, onBack == null ? 24 : 8),
          child: Column(
            children: [
              action,
              if (onBack != null)
                TextButton(
                  onPressed: onBack,
                  style: TextButton.styleFrom(
                    foregroundColor: c.textSecondary,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Zurück'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _intro() {
    final lock = MintaScope.of(context).lock;
    return _page(
      title: 'Neuen Tresor einrichten',
      body:
          'Auf „${lock.stick?.label ?? 'Stick'}“ liegt noch kein Minta-Tresor. '
          'Minta legt einen Ordner MINTA an.',
      children: [
        MintaCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              IconBox(
                MintaIcons.stick,
                size: 46,
                radius: 14,
                color: MintaColors.of(context).textSecondary,
                background: MintaColors.of(context).surfaceMuted,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lock.stick?.label ?? 'Stick',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Vorhandene Dateien bleiben unverändert',
                      style: TextStyle(color: MintaColors.of(context).textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const _Note(
          icon: MintaIcons.info,
          text: 'Der Stick wird nicht formatiert. Was schon darauf liegt, ist nicht geschützt.',
        ),
        const SizedBox(height: 12),
        const _Note(
          icon: MintaIcons.key,
          text:
              'Du brauchst ein Master-Passwort. Es wird nirgends gespeichert – vergessen '
              'heißt: nur die 24 Notfall-Wörter helfen noch.',
        ),
      ],
      action: FilledButton(onPressed: () => _go(_Step.password), child: const Text('Einrichten')),
    );
  }

  /// Sechs zufällige Wörter (rund 66 Bit), sichtbar zum Einprägen.
  void _suggest() => setState(() {
    _phrase = PasswordGenerator()
        .generate(const GeneratorOptions(mode: GeneratorMode.words, wordCount: 6))
        .value;
    _pw.text = _phrase;
    _pw2.clear();
    _suggested++;
  });

  Widget _password() {
    return ListenableBuilder(
      listenable: Listenable.merge([_pw, _pw2]),
      builder: (context, _) {
        final strength = PasswordStrength.of(_pw.text);
        final match = _pw.text.isNotEmpty && _pw.text == _pw2.text;
        final ok = strength.acceptable && match;
        return _page(
          title: 'Master-Passwort festlegen',
          body:
              'Das einzige Passwort, das du dir merken musst. Mehrere Wörter hintereinander '
              'sind sicher und gut merkbar.',
          onBack: () => _go(_Step.intro),
          children: [
            _PasswordField(
              key: ValueKey(_suggested),
              controller: _pw,
              label: 'Master-Passwort',
              hint: 'mind. 12 Zeichen',
              visible: _suggested > 0,
            ),
            const SizedBox(height: 12),
            _StrengthBar(strength: strength),
            const SizedBox(height: 16),
            _PasswordField(
              controller: _pw2,
              label: 'Wiederholen',
              error: _pw2.text.isNotEmpty && !match ? 'Stimmt nicht überein.' : null,
            ),
            const SizedBox(height: 16),
            DashedButton(label: 'Passphrase vorschlagen', onPressed: _suggest),
            if (_suggested > 0) ...[
              const SizedBox(height: 12),
              MintaCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_pw.text == _phrase)
                      Text(
                        _phrase,
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 15,
                          height: 1.6,
                        ),
                      ),
                    Text(
                      'Präg dir die Wörter mit den Strichen ein und tippe sie bei „Wiederholen“ selbst.',
                      style: TextStyle(
                        color: MintaColors.of(context).textMuted,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          action: FilledButton(onPressed: ok ? _create : null, child: const Text('Weiter')),
        );
      },
    );
  }

  Widget _words() {
    final c = MintaColors.of(context);
    final words = _created!.recovery.words;
    final grid = GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      childAspectRatio: 3.8,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      children: [
        for (final (i, w) in words.indexed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Text('${i + 1}', style: TextStyle(color: c.textMuted, fontSize: 13)),
                ),
                Expanded(
                  // Fester Name für die Emulator-Tests (Android: resource-id).
                  child: Semantics(
                    identifier: 'recovery-word-${i + 1}',
                    container: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return _page(
      title: '24 Notfall-Wörter',
      body:
          'Schreib sie von Hand auf Papier ab, in dieser Reihenfolge. Nicht fotografieren, '
          'nicht drucken, nicht abtippen. Bewahre das Papier getrennt vom Stick auf.',
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            ImageFiltered(
              enabled: !_wordsVisible,
              imageFilter: ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9),
              child: grid,
            ),
            if (!_wordsVisible)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(200, 50)),
                onPressed: () => setState(() => _wordsVisible = true),
                icon: const Icon(MintaIcons.eye),
                label: const Text('Wörter anzeigen'),
              ),
          ],
        ),
      ],
      action: FilledButton(
        onPressed: _wordsVisible
            ? () {
                setState(() => _wordsVisible = false);
                _go(_Step.check);
              }
            : null,
        child: const Text('Alle 24 abgeschrieben'),
      ),
    );
  }

  Widget _check() {
    return _page(
      title: 'Kurz prüfen',
      body: 'Gib diese drei Wörter von deinem Papier ein.',
      onBack: () => _go(_Step.words),
      children: [
        for (var i = 0; i < 3; i++) ...[
          Semantics(
            identifier: 'recovery-check-${_checkPositions[i] + 1}',
            container: true,
            child: TextField(
              controller: _checks[i],
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              textInputAction: i < 2 ? TextInputAction.next : TextInputAction.done,
              onSubmitted: i == 2 ? (_) => _verify() : null,
              decoration: InputDecoration(
                prefixIcon: SizedBox(
                  width: 56,
                  child: Center(
                    child: Text(
                      '${_checkPositions[i] + 1}.',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                hintText: 'Wort ${_checkPositions[i] + 1}',
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
      action: FilledButton(onPressed: _verify, child: const Text('Prüfen und speichern')),
    );
  }

  Widget _done() {
    final c = MintaColors.of(context);
    final secs = (_kdfTime!.inMilliseconds / 1000).toStringAsFixed(1).replaceAll('.', ',');
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 16),
            children: [
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(
                    milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 600,
                  ),
                  curve: Curves.elasticOut,
                  builder: (context, t, child) => Transform.scale(scale: t, child: child),
                  child: Container(
                    width: 96,
                    height: 96,
                    margin: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.navActive,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: c.mintTint, spreadRadius: 12)],
                    ),
                    child: Icon(MintaIcons.shieldCheck, size: 42, color: c.accentText),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Dein Tresor ist bereit',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 20),
              MintaCard(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: Column(
                  children: [
                    KeyValueRow(
                      'Tresor',
                      MintaScope.of(context).lock.stick?.label ?? 'Stick',
                      mono: false,
                    ),
                    const KeyValueRow('Verschlüsselung', 'XChaCha20-Poly1305', mono: false),
                    KeyValueRow('Schlüsselableitung', 'Argon2id · $secs s', mono: false),
                    KeyValueRow('Notfall-Wörter', 'geprüft', mono: false, color: c.accentText),
                    KeyValueRow('Backup-Stick', 'noch nicht', mono: false, color: c.warningText),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const _Note(
                icon: MintaIcons.lock,
                text: 'Abziehen oder App verlassen sperrt sofort.',
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
          child: FilledButton(
            style: mintButton(context, height: 56),
            onPressed: _finish,
            child: const Text('Tresor öffnen'),
          ),
        ),
      ],
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.error,
    this.visible = false,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? error;
  final bool visible;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  late bool _obscure = !widget.visible;

  @override
  Widget build(BuildContext context) => Labeled(
    label: widget.label,
    child: TextField(
      controller: widget.controller,
      obscureText: _obscure,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      keyboardType: TextInputType.visiblePassword,
      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 15),
      decoration: InputDecoration(
        hintText: widget.hint,
        errorText: widget.error,
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Anzeigen' : 'Verbergen',
          icon: Icon(_obscure ? MintaIcons.eye : MintaIcons.eyeOff, size: 20),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
    ),
  );
}

class _StrengthBar extends StatelessWidget {
  const _StrengthBar({required this.strength});

  final PasswordStrength strength;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StrengthBars(level: strength.level),
        const SizedBox(height: 7),
        Text(strength.label, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
      ],
    );
  }
}

/// Fünf Balken und die Zeile „SCHRITT 2 VON 5 · …“.
class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.label});

  final int step;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 1; i <= 5; i++) ...[
              if (i > 1) const SizedBox(width: 5),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 5,
                  decoration: BoxDecoration(
                    color: i < step || step == 5
                        ? c.mintStrong
                        : i == step
                        ? c.mint
                        : c.disabled,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        SectionCaption(label),
      ],
    );
  }
}

class _Busy extends StatelessWidget {
  const _Busy({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 56,
            child: CircularProgressIndicator(strokeWidth: 4, color: c.mintStrong),
          ),
          const SizedBox(height: 28),
          Text(title, style: text.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            body,
            style: text.bodyMedium?.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.mintTint, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: c.accentText),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(color: c.text, height: 1.4)),
          ),
        ],
      ),
    );
  }
}
