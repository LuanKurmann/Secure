import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/crypto/dart_vault_crypto.dart';
import 'core/crypto/vault_crypto.dart';
import 'core/files/file_port.dart';
import 'core/storage/android_stick.dart';
import 'core/storage/stick_monitor.dart';
import 'core/storage/stick_storage.dart';
import 'core/vault/vault.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final keys = VaultKeys(DartVaultCrypto());

  final MintaServices services;
  if (Platform.isAndroid) {
    final stick = AndroidStick();
    services = MintaServices(monitor: stick, storage: stick, keys: keys, files: AndroidFilePort());
  } else if (kDebugMode) {
    // Desktop/iOS-Anbindung fehlt noch → Simulation, nur im Debug-Build.
    final storage = SimulatedStickStorage();
    services = MintaServices(
      monitor: FakeStickMonitor(),
      storage: storage,
      keys: keys,
      kdf: KdfParams.simulation,
      simulation: storage,
    );
  } else {
    throw UnsupportedError('Diese Plattform wird noch nicht unterstützt.');
  }

  runApp(MintaApp(services: services));
}
