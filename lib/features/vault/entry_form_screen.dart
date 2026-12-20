import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/entry.dart';
import '../../core/vault/vault_contents.dart';
import '../setup/password_strength.dart';
import 'generator_sheet.dart';
import 'widgets.dart';

/// Neu anlegen oder bearbeiten (Passwort oder Notiz).
class EntryFormScreen extends StatefulWidget {
  const EntryFormScreen({super.key, required this.kind, this.existing});

  final EntryKind kind;
  final VaultEntry? existing;

  @override
  State<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends State<EntryFormScreen> {
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _user = TextEditingController(text: widget.existing?.username);
  late final _pw = TextEditingController(text: widget.existing?.password);
  late final _url = TextEditingController(text: widget.existing?.url);
  late final _notes = TextEditingController(text: widget.existing?.notes);
  bool _obscure = true;
  bool _saving = false;

  bool get _isNote => widget.kind == EntryKind.note;

  @override
  void initState() {
    super.initState();
    // Beim Bearbeiten verdeckt starten, beim Neuanlegen sichtbar tippen.
    _obscure = widget.existing != null;
  }

  @override
  void dispose() {
    for (final c in [_title, _user, _pw, _url, _notes]) {
      c
        ..clear()
        ..dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      showToast(context, 'Bitte einen Titel eingeben.', error: true);
      return;
    }
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return;
    final now = DateTime.now();
    final base =
        widget.existing ??
        VaultEntry(
          id: VaultContents.newId(),
          kind: widget.kind,
          title: '',
          created: now,
          updated: now,
        );
    final entry = base.copyWith(
      title: _title.text.trim(),
      username: _user.text.trim(),
      password: _pw.text,
      url: _url.text.trim(),
      notes: _notes.text,
      updated: now,
    );
    setState(() => _saving = true);
    try {
      await contents.upsert(entry);
      if (!mounted) return;
      showToast(context, 'Verschlüsselt gespeichert');
      Navigator.pop(context, entry.id);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, 'Speichern fehlgeschlagen: $e', error: true);
    }
  }

  Future<void> _generate() async {
    final value = await showGeneratorSheet(context);
    if (value != null) {
      setState(() {
        _pw.text = value;
        _obscure = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    final what = _isNote ? 'Notiz' : 'Passwort';
    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? (_isNote ? 'Neue Notiz' : 'Neues $what') : 'Bearbeiten'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _saving
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  )
                : TextButton(onPressed: _save, child: const Text('Speichern')),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _field(_title, 'Titel', icon: Icons.title_rounded, autofocus: isNew),
            if (!_isNote) ...[
              _field(
                _user,
                'Benutzername oder E-Mail',
                icon: Icons.person_rounded,
                keyboard: TextInputType.emailAddress,
              ),
              _passwordField(),
              _field(_url, 'Webseite', icon: Icons.link_rounded, keyboard: TextInputType.url),
            ],
            _field(
              _notes,
              _isNote ? 'Notiz' : 'Notiz (optional)',
              icon: _isNote ? null : Icons.notes_rounded,
              lines: _isNote ? 12 : 4,
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    IconData? icon,
    TextInputType? keyboard,
    int lines = 1,
    bool autofocus = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
        minLines: lines > 1 ? 3 : 1,
        maxLines: lines,
        autocorrect: lines > 1,
        enableSuggestions: lines > 1,
        enableIMEPersonalizedLearning: false,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: lines > 1,
          prefixIcon: icon == null ? null : Icon(icon),
        ),
      ),
    );
  }

  Widget _passwordField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ListenableBuilder(
        listenable: _pw,
        builder: (context, _) {
          final strength = PasswordStrength.of(_pw.text);
          return TextField(
            controller: _pw,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            keyboardType: TextInputType.visiblePassword,
            style: const TextStyle(fontFamily: 'JetBrainsMono'),
            decoration: InputDecoration(
              labelText: 'Passwort',
              helperText: _pw.text.isEmpty ? null : strength.label,
              prefixIcon: const Icon(Icons.key_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: _obscure ? 'Anzeigen' : 'Verbergen',
                    icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                  IconButton(
                    tooltip: 'Erzeugen',
                    icon: const Icon(Icons.auto_awesome_rounded),
                    onPressed: _generate,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
