import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../setup/password_strength.dart';
import 'entry_form_screen.dart';
import 'widgets.dart';

/// Detail eines Eintrags. Liest live aus dem Tresor, damit Bearbeiten
/// sofort sichtbar ist.
class EntryDetailScreen extends StatefulWidget {
  const EntryDetailScreen({super.key, required this.id});

  final String id;

  @override
  State<EntryDetailScreen> createState() => _EntryDetailScreenState();
}

class _EntryDetailScreenState extends State<EntryDetailScreen> {
  bool _revealed = false;

  Future<void> _copy(String label, String value) async {
    await MintaScope.of(context).clipboard.copySecret(value);
    if (mounted) showToast(context, '$label kopiert · wird in 30 s gelöscht');
  }

  Future<void> _delete(VaultEntry entry) async {
    final c = MintaColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Eintrag löschen?'),
        content: Text('„${entry.title}“ wird vom Stick entfernt.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: c.dangerText),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final contents = MintaScope.of(context).lock.contents;
    try {
      await contents?.delete(entry.id);
      if (!mounted) return;
      showToast(context, 'Gelöscht');
      Navigator.pop(context);
    } on Object catch (e) {
      if (mounted) showToast(context, 'Löschen fehlgeschlagen: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: contents,
      builder: (context, _) {
        final entry = contents.byId(widget.id);
        if (entry == null) return const Scaffold();
        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: 'Bearbeiten',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => EntryFormScreen(kind: entry.kind, existing: entry),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Löschen',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => _delete(entry),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              Row(
                children: [
                  Hero(
                    tag: 'avatar-${entry.id}',
                    child: EntryAvatar(entry: entry, size: 56),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(entry.title, style: Theme.of(context).textTheme.headlineSmall),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (entry.kind == EntryKind.password) ..._password(entry) else ..._note(entry),
              const SizedBox(height: 16),
              Text(
                'Geändert ${_date(entry.updated)} · erstellt ${_date(entry.created)}',
                style: TextStyle(color: MintaColors.of(context).textMuted, fontSize: 12),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _password(VaultEntry e) {
    final c = MintaColors.of(context);
    final strength = PasswordStrength.of(e.password);
    return [
      _Card(
        children: [
          if (e.username.isNotEmpty)
            _Row(
              label: 'Benutzer',
              value: e.username,
              trailing: _CopyButton(onPressed: () => _copy('Benutzername', e.username)),
            ),
          if (e.password.isNotEmpty)
            _Row(
              label: 'Passwort',
              value: _revealed ? e.password : '•' * 12,
              mono: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: _revealed ? 'Verbergen' : 'Anzeigen',
                    icon: Icon(_revealed ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                    onPressed: () => setState(() => _revealed = !_revealed),
                  ),
                  _CopyButton(onPressed: () => _copy('Passwort', e.password)),
                ],
              ),
            ),
          if (e.url.isNotEmpty) _Row(label: 'Webseite', value: e.url),
        ],
      ),
      if (e.password.isNotEmpty) ...[
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              strength.level >= 3 ? Icons.verified_rounded : Icons.warning_amber_rounded,
              size: 18,
              color: strength.level >= 3 ? c.mintStrong : c.warningText,
            ),
            const SizedBox(width: 8),
            Text(strength.label, style: TextStyle(color: c.textMuted, fontSize: 13)),
          ],
        ),
      ],
      if (e.notes.isNotEmpty) ...[
        const SizedBox(height: 16),
        _Card(
          children: [_Row(label: 'Notiz', value: e.notes)],
        ),
      ],
    ];
  }

  List<Widget> _note(VaultEntry e) => [
    _Card(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(e.notes, style: const TextStyle(fontSize: 16, height: 1.5)),
        ),
      ],
    ),
    const SizedBox(height: 8),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _copy('Notiz', e.notes),
        icon: const Icon(Icons.copy_rounded, size: 18),
        label: const Text('Kopieren'),
      ),
    ),
  ];

  static String _date(DateTime d) {
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.day)}.${two(l.month)}.${l.year}, ${two(l.hour)}:${two(l.minute)}';
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) Divider(height: 1, color: c.divider),
            child,
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.trailing, this.mono = false});

  final String label;
  final String value;
  final Widget? trailing;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: c.textMuted, fontSize: 12)),
                const SizedBox(height: 2),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    value,
                    key: ValueKey(value),
                    style: TextStyle(
                      fontSize: 16,
                      fontFamily: mono ? 'JetBrainsMono' : null,
                      fontWeight: mono ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _CopyButton extends StatelessWidget {
  const _CopyButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      IconButton(tooltip: 'Kopieren', icon: const Icon(Icons.copy_rounded), onPressed: onPressed);
}
