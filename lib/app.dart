import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/autofill/autofill_port.dart';
import 'core/crypto/vault_crypto.dart';
import 'core/files/file_port.dart';
import 'core/ocr/ocr_port.dart';
import 'core/security/clipboard_guard.dart';
import 'core/security/lock_controller.dart';
import 'core/storage/stick_monitor.dart';
import 'core/storage/stick_storage.dart';
import 'core/vault/vault.dart';
import 'core/vault/vault_repository.dart';
import 'features/autofill/autofill_picker_screen.dart';
import 'features/autofill/autofill_save_screen.dart';
import 'features/connect/connect_screen.dart';
import 'features/setup/setup_screen.dart';
import 'features/sync/sync_screen.dart';
import 'features/unlock/unlock_screen.dart';
import 'features/vault/vault_shell.dart';
import 'theme/minta_theme.dart';

/// Alles, was die Bildschirme brauchen. Bewusst ohne DI-Paket.
final class MintaServices {
  MintaServices({
    required this.monitor,
    required StickStorage storage,
    required this.keys,
    this.kdf = KdfParams.mobile,
    this.simulation,
    ClipboardGuard? clipboard,
    FilePort? files,
    AutofillPort? autofill,
    OcrPort? ocr,
    this.autofillRequest,
  }) : lock = LockController(monitor, VaultRepository(storage)),
       clipboard = clipboard ?? ClipboardGuard(),
       files = files ?? FakeFilePort(),
       autofill = autofill ?? FakeAutofillPort(),
       ocr = ocr ?? FakeOcrPort();

  final StickMonitor monitor;
  final VaultKeys keys;
  final LockController lock;
  final ClipboardGuard clipboard;

  /// Datei-Import/-Export über die System-Dateiauswahl.
  final FilePort files;

  /// Autofill-Dienst (Status, Ausfüllen).
  final AutofillPort autofill;

  /// Texterkennung für gescannte Seiten (auf dem Gerät).
  final OcrPort ocr;

  /// Gesetzt, wenn Minta als Autofill-Dialog für eine andere App läuft.
  final AutofillRequest? autofillRequest;

  /// Argon2id-Stärke für neue Tresore.
  final KdfParams kdf;

  /// Nur gesetzt, wenn der Stick simuliert wird (Debug/Tests).
  final SimulatedStickStorage? simulation;

  VaultRepository get repository => lock.repository;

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
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: mintaSystemBars(Theme.of(context).brightness),
          child: switch (services.autofillRequest) {
            null => child!,
            final request => AutofillFrame(request: request, child: child!),
          },
        ),
      ),
    );
  }
}

/// Wechselt je nach Sperrzustand den Bildschirm – mit sanfter Überblendung.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final services = MintaScope.of(context);
    final lock = services.lock;
    final autofill = services.autofillRequest;
    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) {
        final child = switch (lock.state) {
          VaultLockState.noStick ||
          VaultLockState.checking ||
          VaultLockState.needsAccess => const ConnectScreen(key: ValueKey('connect')),
          VaultLockState.needsSetup => SetupScreen(key: ValueKey('setup-${lock.stick?.id}')),
          VaultLockState.locked => UnlockScreen(key: ValueKey('unlock-${lock.stick?.id}')),
          VaultLockState.unlocked when autofill != null && autofill.isSave => AutofillSaveScreen(
            key: const ValueKey('autofill-save'),
            request: autofill,
          ),
          VaultLockState.unlocked when autofill != null => AutofillPickerScreen(
            key: const ValueKey('autofill'),
            request: autofill,
          ),
          VaultLockState.unlocked => const VaultShell(key: ValueKey('vault')),
          VaultLockState.syncing => const SyncScreen(key: ValueKey('sync')),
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
