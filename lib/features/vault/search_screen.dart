import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import 'vault_nav.dart';
import 'widgets.dart';

/// Reiter „Suche“: durchsucht alles ausser Passwörtern und Nummern.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search
      ..clear()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return const SizedBox.shrink();
    return VaultPage(
      title: 'Suche',
      child: ListenableBuilder(
        listenable: Listenable.merge([contents, _search]),
        builder: (context, _) {
          final query = _search.text.trim();
          final found = query.isEmpty
              ? const <VaultEntry>[]
              : contents.entries.where((e) => e.matches(query)).toList();
          return CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SearchField(
                        controller: _search,
                        hint: 'Alles durchsuchen – auch Text in Scans',
                        accent: true,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        query.isEmpty
                            ? 'Gesucht wird in Titel, Benutzer, Webseite, Namen, Notizen und '
                                  'Scans – nie in Passwörtern oder Nummern.'
                            : found.length == 1
                            ? '1 Treffer'
                            : '${found.length} Treffer',
                        style: TextStyle(
                          color: MintaColors.of(context).textMuted,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (query.isNotEmpty && found.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyState(
                    icon: MintaIcons.searchEmpty,
                    title: 'Nichts gefunden',
                    body: 'Versuche einen anderen Suchbegriff.',
                  ),
                )
              else if (found.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  sliver: SliverToBoxAdapter(
                    child: Enter(
                      child: GroupCard(
                        children: [
                          for (final e in found)
                            EntryRow(entry: e, onTap: () => openEntry(context, e)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
