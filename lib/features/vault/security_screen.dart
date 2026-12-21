import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/autofill/autofill_port.dart';
import '../../core/vault/vault.dart';
import '../../theme/minta_colors.dart';
import '../../widgets/new_password_form.dart';
import 'import_screen.dart';
import 'stick_care_screen.dart';
import 'widgets.dart';

/// Sicherheit: Backup-Stick, Master-Passwort, Technik.
class SecurityScreen extends StatelessWidget {
  const SecurityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    final services = MintaScope.of(context);
    final lock = services.lock;
    final kdf = services.kdf;
    final contents = lock.contents;
    return Scaffold(
      appBar: AppBar(title: const Text('Sicherheit')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          _Section(
            icon: Icons.sync_rounded,
            title: 'Backup-Stick',
            body:
                'Gleicht diesen Tresor mit einem zweiten Stick ab. Ein leerer Stick wird zur '
                'Kopie. Du hast 60 Sekunden für jeden Stick-Wechsel.',
            child: FilledButton.icon(
              onPressed: lock.startSync,
              icon: const Icon(Icons.sync_rounded),
              label: const Text('Jetzt abgleichen'),
            ),
          ),
          const SizedBox(height: 12),
          _Section(
            icon: Icons.health_and_safety_rounded,
            title: 'Stick-Pflege',
            body: contents == null
                ? 'Platz, Backup-Stand und Prüfung aller verschlüsselten Dateien.'
                : '${backupLabel(contents.meta)}. Platz anzeigen und alle verschlüsselten '
                      'Dateien prüfen.',
            child: OutlinedButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const StickCareScreen()),
              ),
              child: const Text('Stick-Pflege öffnen'),
            ),
          ),
          const SizedBox(height: 12),
          _Section(
            icon: Icons.move_to_inbox_rounded,
            title: 'Importieren',
            body:
                'Passwörter aus Bitwarden, 1Password, KeePass, Chrome oder Firefox übernehmen '
                '(CSV-Export).',
            child: OutlinedButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const ImportScreen()),
              ),
              child: const Text('CSV importieren'),
            ),
          ),
          const SizedBox(height: 12),
          _Section(
            icon: Icons.key_rounded,
            title: 'Master-Passwort',
            body:
                'Neues Passwort festlegen. Die Einträge bleiben, wie sie sind; die 24 '
                'Notfall-Wörter gelten weiter.',
            child: OutlinedButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
              ),
              child: const Text('Passwort ändern'),
            ),
          ),
          const SizedBox(height: 12),
          const _AutofillSection(),
          const SizedBox(height: 24),
          Text('Technik', style: text.titleMedium),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(18),
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12.5, height: 1.7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Schlüssel   Argon2id · ${kdf.memoryKiB ~/ 1024} MiB · t=${kdf.iterations}'),
                  const Text('Daten       XChaCha20-Poly1305'),
                  const Text('Notfall     24 Wörter (BIP-39, 256 Bit)'),
                  if (lock.lastKdfDuration case final d?)
                    Text('Entsperren  ${(d.inMilliseconds / 1000).toStringAsFixed(1)} s'),
                  if (contents != null)
                    Text(
                      'Index       Version ${contents.version} · '
                      '${contents.entries.length} Einträge',
                    ),
                  const Text('Netzwerk    keine Berechtigung'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Autofill: Status und Weg in die Android-Einstellung.
class _AutofillSection extends StatefulWidget {
  const _AutofillSection();

  @override
  State<_AutofillSection> createState() => _AutofillSectionState();
}

class _AutofillSectionState extends State<_AutofillSection> {
  AutofillStatus? _status;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refresh();
  }

  Future<void> _refresh() async {
    final s = await MintaScope.of(context).autofill.status();
    if (mounted) setState(() => _status = s);
  }

  /// Öffnet die Android-Einstellung. Minta sperrt dabei wie bei jedem
  /// Verlassen der App – bewusst keine Ausnahme.
  Future<void> _enable() => MintaScope.of(context).autofill.enable();

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null || status == AutofillStatus.unsupported) return const SizedBox.shrink();
    final on = status == AutofillStatus.on;
    return _Section(
      icon: Icons.password_rounded,
      title: on ? 'Autofill ist aktiv' : 'Autofill',
      body: on
          ? 'Minta schlägt sich in Login-Feldern anderer Apps vor. Zum Ausfüllen braucht es '
                'jedes Mal den Stick und dein Master-Passwort.'
          : 'Logins direkt in anderen Apps und im Browser ausfüllen. Minta merkt sich dafür '
                'nichts auf dem Handy: jedes Mal Stick und Master-Passwort. Beim Öffnen der '
                'Android-Einstellung sperrt Minta.',
      child: on
          ? OutlinedButton(onPressed: _enable, child: const Text('Einstellung öffnen'))
          : FilledButton.icon(
              onPressed: _enable,
              icon: const Icon(Icons.toggle_on_rounded),
              label: const Text('Minta als Autofill wählen'),
            ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.body,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.mintTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: c.accentText, size: 22),
              ),
              const SizedBox(width: 12),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            ],
          ),
          const SizedBox(height: 10),
          Text(body, style: TextStyle(color: c.textSecondary, height: 1.45)),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// Master-Passwort ändern (aktuelles Passwort zur Bestätigung).
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current
      ..clear()
      ..dispose();
    super.dispose();
  }

  Future<void> _change(String newPassword) async {
    final services = MintaScope.of(context);
    final lock = services.lock;
    final stick = lock.stick;
    final vault = lock.vault;
    if (stick == null || vault == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final header = await services.repository.readHeader(stick);
      // Aktuelles Passwort prüfen (eigener, kurzlebiger Schlüssel).
      final check = await services.keys.unlockWithPassword(header, _current.text);
      check.lock();
      final next = await services.keys.changePassword(header, vault, newPassword);
      await services.repository.writeHeader(stick, next);
      // Gegenprobe ohne weitere Argon2id-Runde: Bytes vergleichen.
      final back = await services.repository.readHeader(stick);
      if (!listEquals(back.serialize(), next.serialize())) {
        throw StateError('Gegenprobe fehlgeschlagen – bitte erneut versuchen.');
      }
      if (!mounted) return;
      showToast(context, 'Passwort geändert. Backup-Stick abgleichen nicht vergessen.');
      Navigator.pop(context);
    } on WrongCredentials {
      if (mounted) setState(() => _error = 'Aktuelles Passwort stimmt nicht.');
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Ändern fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Passwort ändern')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          NewPasswordForm(
            busy: _busy,
            submitLabel: 'Passwort ändern',
            onSubmit: _change,
            leading: [
              TextField(
                controller: _current,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                keyboardType: TextInputType.visiblePassword,
                decoration: InputDecoration(
                  hintText: 'Aktuelles Passwort',
                  errorText: _error,
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Auf dem Backup-Stick gilt das alte Passwort, bis du ihn abgleichst.',
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
