import 'package:material_ui/material_ui.dart';

import 'vault_home_screen.dart';

/// Eigener Navigator für den offenen Tresor: Beim Sperren verschwindet er
/// samt aller Unterseiten, Dialoge und Sheets – nichts bleibt sichtbar.
class VaultShell extends StatefulWidget {
  const VaultShell({super.key});

  @override
  State<VaultShell> createState() => _VaultShellState();
}

class _VaultShellState extends State<VaultShell> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return NavigatorPopHandler(
      onPopWithResult: (_) => _navigator.currentState?.maybePop(),
      child: Navigator(
        key: _navigator,
        onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const VaultHomeScreen()),
      ),
    );
  }
}
