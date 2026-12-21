import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/storage/stick_storage.dart';
import 'package:minta/core/vault/entry.dart';
import 'package:minta/core/vault/vault.dart';
import 'package:minta/core/vault/vault_contents.dart';
import 'package:minta/core/vault/vault_index.dart';
import 'package:minta/core/vault/vault_repository.dart';

void main() {
  final keys = VaultKeys(DartVaultCrypto());
  const stick = StickInfo(id: 's', label: 'Stick');
  late SimulatedStickStorage storage;
  late VaultRepository repo;
  late CreatedVault created;

  setUp(() async {
    storage = SimulatedStickStorage();
    repo = VaultRepository(storage);
    created = await keys.create(password: 'pw', kdf: KdfParams.insecureTestOnly);
    storage.preload(stick.id, {VaultRepository.headerPath: created.header.serialize()});
  });

  VaultEntry entry(String title, {String pw = 'geheim-123'}) {
    final now = DateTime.utc(2026, 12, 20);
    return VaultEntry(
      id: VaultContents.newId(),
      kind: EntryKind.password,
      title: title,
      username: 'luan',
      password: pw,
      url: 'https://www.bank.example/login',
      created: now,
      updated: now,
    );
  }

  test('leerer Stick → leere Liste; Speichern landet verschlüsselt auf dem Stick', () async {
    final contents = await VaultContents.load(created.vault, repo, stick);
    expect(contents.entries, isEmpty);

    await contents.upsert(entry('Hausbank', pw: 'SuperGeheim!42'));
    final bytes = (await repo.readIndex(stick))!;

    expect(bytes.length, greaterThanOrEqualTo(16 << 10), reason: 'auf Größenklasse aufgefüllt');
    expect(String.fromCharCodes(bytes), isNot(contains('SuperGeheim')));
    expect(String.fromCharCodes(bytes), isNot(contains('Hausbank')));
  });

  test('nach Sperren und erneutem Entsperren ist alles wieder da', () async {
    final contents = await VaultContents.load(created.vault, repo, stick);
    await contents.upsert(entry('A'));
    await contents.upsert(entry('B'));
    final a = contents.entries.last;
    await contents.upsert(a.copyWith(title: 'A2'));
    await contents.delete(contents.entries.firstWhere((e) => e.title == 'B').id);
    expect(contents.version, 4);

    final again = await keys.unlockWithPassword(created.header, 'pw');
    final reloaded = await VaultContents.load(again, repo, stick);
    expect(reloaded.entries.map((e) => e.title), ['A2']);
    expect(reloaded.entries.single.password, 'geheim-123');
    expect(reloaded.version, 4);
  });

  test('veränderte Version oder Bytes werden erkannt', () async {
    final contents = await VaultContents.load(created.vault, repo, stick);
    await contents.upsert(entry('A'));
    final bytes = (await repo.readIndex(stick))!;

    final otherVersion = Uint8List.fromList(bytes)..[15] ^= 1;
    await expectLater(
      VaultIndexCodec.decode(created.vault, otherVersion),
      throwsA(isA<DecryptionFailed>()),
    );
    final flipped = Uint8List.fromList(bytes)..[100] ^= 1;
    await expectLater(
      VaultIndexCodec.decode(created.vault, flipped),
      throwsA(isA<DecryptionFailed>()),
    );
  });

  test('fremder Tresor kann den Index nicht lesen', () async {
    final contents = await VaultContents.load(created.vault, repo, stick);
    await contents.upsert(entry('A'));
    final other = await keys.create(password: 'pw', kdf: KdfParams.insecureTestOnly);
    await expectLater(
      VaultIndexCodec.decode(other.vault, (await repo.readIndex(stick))!),
      throwsA(isA<DecryptionFailed>()),
    );
  });

  test('Schreibfehler: Änderung wird nicht übernommen', () async {
    final failing = _FailingStorage(storage);
    final contents = await VaultContents.load(created.vault, VaultRepository(failing), stick);
    failing.fail = true;
    await expectLater(contents.upsert(entry('A')), throwsA(isA<StateError>()));
    expect(contents.entries, isEmpty);
    expect(contents.version, 0);
  });

  test('nach close() sind keine Klartexte mehr erreichbar', () async {
    final contents = await VaultContents.load(created.vault, repo, stick);
    await contents.upsert(entry('A'));
    contents.close();
    expect(contents.entries, isEmpty);
    await expectLater(contents.upsert(entry('B')), throwsStateError);
  });

  test('Größenklassen', () {
    expect(VaultIndexCodec.paddedSize(10), 16 << 10);
    expect(VaultIndexCodec.paddedSize((16 << 10) + 1), 64 << 10);
    expect(VaultIndexCodec.paddedSize((1 << 20) + 1), 2 << 20);
  });

  test('Suche ignoriert das Passwort', () {
    final e = entry('Hausbank', pw: 'zebra');
    expect(e.matches('haus'), isTrue);
    expect(e.matches('bank.example'), isTrue);
    expect(e.matches('zebra'), isFalse);
    expect(e.displayHost, 'bank.example');
  });
}

final class _FailingStorage implements StickStorage {
  _FailingStorage(this.inner);
  final StickStorage inner;
  bool fail = false;

  @override
  Future<bool> hasAccess(StickInfo stick) => inner.hasAccess(stick);
  @override
  Future<AccessResult> requestAccess(StickInfo stick) => inner.requestAccess(stick);
  @override
  Future<Uint8List?> read(StickInfo stick, String path) => inner.read(stick, path);
  @override
  Future<void> write(StickInfo stick, String path, Uint8List data) =>
      fail ? Future.error(StateError('Stick voll')) : inner.write(stick, path, data);
  @override
  Future<void> delete(StickInfo stick, String path) => inner.delete(stick, path);
  @override
  Future<List<String>> list(StickInfo stick, String dir) => inner.list(stick, dir);
  @override
  Future<StickSpace?> space(StickInfo stick) => inner.space(stick);
}
