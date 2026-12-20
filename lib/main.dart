import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/crypto/dart_vault_crypto.dart';
import 'core/storage/stick_monitor.dart';
import 'core/storage/vault_source.dart';
import 'core/vault/vault.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Bis die Android-Anbindung steht (M1), gibt es nur die Simulation –
  // und die nur in Debug-Builds.
  if (!kDebugMode) {
    throw UnsupportedError('Release-Builds brauchen die echte Stick-Anbindung (M1).');
  }

  final keys = VaultKeys(DartVaultCrypto());
  runApp(
    MintaApp(
      services: MintaServices(
        monitor: FakeStickMonitor(),
        source: SimulatedVaultSource(keys),
        keys: keys,
      ),
    ),
  );
}
