import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../theme/minta_theme.dart';
import '../../widgets/minta_ui.dart';

enum VaultTab { vault, search, otp, security }

/// Zugriff auf die Leiste unten und auf den bildschirmfüllenden Navigator
/// des offenen Tresors (Formulare, Scanner, Dialoge).
class VaultNav extends InheritedWidget {
  const VaultNav({super.key, required this.full, required this.goTo, required super.child});

  final GlobalKey<NavigatorState> full;
  final void Function(VaultTab tab) goTo;

  static VaultNav? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<VaultNav>();

  /// Kontext für Seiten, Dialoge und Sheets über der Leiste. Liegt noch im
  /// Tresor – beim Sperren verschwindet alles mit.
  static BuildContext fullContext(BuildContext context) =>
      maybeOf(context)?.full.currentContext ?? context;

  @override
  bool updateShouldNotify(VaultNav oldWidget) => false;
}

/// Seite im Tresor: Kopf mit Titel, „Sperren“ und Stick-Anzeige.
class VaultPage extends StatelessWidget {
  const VaultPage({super.key, this.title = '', required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lock = MintaScope.of(context).lock;
    final back = Navigator.canPop(context);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(back ? 8 : 20, 10, 20, 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 46),
                child: Row(
                  children: [
                    if (back)
                      IconButton(
                        tooltip: 'Zurück',
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(MintaIcons.back, size: 24),
                      ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MintaFonts.display,
                            fontWeight: FontWeight.w600,
                            fontSize: title.length > 12 ? 21 : 30,
                            height: 1.15,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SquareButton(
                      icon: MintaIcons.lock,
                      tooltip: 'Sperren',
                      size: 40,
                      outlined: true,
                      onPressed: lock.lock,
                    ),
                    const SizedBox(width: 8),
                    const _StickPill(),
                  ],
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// Zeigt, dass der Stick steckt. Abziehen kann man ihn nur von Hand.
class _StickPill extends StatelessWidget {
  const _StickPill();

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return Semantics(
      label: 'Stick steckt. Abziehen sperrt sofort.',
      excludeSemantics: true,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: c.mintStrong,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: c.mint.withValues(alpha: 0.33), spreadRadius: 3)],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Stick an',
              style: TextStyle(color: c.textSecondary, fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

/// Leiste unten mit dem Scan-Knopf in der Mitte.
class VaultBar extends StatelessWidget {
  const VaultBar({super.key, required this.current, required this.onTab, required this.onScan});

  final VaultTab current;
  final ValueChanged<VaultTab> onTab;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final inset = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border)),
      ),
      padding: EdgeInsets.fromLTRB(6, 0, 6, inset < 12 ? 12 : inset),
      child: SizedBox(
        height: 72,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _item(context, VaultTab.vault, MintaIcons.vault, 'Tresor'),
            _item(context, VaultTab.search, MintaIcons.search, 'Suche'),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: TapScale(
                  child: Tooltip(
                    message: 'Scannen',
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x5914B8A6),
                            blurRadius: 26,
                            offset: Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Material(
                        color: c.mint,
                        borderRadius: BorderRadius.circular(20),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onScan,
                          child: SizedBox.square(
                            dimension: 60,
                            child: Icon(MintaIcons.capture, size: 26, color: c.onMint),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _item(context, VaultTab.otp, MintaIcons.otp, '2FA'),
            _item(context, VaultTab.security, MintaIcons.shield, 'Sicherheit'),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, VaultTab tab, IconData icon, String label) {
    final c = MintaColors.of(context);
    final active = tab == current;
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: label,
        onTap: () => onTab(tab),
        excludeSemantics: true,
        child: TapScale(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTab(tab),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  width: 56,
                  height: 30,
                  decoration: BoxDecoration(
                    color: active ? c.navActive : c.navActive.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Icon(icon, size: 20, color: active ? c.text : c.textMuted),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                  style: TextStyle(
                    color: active ? c.text : c.textMuted,
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
