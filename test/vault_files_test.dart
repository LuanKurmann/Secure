import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/storage/stick_storage.dart';
import 'package:minta/core/vault/entry.dart';
import 'package:minta/core/vault/vault.dart';
import 'package:minta/core/vault/vault_contents.dart';
import 'package:minta/core/vault/vault_files.dart';
import 'package:minta/core/vault/vault_repository.dart';

void main() {
  final keys = VaultKeys(DartVaultCrypto());
  const stick = StickInfo(id: 's', label: 'Stick');
  late SimulatedStickStorage storage;
  late VaultRepository repo;
  late CreatedVault created;
  late VaultContents contents;

  setUp(() async {
    storage = SimulatedStickStorage();
    repo = VaultRepository(storage);
    created = await keys.create(password: 'pw', kdf: KdfParams.insecureTestOnly);
    storage.preload(stick.id, {VaultRepository.headerPath: created.header.serialize()});
    contents = await VaultContents.load(created.vault, repo, stick);
  });

  Uint8List data(int n) => Uint8List.fromList(List.generate(n, (i) => (i * 31 + 7) % 251));

  test('Datei hin und zurück, verschlüsselt und aufgefüllt', () async {
    final secret = Uint8List.fromList('Vertraulicher Vertrag 2026'.codeUnits);
    final ref = await contents.files.put('vertrag.txt', 'text/plain', secret);
    final raw = (await storage.read(stick, VaultFiles.pathOf(ref.id)))!;
    expect(String.fromCharCodes(raw), isNot(contains('Vertraulich')));
    expect(raw.length, greaterThanOrEqualTo(64 << 10), reason: 'auf 64 KiB aufgefüllt');
    expect(await contents.files.get(ref), secret);
    expect(ref.size, secret.length);
  });

  test('Größenklassen', () {
    expect(VaultFiles.paddedSize(1), 64 << 10);
    expect(VaultFiles.paddedSize((64 << 10) + 1), 128 << 10);
    expect(VaultFiles.paddedSize((1 << 20) + 1), 2 << 20);
  });

  test('vertauschte Objekte fallen auf', () async {
    final a = await contents.files.put('a', 'x/y', data(100));
    final b = await contents.files.put('b', 'x/y', data(200));
    final bytesB = (await storage.read(stick, VaultFiles.pathOf(b.id)))!;
    await storage.write(stick, VaultFiles.pathOf(a.id), bytesB);
    await expectLater(contents.files.get(a), throwsA(isA<DecryptionFailed>()));
  });

  test('Eintrag löschen oder Seite entfernen räumt Dateien auf', () async {
    final p1 = await contents.files.put('1.jpg', 'image/jpeg', data(10));
    final p2 = await contents.files.put('2.jpg', 'image/jpeg', data(20));
    final now = DateTime.utc(2026, 12, 21);
    final doc = VaultEntry(
      id: VaultContents.newId(),
      kind: EntryKind.document,
      title: 'Mietvertrag',
      files: [p1, p2],
      created: now,
      updated: now,
    );
    await contents.upsert(doc);
    expect(contents.referencedFiles, {p1.id, p2.id});

    // Neu laden: Dateien stehen im Index.
    final reloaded = await VaultContents.load(created.vault, repo, stick);
    expect(reloaded.byId(doc.id)!.files.map((f) => f.name), ['1.jpg', '2.jpg']);

    await contents.upsert(doc.copyWith(files: [p2]));
    expect(await storage.read(stick, VaultFiles.pathOf(p1.id)), isNull);
    expect(await storage.read(stick, VaultFiles.pathOf(p2.id)), isNotNull);

    await contents.delete(doc.id);
    expect(await storage.list(stick, VaultFiles.dir), isEmpty);
  });

  test('zu große Datei wird abgelehnt', () async {
    await expectLater(
      contents.files.put('gross', 'x/y', Uint8List(VaultFiles.maxSize + 1)),
      throwsStateError,
    );
  });
}
