import 'package:material_ui/material_ui.dart';

import '../../core/vault/entry.dart';
import 'otp_screen.dart';
import 'search_screen.dart';
import 'security_screen.dart';
import 'vault_home_screen.dart';
import 'vault_nav.dart';
import 'widgets.dart';

/// Rahmen des offenen Tresors mit eigenen Navigatoren: Beim Sperren
/// verschwinden alle Unterseiten, Dialoge und Sheets – nichts bleibt sichtbar.
///
/// Aussen liegt der bildschirmfüllende Navigator (Formulare, Scanner,
/// Dialoge), darin je Reiter ein eigener, damit die Leiste stehen bleibt.
class VaultShell extends StatefulWidget {
  const VaultShell({super.key});

  @override
  State<VaultShell> createState() => _VaultShellState();
}

class _VaultShellState extends State<VaultShell> {
  final _full = GlobalKey<NavigatorState>();
  final _tabKeys = {for (final t in VaultTab.values) t: GlobalKey<NavigatorState>()};
  late final _observers = {for (final t in VaultTab.values) t: _StackObserver(_stackChanged)};
  late final _fullObserver = _StackObserver(_stackChanged);
  final _heroes = {for (final t in VaultTab.values) t: MaterialApp.createMaterialHeroController()};

  final _tab = ValueNotifier(VaultTab.vault);

  /// Reiter werden erst beim ersten Öffnen gebaut.
  final _opened = {VaultTab.vault};
  bool _canExit = true;

  @override
  void dispose() {
    _tab.dispose();
    for (final h in _heroes.values) {
      h.dispose();
    }
    super.dispose();
  }

  void _stackChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final exit =
          _tab.value == VaultTab.vault &&
          !(_full.currentState?.canPop() ?? false) &&
          !(_tabKeys[_tab.value]!.currentState?.canPop() ?? false);
      if (exit != _canExit) setState(() => _canExit = exit);
    });
  }

  void _goTo(VaultTab tab) {
    // Reiter öffnen immer auf ihrer ersten Seite.
    _tabKeys[tab]!.currentState?.popUntil((r) => r.isFirst);
    if (tab != _tab.value) {
      FocusManager.instance.primaryFocus?.unfocus();
      _opened.add(tab);
      _tab.value = tab;
    }
    _stackChanged();
  }

  /// Zurück: erst Dialog/Formular, dann Unterseite, dann zum Tresor-Reiter.
  void _back() {
    final full = _full.currentState;
    final inner = _tabKeys[_tab.value]!.currentState;
    if (full != null && full.canPop()) {
      full.maybePop();
    } else if (inner != null && inner.canPop()) {
      inner.maybePop();
    } else {
      _goTo(VaultTab.vault);
    }
  }

  Widget _root(VaultTab tab) => switch (tab) {
    VaultTab.vault => const VaultHomeScreen(),
    VaultTab.search => const SearchScreen(),
    VaultTab.otp => const OtpScreen(),
    VaultTab.security => const SecurityScreen(),
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _canExit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      // Die inneren Navigatoren melden ihren Stand nicht selbst nach aussen;
      // massgebend ist nur das PopScope oben.
      child: NotificationListener<NavigationNotification>(
        onNotification: (_) => true,
        child: VaultNav(
          full: _full,
          goTo: _goTo,
          // Eigene Meldungen: Sie verschwinden beim Sperren mit und verdecken
          // nicht den Knopf „Entsperren“.
          child: ScaffoldMessenger(
            child: Navigator(
              key: _full,
              observers: [_fullObserver],
              onGenerateRoute: (_) => MaterialPageRoute<void>(builder: _frame),
            ),
          ),
        ),
      ),
    );
  }

  Widget _frame(BuildContext context) => ValueListenableBuilder(
    valueListenable: _tab,
    builder: (context, tab, _) => Scaffold(
      bottomNavigationBar: VaultBar(
        current: tab,
        onTab: _goTo,
        onScan: () {
          FocusManager.instance.primaryFocus?.unfocus();
          openNewEntry(_tabKeys[tab]!.currentContext!, EntryKind.document);
        },
      ),
      body: IndexedStack(
        index: tab.index,
        sizing: StackFit.expand,
        children: [
          for (final t in VaultTab.values)
            if (_opened.contains(t))
              TickerMode(
                enabled: t == tab,
                child: Navigator(
                  key: _tabKeys[t],
                  observers: [_observers[t]!, _heroes[t]!],
                  onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => _root(t)),
                ),
              )
            else
              const SizedBox.shrink(),
        ],
      ),
    ),
  );
}

class _StackObserver extends NavigatorObserver {
  _StackObserver(this.onChange);

  final VoidCallback onChange;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => onChange();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => onChange();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => onChange();
}
