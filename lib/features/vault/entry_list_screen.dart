import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import 'card_views.dart';
import 'kinds.dart';
import 'vault_nav.dart';
import 'widgets.dart';

/// Alle Einträge einer Art, je nach Art als Liste, Karten oder Raster.
class EntryListScreen extends StatefulWidget {
  const EntryListScreen({super.key, required this.category, this.weakOnly = false});

  final EntryCategory category;

  /// Nur schwache Passwörter (Hinweis auf der Startseite).
  final bool weakOnly;

  @override
  State<EntryListScreen> createState() => _EntryListScreenState();
}

class _EntryListScreenState extends State<EntryListScreen> {
  final _search = TextEditingController();

  /// Ab so vielen Einträgen lohnt sich das Suchfeld.
  static const _searchFrom = 9;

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
    final cat = widget.category;
    final c = MintaColors.of(context);
    return VaultPage(
      title: widget.weakOnly ? 'Schwache Passwörter' : cat.label,
      child: ListenableBuilder(
        listenable: Listenable.merge([contents, _search]),
        builder: (context, _) {
          final all =
              contents.entries
                  .where((e) => cat.contains(e) && (!widget.weakOnly || isWeak(e)))
                  .toList()
                ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
          final searchable = all.length >= _searchFrom;
          final shown = searchable ? all.where((e) => e.matches(_search.text)).toList() : all;
          final hint = switch (cat.kinds.first) {
            EntryKind.document => 'Durchsuchbarer Text · einzeln verschlüsselt',
            EntryKind.file => 'Einzeln verschlüsselt auf dem Stick',
            _ => null,
          };
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hint != null && all.isNotEmpty) ...[
                        Text(hint, style: TextStyle(color: c.textMuted, fontSize: 13)),
                        const SizedBox(height: 12),
                      ],
                      if (searchable) ...[
                        SearchField(controller: _search),
                        const SizedBox(height: 14),
                      ],
                      if (all.isEmpty)
                        EmptyState(
                          icon: widget.weakOnly ? MintaIcons.shieldCheck : cat.icon,
                          title: widget.weakOnly ? 'Keine schwachen Passwörter' : cat.emptyTitle,
                          body: widget.weakOnly
                              ? 'Alle gespeicherten Passwörter sind mindestens okay.'
                              : 'Lege unten den ersten Eintrag an.',
                        )
                      else if (shown.isEmpty)
                        const EmptyState(
                          icon: MintaIcons.searchEmpty,
                          title: 'Nichts gefunden',
                          body: 'Gesucht wird nie in Passwörtern oder Nummern.',
                        ),
                    ],
                  ),
                ),
              ),
              if (shown.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: _entries(shown),
                ),
              if (!widget.weakOnly)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                  sliver: SliverToBoxAdapter(
                    child: DashedButton(
                      label: cat.addLabel,
                      icon: cat.kinds.first == EntryKind.document
                          ? MintaIcons.scan
                          : MintaIcons.plus,
                      onPressed: () => cat.kinds.length == 1
                          ? openNewEntry(context, cat.kinds.first)
                          : showAddSheet(context, kinds: cat.kinds),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _entries(List<VaultEntry> list) => switch (widget.category.kinds.first) {
    EntryKind.document || EntryKind.file => SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 166,
      ),
      itemCount: list.length,
      itemBuilder: (context, i) => Enter(
        index: i,
        child: FileTile(entry: list[i], onTap: () => openEntry(context, list[i])),
      ),
    ),
    EntryKind.card || EntryKind.identity => SliverList.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, i) => Enter(
        index: i,
        child: TapScale(
          child: GestureDetector(
            onTap: () => openEntry(context, list[i]),
            child: Semantics(button: true, child: PaymentCardView(entry: list[i], revealed: false)),
          ),
        ),
      ),
    ),
    EntryKind.note => SliverList.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) => Enter(
        index: i,
        child: NoteTile(entry: list[i], onTap: () => openEntry(context, list[i])),
      ),
    ),
    // Eine Karte um alle Zeilen; gebaut wird nur, was sichtbar ist.
    _ => DecoratedSliver(
      decoration: BoxDecoration(
        color: MintaColors.of(context).surface,
        border: Border.all(color: MintaColors.of(context).border),
        borderRadius: BorderRadius.circular(20),
      ),
      sliver: SliverList.separated(
        itemCount: list.length,
        separatorBuilder: (context, _) =>
            Divider(height: 1, thickness: 1, color: MintaColors.of(context).divider),
        itemBuilder: (context, i) => Material(
          type: MaterialType.transparency,
          child: EntryTile(entry: list[i], onTap: () => openEntry(context, list[i])),
        ),
      ),
    ),
  };
}
