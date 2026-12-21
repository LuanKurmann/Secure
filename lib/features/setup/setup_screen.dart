import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/recovery_phrase.dart';
import '../../core/vault/vault.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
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
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                child: Row(
                  children: [
                    if (_step == _Step.password || _step == _Step.check)
                      IconButton(
                        tooltip: 'Zurück',
                        onPressed: () => _go(_step == _Step.password ? _Step.intro : _Step.words),
                        icon: const Icon(Icons.arrow_back_rounded),
                      )
                    else
                      const SizedBox(width: 48, height: 48),
                    Expanded(
                      child: _Progress(step: _step.index, of: _Step.values.length - 1),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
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
  }) {
    final text = Theme.of(context).textTheme;
    final c = MintaColors.of(context);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
            children: [
              Text(title, style: text.headlineMedium),
              const SizedBox(height: 8),
              Text(body, style: text.bodyMedium?.copyWith(height: 1.5)),
              const SizedBox(height: 24),
              ...children,
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: TextStyle(color: c.dangerText)),
              ],
            ],
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(28, 0, 28, 24), child: action),
      ],
    );
  }

  Widget _intro() {
    final lock = MintaScope.of(context).lock;
    return _page(
      title: 'Neuen Tresor einrichten',
      body:
          'Auf „${lock.stick?.label ?? 'Stick'}“ liegt noch kein Minta-Tresor. '
          'Es wird ein Ordner MINTA angelegt.',
      children: [
        const _Note(
          icon: Icons.info_outline_rounded,
          text:
              'Test-Build: Der Stick wird noch nicht formatiert. Vorhandene Dateien bleiben '
              'unverändert.',
        ),
        const SizedBox(height: 12),
        const _Note(
          icon: Icons.key_rounded,
          text:
              'Du brauchst ein Master-Passwort. Es wird nirgends gespeichert – vergessen '
              'heißt: nur die 24 Notfall-Wörter helfen noch.',
        ),
      ],
      action: FilledButton(onPressed: () => _go(_Step.password), child: const Text('Einrichten')),
    );
  }

  Widget _password() {
    return ListenableBuilder(
      listenable: Listenable.merge([_pw, _pw2]),
      builder: (context, _) {
        final strength = PasswordStrength.of(_pw.text);
        final match = _pw.text.isNotEmpty && _pw.text == _pw2.text;
        final ok = strength.acceptable && match;
        return _page(
          title: 'Master-Passwort',
          body: 'Mindestens 12 Zeichen. Am besten ein Satz aus mehreren Wörtern.',
          children: [
            _PasswordField(controller: _pw, hint: 'Master-Passwort'),
            const SizedBox(height: 12),
            _StrengthBar(strength: strength),
            const SizedBox(height: 16),
            _PasswordField(
              controller: _pw2,
              hint: 'Wiederholen',
              error: _pw2.text.isNotEmpty && !match ? 'Stimmt nicht überein.' : null,
            ),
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
      childAspectRatio: 3.6,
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
                icon: const Icon(Icons.visibility_rounded),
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
    final secs = (_kdfTime!.inMilliseconds / 1000).toStringAsFixed(1);
    return _page(
      title: 'Tresor bereit',
      body: 'Der Tresor liegt jetzt auf dem Stick. Auf diesem Handy ist nichts gespeichert.',
      children: [
        Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (context, t, child) => Transform.scale(scale: t, child: child),
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(color: c.mintTint, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded, size: 52, color: c.accentText),
            ),
          ),
        ),
        const SizedBox(height: 24),
        _Note(icon: Icons.speed_rounded, text: 'Schlüssel-Ableitung auf diesem Handy: $secs s'),
        const SizedBox(height: 12),
        const _Note(
          icon: Icons.lock_clock_rounded,
          text: 'Abziehen oder App verlassen sperrt sofort.',
        ),
      ],
      action: FilledButton(onPressed: _finish, child: const Text('Tresor öffnen')),
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({required this.controller, required this.hint, this.error});

  final TextEditingController controller;
  final String hint;
  final String? error;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    obscureText: _obscure,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    keyboardType: TextInputType.visiblePassword,
    decoration: InputDecoration(
      hintText: widget.hint,
      errorText: widget.error,
      prefixIcon: const Icon(Icons.key_rounded),
      suffixIcon: IconButton(
        tooltip: _obscure ? 'Anzeigen' : 'Verbergen',
        icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
        onPressed: () => setState(() => _obscure = !_obscure),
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
    final color = switch (strength.level) {
      0 => c.border,
      1 => c.dangerText,
      2 => c.warningText,
      _ => c.mintStrong,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: strength.level / 4),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 6,
              color: color,
              backgroundColor: c.divider,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(strength.label, style: TextStyle(color: c.textMuted, fontSize: 13)),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.of});

  final int step;
  final int of;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < of; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == step ? 22 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i <= step ? c.mintStrong : c.border,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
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
          Text(body, style: text.bodyMedium, textAlign: TextAlign.center),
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
