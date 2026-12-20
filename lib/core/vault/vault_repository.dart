import '../storage/stick_monitor.dart';
import '../storage/stick_storage.dart';
import 'vault_header.dart';

/// Wo der Tresor auf dem Stick liegt.
final class VaultRepository {
  VaultRepository(this.storage);

  static const headerPath = 'MINTA/vault.hdr';

  final StickStorage storage;

  Future<bool> hasVault(StickInfo stick) async => await storage.read(stick, headerPath) != null;

  Future<VaultHeader> readHeader(StickInfo stick) async {
    final bytes = await storage.read(stick, headerPath);
    if (bytes == null) throw const FormatException('Auf diesem Stick liegt kein Tresor.');
    return VaultHeader.parse(bytes);
  }

  Future<void> writeHeader(StickInfo stick, VaultHeader header) =>
      storage.write(stick, headerPath, header.serialize());
}
