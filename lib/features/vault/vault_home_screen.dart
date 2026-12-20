import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../theme/minta_colors.dart';

class _Category {
  const _Category(this.label, this.icon);
  final String label;
  final IconData icon;
}

const _categories = [
  _Category('Passwörter', Icons.key_rounded),
  _Category('Notizen', Icons.sticky_note_2_rounded),
  _Category('Karten & Ausweise', Icons.credit_card_rounded),
  _Category('Dokumente', Icons.description_rounded),
  _Category('Dateien', Icons.folder_rounded),
  _Category('2FA', Icons.timer_rounded),
];

/// Startseite des offenen Tresors: Status + Kategorien.
/// Inhalte folgen mit dem Tresor-Kern (M2).
class VaultHomeScreen extends StatelessWidget {
  const VaultHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final text = Theme.of(context).textTheme;
    final lock = MintaScope.of(context).lock;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 16, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Text('Tresor', style: text.headlineMedium),
                    const Spacer(),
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
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              sliver: SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: c.inverse,
                    borderRadius: BorderRadius.circular(22),
                  ),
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
                              style: TextStyle(
                                color: c.onInverse,
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Entsperrt · sperrt beim Abziehen',
                              style: TextStyle(
                                color: c.onInverse.withValues(alpha: 0.7),
                                fontSize: 13,
                              ),
                            ),
                            if (lock.lastKdfDuration case final d?)
                              Text(
                                'Argon2id: ${(d.inMilliseconds / 1000).toStringAsFixed(1)} s',
                                style: TextStyle(
                                  color: c.onInverse.withValues(alpha: 0.7),
                                  fontSize: 13,
                                  fontFamily: 'JetBrainsMono',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              sliver: SliverGrid.count(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.25,
                children: [
                  for (final (i, cat) in _categories.indexed)
                    _AppearIn(
                      index: i,
                      child: _Tile(category: cat),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.category});

  final _Category category;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {},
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
              Text('0 Einträge', style: TextStyle(color: c.textMuted, fontSize: 13)),
            ],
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
