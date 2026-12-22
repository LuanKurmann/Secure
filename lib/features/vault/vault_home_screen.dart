import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/vault/vault_contents.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import 'entry_list_screen.dart';
import 'kinds.dart';
import 'stick_care_screen.dart';
import 'vault_nav.dart';
import 'widgets.dart';

const _categories = [
  EntryCategory.passwords,
  EntryCategory.notes,
  EntryCategory.cards,
  EntryCategory.documents,
  EntryCategory.files,
  EntryCategory.otp,
];

/// Startseite des offenen Tresors: Status, Kategorien, Hinweise, zuletzt geändert.
class VaultHomeScreen extends StatelessWidget {
  const VaultHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return const SizedBox.shrink();
    return VaultPage(
      title: 'Tresor',
      child: ListenableBuilder(
        listenable: contents,
        builder: (context, _) {
          final entries = contents.entries;
          final weak = entries.where(isWeak).length;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Enter(child: _StatusCard(contents: contents)),
                const SizedBox(height: 18),
                for (var i = 0; i < _categories.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Enter(
                    index: i + 1,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final cat in _categories.skip(i).take(2)) ...[
                            if (cat != _categories[i]) const SizedBox(width: 12),
                            Expanded(
                              child: _Tile(
                                category: cat,
                                count: entries.where(cat.contains).length,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                StickCareHint(contents: contents),
                if (weak > 0) ...[
                  const SizedBox(height: 12),
                  NoticeBar(
                    text: weak == 1
                        ? '1 schwaches Passwort · jetzt ersetzen'
                        : '$weak schwache Passwörter · jetzt ersetzen',
                    onTap: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const EntryListScreen(
                          category: EntryCategory.passwords,
                          weakOnly: true,
                        ),
                      ),
                    ),
                  ),
                ],
                if (entries.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const SectionCaption('Zuletzt geändert'),
                  const SizedBox(height: 10),
                  GroupCard(
                    children: [
                      for (final e in entries.take(5))
                        EntryRow(entry: e, muted: true, onTap: () => openEntry(context, e)),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.contents});

  final VaultContents contents;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final lock = MintaScope.of(context).lock;
    final n = contents.entries.length;
    final at = contents.meta.backupAt;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(color: c.inverse, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          IconBox(
            MintaIcons.stickCheck,
            size: 44,
            radius: 14,
            color: dark ? c.onMint : c.mint,
            background: c.mint.withValues(alpha: dark ? 0.45 : 0.14),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${lock.stick?.label ?? 'Stick'} · entsperrt',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.onInverse, fontWeight: FontWeight.w600, fontSize: 15),
                ),
                const SizedBox(height: 3),
                Text(
                  '$n ${n == 1 ? 'Eintrag' : 'Einträge'} · '
                  '${at == null ? 'noch kein Backup' : 'Backup ${ago(at)}'}',
                  style: TextStyle(color: c.onInverse.withValues(alpha: 0.7), fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SquareButton(
            icon: MintaIcons.plus,
            tooltip: 'Neu',
            radius: 14,
            color: c.onMint,
            background: c.mint,
            onPressed: () => showAddSheet(context),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.category, required this.count});

  final EntryCategory category;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return MintaCard(
      onTap: () => category.includeOtp
          ? VaultNav.maybeOf(context)?.goTo(VaultTab.otp)
          : Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => EntryListScreen(category: category)),
            ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBox(category.icon, size: 40, radius: 12),
          const SizedBox(height: 18),
          Text(
            category.label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, height: 1.25),
          ),
          const SizedBox(height: 2),
          Text(category.count(count), style: TextStyle(color: c.textMuted, fontSize: 12.5)),
        ],
      ),
    );
  }
}
