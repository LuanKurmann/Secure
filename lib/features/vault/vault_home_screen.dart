import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/entry.dart';
import '../../theme/minta_colors.dart';
import 'entry_list_screen.dart';
import 'kinds.dart';
import 'security_screen.dart';
import 'stick_care_screen.dart';
import 'widgets.dart';

class _Category {
  const _Category(this.label, this.icon, [this.list]);
  final String label;
  final IconData icon;

  /// `null` = kommt in einem späteren Build.
  final EntryCategory? list;
}

final _categories = [
  for (final c in [
    EntryCategory.passwords,
    EntryCategory.otp,
    EntryCategory.cards,
    EntryCategory.documents,
    EntryCategory.files,
    EntryCategory.notes,
  ])
    _Category(c.label, c.icon, c),
];

/// Startseite des offenen Tresors: Suche, Status, Kategorien, zuletzt geändert.
class VaultHomeScreen extends StatefulWidget {
  const VaultHomeScreen({super.key});

  @override
  State<VaultHomeScreen> createState() => _VaultHomeScreenState();
}

class _VaultHomeScreenState extends State<VaultHomeScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lock = MintaScope.of(context).lock;
    final contents = lock.contents;
    if (contents == null) return const SizedBox.shrink();

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        tooltip: 'Neu',
        onPressed: () => showAddSheet(context),
        child: const Icon(Icons.add_rounded),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([contents, _search]),
          builder: (context, _) {
            final query = _search.text.trim();
            final entries = contents.entries;
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Text('Tresor', style: text.headlineMedium),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Sicherheit',
                          onPressed: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(builder: (_) => const SecurityScreen()),
                          ),
                          icon: const Icon(Icons.shield_outlined),
                        ),
                        const SizedBox(width: 4),
                        IconButton.filledTonal(
                          tooltip: 'Sperren',
                          onPressed: lock.lock,
                          icon: const Icon(Icons.lock_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  sliver: SliverToBoxAdapter(
                    child: SearchField(controller: _search, hint: 'Alles durchsuchen'),
                  ),
                ),
                if (query.isNotEmpty)
                  ..._results(entries.where((e) => e.matches(query)).toList())
                else ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        children: [
                          const _StatusCard(),
                          StickCareHint(contents: contents),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                    sliver: SliverGrid.count(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.25,
                      children: [
                        for (final (i, cat) in _categories.indexed)
                          _AppearIn(
                            index: i,
                            child: _Tile(
                              category: cat,
                              count: cat.list == null
                                  ? null
                                  : entries.where(cat.list!.contains).length,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (entries.isNotEmpty) ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(28, 20, 24, 4),
                      sliver: SliverToBoxAdapter(
                        child: Text('Zuletzt geändert', style: text.titleMedium),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                      sliver: SliverList.list(
                        children: [
                          for (final e in entries.take(5))
                            EntryTile(entry: e, onTap: () => openEntry(context, e)),
                        ],
                      ),
                    ),
                  ] else
                    const SliverToBoxAdapter(child: SizedBox(height: 96)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _results(List<VaultEntry> found) => [
    if (found.isEmpty)
      const SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Nichts gefunden',
          body: 'Gesucht wird in Titel, Benutzer, Webseite und Notiz.',
        ),
      )
    else
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        sliver: SliverList.list(
          children: [
            for (final e in found) EntryTile(entry: e, onTap: () => openEntry(context, e)),
          ],
        ),
      ),
  ];
}

class _StatusCard extends StatelessWidget {
  const _StatusCard();

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final lock = MintaScope.of(context).lock;
    final sub = TextStyle(color: c.onInverse.withValues(alpha: 0.7), fontSize: 13);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: c.inverse, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          Icon(Icons.verified_user_rounded, color: c.mint, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lock.stick?.label ?? 'Stick',
                  style: TextStyle(color: c.onInverse, fontWeight: FontWeight.w600, fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text('Entsperrt · sperrt beim Abziehen', style: sub),
                if (lock.lastKdfDuration case final d?)
                  Text(
                    'Argon2id: ${(d.inMilliseconds / 1000).toStringAsFixed(1)} s',
                    style: sub.copyWith(fontFamily: 'JetBrainsMono'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.category, required this.count});

  final _Category category;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final soon = category.list == null;
    return Opacity(
      opacity: soon ? 0.55 : 1,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: soon
              ? () => showToast(context, '${category.label} kommen in einem späteren Build.')
              : () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => EntryListScreen(category: category.list!)),
                ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: c.mintTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(category.icon, color: c.accentText, size: 22),
                ),
                const Spacer(),
                Text(
                  category.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  soon ? 'Bald' : '$count ${count == 1 ? 'Eintrag' : 'Einträge'}',
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kacheln erscheinen leicht versetzt nacheinander.
class _AppearIn extends StatelessWidget {
  const _AppearIn({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 60),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 14), child: child),
      ),
      child: child,
    );
  }
}
