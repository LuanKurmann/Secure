import 'dart:typed_data';

import '../storage/stick_monitor.dart';
import '../storage/stick_storage.dart';
import 'vault_header.dart';

/// Wo der Tresor auf dem Stick liegt.
final class VaultRepository {
  VaultRepository(this.storage);

  static const headerPath = 'MINTA/vault.hdr';
  static const indexPath = 'MINTA/index.bin';

  final StickStorage storage;

  Future<bool> hasVault(StickInfo stick) async => await storage.read(stick, headerPath) != null;

  Future<VaultHeader> readHeader(StickInfo stick) async {
    final bytes = await storage.read(stick, headerPath);
    if (bytes == null) throw const FormatException('Auf diesem Stick liegt kein Tresor.');
    return VaultHeader.parse(bytes);
  }

  Future<void> writeHeader(StickInfo stick, VaultHeader header) =>
      storage.write(stick, headerPath, header.serialize());

  /// `null` = noch keine Einträge gespeichert.
  Future<Uint8List?> readIndex(StickInfo stick) => storage.read(stick, indexPath);

  Future<void> writeIndex(StickInfo stick, Uint8List bytes) =>
      storage.write(stick, indexPath, bytes);
}
