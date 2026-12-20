import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/entry.dart';
import 'widgets.dart';

/// Alle Einträge einer Art, mit Suche.
class EntryListScreen extends StatefulWidget {
  const EntryListScreen({super.key, required this.kind});

  final EntryKind kind;

  @override
  State<EntryListScreen> createState() => _EntryListScreenState();
}

class _EntryListScreenState extends State<EntryListScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return const SizedBox.shrink();
    final isNote = widget.kind == EntryKind.note;
    return Scaffold(
      appBar: AppBar(title: Text(isNote ? 'Notizen' : 'Passwörter')),
      floatingActionButton: FloatingActionButton(
        tooltip: isNote ? 'Neue Notiz' : 'Neues Passwort',
        onPressed: () => openNewEntry(context, widget.kind),
        child: const Icon(Icons.add_rounded),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([contents, _search]),
        builder: (context, _) {
          final all = contents.ofKind(widget.kind)
            ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
          final shown = all.where((e) => e.matches(_search.text)).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              if (all.isNotEmpty) ...[SearchField(controller: _search), const SizedBox(height: 8)],
              if (all.isEmpty)
                EmptyState(
                  icon: isNote ? Icons.sticky_note_2_rounded : Icons.key_rounded,
                  title: isNote ? 'Noch keine Notizen' : 'Noch keine Passwörter',
                  body: 'Tippe auf +, um den ersten Eintrag anzulegen.',
                )
              else if (shown.isEmpty)
                const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Nichts gefunden',
                  body: 'Gesucht wird in Titel, Benutzer, Webseite und Notiz.',
                )
              else
                for (final e in shown) EntryTile(entry: e, onTap: () => openEntry(context, e)),
            ],
          );
        },
      ),
    );
  }
}
