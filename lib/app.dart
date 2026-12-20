import 'package:material_ui/material_ui.dart';

import 'core/security/lock_controller.dart';
import 'core/storage/stick_monitor.dart';
import 'core/storage/vault_source.dart';
import 'core/vault/vault.dart';
import 'features/connect/connect_screen.dart';
import 'features/unlock/unlock_screen.dart';
import 'features/vault/vault_home_screen.dart';
import 'theme/minta_theme.dart';

/// Alles, was die Bildschirme brauchen. Bewusst ohne DI-Paket.
final class MintaServices {
  MintaServices({required this.monitor, required this.source, required this.keys})
    : lock = LockController(monitor);

  final StickMonitor monitor;
  final VaultSource source;
  final VaultKeys keys;
  final LockController lock;

  void dispose() {
    lock.dispose();
    monitor.dispose();
  }
}

class MintaScope extends InheritedWidget {
  const MintaScope({super.key, required this.services, required super.child});

  final MintaServices services;

  static MintaServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MintaScope>()!.services;

  @override
  bool updateShouldNotify(MintaScope oldWidget) => services != oldWidget.services;
}

class MintaApp extends StatelessWidget {
  const MintaApp({super.key, required this.services});

  final MintaServices services;

  @override
  Widget build(BuildContext context) {
    return MintaScope(
      services: services,
      child: MaterialApp(
        title: 'Minta',
        debugShowCheckedModeBanner: false,
        theme: buildMintaTheme(Brightness.light),
        darkTheme: buildMintaTheme(Brightness.dark),
        home: const _Root(),
      ),
    );
  }
}

/// Wechselt je nach Sperrzustand den Bildschirm – mit sanfter Überblendung.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final lock = MintaScope.of(context).lock;
    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) {
        final child = switch (lock.state) {
          VaultLockState.noStick => const ConnectScreen(key: ValueKey('connect')),
          VaultLockState.locked => UnlockScreen(key: ValueKey('unlock-${lock.stick?.id}')),
          VaultLockState.unlocked => const VaultHomeScreen(key: ValueKey('vault')),
        };
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(anim), child: child),
          ),
          child: child,
        );
      },
    );
  }
}
