import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/autofill/autofill_port.dart';
import '../../core/vault/vault.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import '../../widgets/new_password_form.dart';
import 'import_screen.dart';
import 'stick_care_screen.dart';
import 'vault_nav.dart';
import 'widgets.dart';

/// Sicherheit: Backup-Stick, Master-Passwort, Technik.
class SecurityScreen extends StatelessWidget {
  const SecurityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = MintaScope.of(context);
    final lock = services.lock;
    final kdf = services.kdf;
    final contents = lock.contents;
    if (contents == null) return const SizedBox.shrink();
    void open(Widget page, {bool full = false}) => Navigator.push<void>(
      full ? VaultNav.fullContext(context) : context,
      MaterialPageRoute(builder: (_) => page),
    );
    return VaultPage(
      title: 'Sicherheit',
      child: ListenableBuilder(
        listenable: contents,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            _Section(
              icon: MintaIcons.stick,
              title: 'Backup-Stick',
              body:
                  '${backupLabel(contents.meta)}. Ein leerer Stick wird zur Kopie; du hast '
                  '60 s pro Stick-Wechsel.',
              child: FilledButton(
                style: cardButton,
                onPressed: lock.startSync,
                child: const Text('Jetzt abgleichen'),
              ),
            ),
            const SizedBox(height: 14),
            _Section(
              icon: MintaIcons.health,
              title: 'Stick-Pflege',
              body: 'Platz anzeigen und alle verschlüsselten Dateien prüfen',
              child: OutlinedButton(
                style: cardButton,
                onPressed: () => open(const StickCareScreen()),
                child: const Text('Stick-Pflege öffnen'),
              ),
            ),
            const SizedBox(height: 14),
            const _AutofillSection(),
            _Section(
              icon: MintaIcons.key,
              title: 'Master-Passwort',
              body: 'Einträge bleiben gleich, die 24 Notfall-Wörter gelten weiter',
              child: OutlinedButton(
                style: cardButton,
                onPressed: () => open(const ChangePasswordScreen(), full: true),
                child: const Text('Passwort ändern'),
              ),
            ),
            const SizedBox(height: 14),
            _Section(
              icon: MintaIcons.import_,
              title: 'Importieren',
              body: 'Aus Bitwarden, 1Password, KeePass, Chrome oder Firefox',
              child: OutlinedButton(
                style: cardButton,
                onPressed: () => open(const ImportScreen(), full: true),
                child: const Text('CSV importieren'),
              ),
            ),
            const SizedBox(height: 14),
            MintaCard(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Verschlüsselung',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  const KeyValueRow('Inhalt', 'XChaCha20-Poly1305'),
                  KeyValueRow(
                    'Schlüsselableitung',
                    'Argon2id · ${kdf.memoryKiB ~/ 1024} MiB · t=${kdf.iterations}',
                  ),
                  const KeyValueRow('Notfall-Wörter', '24 · 256 Bit'),
                  if (lock.lastKdfDuration case final d?)
                    KeyValueRow(
                      'Entsperren dauerte',
                      '${(d.inMilliseconds / 1000).toStringAsFixed(1).replaceAll('.', ',')} s',
                    ),
                  KeyValueRow(
                    'Index',
                    'Version ${contents.version} · ${contents.entries.length} Einträge',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const GroupCard(
              children: [
                _Rule('Stick abziehen sperrt', 'Sofort, auf jeder Seite'),
                _Rule('App verlassen sperrt', 'Der Schlüssel wird aus dem Speicher gelöscht'),
                _Rule('Nichts auf dem Handy', 'Alle Daten liegen nur auf dem Stick'),
                _Rule('Kein Internet', 'Minta hat keine Netzwerk-Berechtigung'),
                _Rule('Zwischenablage', 'Wird nach 30 s geleert'),
                _Rule('Keine Screenshots', 'Android sperrt Bildschirmfotos von Minta'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Feste Regel, die sich nicht abschalten lässt.
class _Rule extends StatelessWidget {
  const _Rule(this.label, this.detail);

  final String label;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      child: Row(
        children: [
          Icon(MintaIcons.check, size: 18, color: c.accentText),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(detail, style: TextStyle(color: c.textMuted, fontSize: 12)),
              ],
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
    // Der Reiter bleibt im Hintergrund bestehen: bei jedem Zeigen neu nachsehen.
    if (TickerMode.valuesOf(context).enabled) _refresh();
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _Section(
        icon: MintaIcons.password,
        title: on ? 'Autofill ist aktiv' : 'Autofill',
        body: on
            ? 'Zum Ausfüllen braucht es jedes Mal Stick und Master-Passwort'
            : 'Logins in Apps und Browser ausfüllen – jedes Mal mit Stick und Master-Passwort. '
                  'Beim Öffnen der Android-Einstellung sperrt Minta.',
        child: on
            ? OutlinedButton(
                style: cardButton,
                onPressed: _enable,
                child: const Text('Einstellung öffnen'),
              )
            : FilledButton(
                style: cardButton,
                onPressed: _enable,
                child: const Text('Minta als Autofill wählen'),
              ),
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
    return MintaCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBox(icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(body, style: TextStyle(color: c.textMuted, fontSize: 12.5, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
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
              Labeled(
                label: 'Aktuelles Passwort',
                child: TextField(
                  controller: _current,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  keyboardType: TextInputType.visiblePassword,
                  decoration: InputDecoration(errorText: _error),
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
