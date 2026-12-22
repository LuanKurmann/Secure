import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/autofill/autofill_port.dart';
import 'core/crypto/dart_vault_crypto.dart';
import 'core/crypto/vault_crypto.dart';
import 'core/files/file_port.dart';
import 'core/ocr/ocr_port.dart';
import 'core/storage/android_stick.dart';
import 'core/storage/stick_monitor.dart';
import 'core/storage/stick_storage.dart';
import 'core/vault/vault.dart';

void main() => _run();

/// Einstieg des Autofill-Dialogs (siehe AutofillActivity.kt).
@pragma('vm:entry-point')
Future<void> autofillMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final port = AndroidAutofillPort();
  final request = await port.request();
  if (request == null) {
    await port.cancel();
    return;
  }
  _run(autofill: port, request: request);
}

void _run({AutofillPort? autofill, AutofillRequest? request}) {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final keys = VaultKeys(DartVaultCrypto());

  final MintaServices services;
  if (Platform.isAndroid) {
    final stick = AndroidStick();
    services = MintaServices(
      monitor: stick,
      storage: stick,
      keys: keys,
      files: AndroidFilePort(),
      autofill: autofill ?? AndroidAutofillPort(),
      ocr: AndroidOcrPort(),
      autofillRequest: request,
    );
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
