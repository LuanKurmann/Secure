import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/security/lock_controller.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/storage/stick_storage.dart';
import 'package:minta/core/vault/vault.dart';
import 'package:minta/core/vault/vault_contents.dart';
import 'package:minta/core/vault/vault_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final keys = VaultKeys(DartVaultCrypto());
  const stick = StickInfo(id: 's', label: 'MINTA-VAULT');

  late FakeStickMonitor monitor;
  late SimulatedStickStorage storage;
  late LockController lock;

  setUp(() {
    monitor = FakeStickMonitor();
    storage = SimulatedStickStorage();
    lock = LockController(monitor, VaultRepository(storage));
  });

  tearDown(() => lock.dispose());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<UnlockedVault> vaultOnStick() async {
    final created = await keys.create(password: 'x', kdf: KdfParams.insecureTestOnly);
    storage.preload(stick.id, {VaultRepository.headerPath: created.header.serialize()});
    return created.vault;
  }

  Future<VaultContents> contentsOf(UnlockedVault v) =>
      VaultContents.load(v, VaultRepository(storage), stick);

  test('neuer Stick: erst Freigabe, dann Einrichtung', () async {
    expect(lock.state, VaultLockState.noStick);
    monitor.insert(stick);
    await settle();
    expect(lock.state, VaultLockState.needsAccess);

    expect(await lock.requestAccess(), AccessResult.granted);
    expect(lock.state, VaultLockState.needsSetup);
  });

  test('Stick mit Tresor: gesperrt → offen', () async {
    final vault = await vaultOnStick();
    monitor.insert(stick);
    await settle();
    expect(lock.state, VaultLockState.locked);
    lock.unlocked(vault, await contentsOf(vault), kdfDuration: const Duration(seconds: 2));
    expect(lock.state, VaultLockState.unlocked);
    expect(lock.lastKdfDuration, const Duration(seconds: 2));
  });

  test('Stick ab → sofort gesperrt und Schlüssel gelöscht', () async {
    final vault = await vaultOnStick();
    monitor.insert(stick);
    await settle();
    final contents = await contentsOf(vault);
    lock.unlocked(vault, contents);

    monitor.remove();
    await settle();

    expect(lock.state, VaultLockState.noStick);
    expect(vault.isLocked, isTrue);
    expect(lock.lastReason, LockReason.stickRemoved);
    expect(lock.contents, isNull);
    expect(contents.entries, isEmpty);
  });

  test('App verlassen → gesperrt', () async {
    final vault = await vaultOnStick();
    monitor.insert(stick);
    await settle();
    lock.unlocked(vault, await contentsOf(vault));

    lock.didChangeAppLifecycleState(AppLifecycleState.hidden);

    expect(lock.state, VaultLockState.locked);
    expect(vault.isLocked, isTrue);
    expect(lock.lastReason, LockReason.appLeft);
  });

  test('Entsperren ohne Stick wird verworfen', () async {
    final vault = await vaultOnStick();
    lock.unlocked(vault, await contentsOf(vault));
    expect(lock.state, VaultLockState.noStick);
    expect(vault.isLocked, isTrue);
  });
}
