import '../crypto/vault_crypto.dart';
import '../vault/vault.dart';
import '../vault/vault_header.dart';
import 'stick_monitor.dart';

/// Liest den Tresor-Kopf vom Stick. Android-Umsetzung (SAF) folgt in M1.
abstract interface class VaultSource {
  Future<VaultHeader> readHeader(StickInfo stick);
}

/// Simulation für Debug-Builds: legt beim ersten Zugriff einen Tresor im
/// Speicher an. Passwort: [password]. Nie in Release-Builds verwenden.
final class SimulatedVaultSource implements VaultSource {
  SimulatedVaultSource(this._keys);

  static const password = 'minta-demo';

  final VaultKeys _keys;
  Future<VaultHeader>? _header;

  @override
  Future<VaultHeader> readHeader(StickInfo stick) => _header ??= _create();

  Future<VaultHeader> _create() async {
    final created = await _keys.create(password: password, kdf: KdfParams.simulation);
    created.vault.lock();
    created.recovery.wipe();
    return created.header;
  }
}
