import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/files/file_port.dart';
import '../../core/import/password_import.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import 'widgets.dart';

/// Passwörter aus einem anderen Manager übernehmen (CSV).
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

enum _Step { intro, preview, done }

class _ImportScreenState extends State<ImportScreen> {
  _Step _step = _Step.intro;
  PickedFile? _file;
  ImportPreview? _preview;
  bool _busy = false;
  String? _error;
  bool? _deleted;

  @override
  void dispose() {
    _wipe();
    super.dispose();
  }

  /// CSV-Inhalt aus dem Speicher überschreiben.
  void _wipe() {
    final f = _file;
    if (f != null) f.data.fillRange(0, f.data.length, 0);
  }

  Future<void> _pick() async {
    final services = MintaScope.of(context);
    final contents = services.lock.contents;
    if (contents == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await services.lock.whileExternal(services.files.pick);
      if (!mounted) return;
      if (r.files.isEmpty) {
        setState(() {
          _busy = false;
          if (r.skipped.isNotEmpty) _error = 'Die Datei ist zu gross.';
        });
        return;
      }
      _wipe();
      final f = r.files.first;
      for (final other in r.files.skip(1)) {
        other.data.fillRange(0, other.data.length, 0);
      }
      final ImportPreview preview;
      try {
        preview = previewCsvImport(f.data, existing: contents.entries, newId: VaultContents.newId);
      } finally {
        // Klartext-CSV sofort aus dem Speicher; die Einträge sind ab jetzt eigene Kopien.
        f.data.fillRange(0, f.data.length, 0);
      }
      setState(() {
        _file = f;
        _preview = preview;
        _step = _Step.preview;
        _busy = false;
      });
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Datei konnte nicht gelesen werden: $e';
        });
      }
    }
  }

  Future<void> _import() async {
    final contents = MintaScope.of(context).lock.contents;
    final p = _preview;
    if (contents == null || p == null || p.entries.isEmpty) return;
    setState(() => _busy = true);
    try {
      await contents.insertAll(p.entries);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _step = _Step.done;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, 'Speichern fehlgeschlagen: $e', error: true);
    }
  }

  Future<void> _deleteSource() async {
    final services = MintaScope.of(context);
    final f = _file;
    if (f == null) return;
    final ok = await services.files.deletePicked(f);
    if (mounted) setState(() => _deleted = ok);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Importieren')),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: switch (_step) {
          _Step.intro => _intro(),
          _Step.preview => _previewView(),
          _Step.done => _doneView(),
        },
      ),
    );
  }

  Widget _intro() {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    return ListView(
      key: const ValueKey('intro'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text('Aus einem anderen Passwort-Manager', style: text.titleLarge),
        const SizedBox(height: 12),
        Text(
          'Exportiere deine Passwörter dort als CSV-Datei und wähle sie hier aus. Erkannt '
          'werden Bitwarden, 1Password, KeePass/KeePassXC, Chrome/Google, Firefox und Edge – '
          'auch 2FA-Schlüssel, wenn der Export sie enthält.',
          style: TextStyle(color: c.textSecondary, height: 1.45),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.warningBg, borderRadius: BorderRadius.circular(16)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(MintaIcons.warning, color: c.warningText),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Die CSV-Datei ist unverschlüsselt. Lege sie nur kurz auf dem Handy ab (nicht in '
                  'einer Cloud) und lösche sie direkt nach dem Import – Minta bietet das an.',
                  style: TextStyle(color: c.warningText, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _busy ? null : _pick,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(MintaIcons.folderOpen),
          label: const Text('CSV-Datei auswählen'),
        ),
        if (_error case final e?)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(e, style: TextStyle(color: c.dangerText)),
          ),
      ],
    );
  }

  Widget _previewView() {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    final p = _preview!;
    Widget stat(String label, int n) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text('$n', style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
    return ListView(
      key: const ValueKey('preview'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text('Erkannt: ${p.format}', style: text.titleLarge),
        const SizedBox(height: 4),
        Text(_file?.name ?? '', style: TextStyle(color: c.textMuted)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              stat('Logins', p.logins),
              if (p.withOtp > 0) stat('davon mit 2FA', p.withOtp),
              if (p.notes > 0) stat('Notizen', p.notes),
              if (p.duplicates > 0) stat('Schon vorhanden (übersprungen)', p.duplicates),
              if (p.skipped > 0) stat('Leer/nicht unterstützt (übersprungen)', p.skipped),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (p.entries.isNotEmpty) ...[
          Text('Vorschau', style: text.titleMedium),
          const SizedBox(height: 4),
          for (final e in p.entries.take(5))
            IgnorePointer(
              child: EntryTile(entry: e, onTap: () {}),
            ),
          if (p.entries.length > 5)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 4),
              child: Text(
                '… und ${p.entries.length - 5} weitere',
                style: TextStyle(color: c.textMuted),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _import,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(MintaIcons.checkCircle),
            label: Text(
              p.entries.length == 1
                  ? '1 Eintrag verschlüsselt speichern'
                  : '${p.entries.length} Einträge verschlüsselt speichern',
            ),
          ),
        ] else
          Text(
            'Nichts Neues zu importieren – alles ist schon in Minta.',
            style: TextStyle(color: c.textSecondary),
          ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _wipe();
                  _file = null;
                  _preview = null;
                  _step = _Step.intro;
                }),
          child: const Text('Andere Datei wählen'),
        ),
      ],
    );
  }

  Widget _doneView() {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    final p = _preview!;
    final deleted = _deleted;
    return ListView(
      key: const ValueKey('done'),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        Icon(MintaIcons.shieldCheck, size: 56, color: c.mintStrong),
        const SizedBox(height: 12),
        Text(
          p.entries.length == 1
              ? '1 Eintrag importiert'
              : '${p.entries.length} Einträge importiert',
          style: text.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Sie liegen jetzt verschlüsselt auf dem Stick. Denk an ein Backup auf deinen zweiten Stick.',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: deleted == true ? c.mintTint : c.warningBg,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                switch (deleted) {
                  true => 'CSV-Datei „${_file?.name}“ gelöscht.',
                  false =>
                    'Minta darf die Datei an diesem Ort nicht löschen. Bitte lösche '
                        '„${_file?.name}“ selbst (Dateien-App) und leere ggf. den Papierkorb.',
                  null =>
                    'Die CSV-Datei „${_file?.name}“ liegt noch unverschlüsselt auf dem Handy. '
                        'Lösche sie jetzt. Auch im Passwort-Manager, aus dem sie stammt, '
                        'liegt evtl. noch eine Kopie im Download-Ordner.',
                },
                style: TextStyle(
                  color: deleted == true ? c.accentText : c.warningText,
                  height: 1.4,
                ),
              ),
              if (deleted == null) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _deleteSource,
                  icon: const Icon(MintaIcons.trash),
                  label: const Text('CSV-Datei jetzt löschen'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Fertig')),
      ],
    );
  }
}
