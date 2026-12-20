import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/security/lock_controller.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/vault/vault.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final keys = VaultKeys(DartVaultCrypto());
  const stick = StickInfo(id: 's', label: 'MINTA-VAULT', hasVault: true);

  late FakeStickMonitor monitor;
  late LockController lock;

  setUp(() {
    monitor = FakeStickMonitor();
    lock = LockController(monitor);
  });

  tearDown(() => lock.dispose());

  Future<UnlockedVault> openVault() async =>
      (await keys.create(password: 'x', kdf: KdfParams.insecureTestOnly)).vault;

  test('Zustände: kein Stick → gesperrt → offen', () async {
    expect(lock.state, VaultLockState.noStick);
    monitor.insert(stick);
    await Future<void>.delayed(Duration.zero);
    expect(lock.state, VaultLockState.locked);
    lock.unlocked(await openVault());
    expect(lock.state, VaultLockState.unlocked);
  });

  test('Stick ab → sofort gesperrt und Schlüssel gelöscht', () async {
    monitor.insert(stick);
    final vault = await openVault();
    lock.unlocked(vault);

    monitor.remove();
    await Future<void>.delayed(Duration.zero);

    expect(lock.state, VaultLockState.noStick);
    expect(vault.isLocked, isTrue);
    expect(lock.lastReason, LockReason.stickRemoved);
  });

  test('App verlassen → gesperrt', () async {
    monitor.insert(stick);
    final vault = await openVault();
    lock.unlocked(vault);

    lock.didChangeAppLifecycleState(AppLifecycleState.hidden);

    expect(lock.state, VaultLockState.locked);
    expect(vault.isLocked, isTrue);
    expect(lock.lastReason, LockReason.appLeft);
  });

  test('Entsperren ohne Stick wird verworfen', () async {
    final vault = await openVault();
    lock.unlocked(vault);
    expect(lock.state, VaultLockState.noStick);
    expect(vault.isLocked, isTrue);
  });
}
