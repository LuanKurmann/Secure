import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import 'kinds.dart';
import 'widgets.dart';

/// Alle Einträge einer Art, mit Suche.
class EntryListScreen extends StatefulWidget {
  const EntryListScreen({super.key, required this.category});

  final EntryCategory category;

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
    final cat = widget.category;
    return Scaffold(
      appBar: AppBar(title: Text(cat.label)),
      floatingActionButton: FloatingActionButton(
        tooltip: cat.kinds.length == 1 ? cat.kinds.first.newTitle : 'Neu',
        onPressed: () => cat.kinds.length == 1
            ? openNewEntry(context, cat.kinds.first)
            : showAddSheet(context, kinds: cat.kinds),
        child: const Icon(Icons.add_rounded),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([contents, _search]),
        builder: (context, _) {
          final all = contents.entries.where(cat.contains).toList()
            ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
          final shown = all.where((e) => e.matches(_search.text)).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              if (all.isNotEmpty) ...[SearchField(controller: _search), const SizedBox(height: 8)],
              if (all.isEmpty)
                EmptyState(
                  icon: cat.icon,
                  title: cat.emptyTitle,
                  body: cat.includeOtp
                      ? 'Tippe auf +, um einen QR-Code zu scannen. 2FA kannst du auch direkt '
                            'bei einem Passwort hinzufügen.'
                      : 'Tippe auf +, um den ersten Eintrag anzulegen.',
                )
              else if (shown.isEmpty)
                const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Nichts gefunden',
                  body:
                      'Gesucht wird in Titel, Benutzer, Webseite, Namen und Notiz – '
                      'nie in Passwörtern oder Nummern.',
                )
              else
                for (final e in shown)
                  EntryTile(entry: e, showOtp: cat.includeOtp, onTap: () => openEntry(context, e)),
            ],
          );
        },
      ),
    );
  }
}
