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
import 'package:minta/core/vault/vault_index.dart';
import 'package:minta/core/vault/vault_repository.dart';
import 'package:minta/features/vault/stick_care_screen.dart';

void main() {
  const stick = StickInfo(id: 's', label: 'Stick');
  final keys = VaultKeys(DartVaultCrypto());

  late SimulatedStickStorage storage;
  late VaultContents contents;

  setUp(() async {
    storage = SimulatedStickStorage();
    final repo = VaultRepository(storage);
    final created = await keys.create(password: 'pw', kdf: KdfParams.insecureTestOnly);
    storage.preload(stick.id, {VaultRepository.headerPath: created.header.serialize()});
    contents = await VaultContents.load(created.vault, repo, stick);
  });

  Future<VaultEntry> doc(String title, int pages) async {
    final refs = [
      for (var i = 0; i < pages; i++)
        await contents.files.put('Seite $i.jpg', 'image/jpeg', Uint8List.fromList([i, 1, 2, 3])),
    ];
    final now = DateTime.utc(2026);
    final e = VaultEntry(
      id: VaultContents.newId(),
      kind: EntryKind.document,
      title: title,
      files: refs,
      created: now,
      updated: now,
    );
    await contents.upsert(e);
    return e;
  }

  test('alles heil', () async {
    await doc('Brief', 3);
    final r = await contents.check();
    expect(r.ok, isTrue);
    expect(r.checked, 3);
    expect(r.junk, 0);
    expect(r.mintaBytes, greaterThan(3 * 64 * 1024));
  });

  test('fehlende, beschädigte Dateien und Reste werden gefunden und aufgeräumt', () async {
    final e = await doc('Brief', 3);
    final files = storage.filesOf(stick.id);
    // Seite 0 fehlt, Seite 1 ist verändert.
    files.remove(VaultFiles.pathOf(e.files[0].id));
    final p1 = VaultFiles.pathOf(e.files[1].id);
    files[p1] = Uint8List.fromList(files[p1]!)..[100] ^= 1;
    // Verwaiste Datei und halbfertige Datei.
    final orphan = VaultFiles.newId();
    files[VaultFiles.pathOf(orphan)] = Uint8List(10);
    files['MINTA/index.bin.tmp'] = Uint8List(10);

    final progress = <int>[];
    final r = await contents.check(onProgress: (d, _) => progress.add(d));
    expect(r.ok, isFalse);
    expect(r.missing.single.file.id, e.files[0].id);
    expect(r.damaged.single.file.id, e.files[1].id);
    expect(r.orphans, {orphan});
    expect(r.leftovers, ['MINTA/index.bin.tmp']);
    expect(progress.last, 3);

    expect(await contents.cleanUp(r), 2);
    final again = await contents.check();
    expect(again.junk, 0);
    expect(files.containsKey(p1), isTrue, reason: 'Beschädigte Dateien werden nie gelöscht');
  });

  test('Backup-Datum: JSON, fällig, Anzeige', () {
    final at = DateTime.utc(2026, 11, 1, 12);
    const empty = VaultMeta();
    expect(empty.isEmpty, isTrue);
    final m = empty.withBackup(at, 'Backup');
    final back = VaultMeta.fromJson(m.toJson());
    expect(back.backupAt, at);
    expect(back.backupStick, 'Backup');
    expect(backupLabel(empty), 'Noch kein Backup');

    final now = DateTime(2026, 12, 21, 10);
    expect(ago(DateTime(2026, 12, 21, 1), now), 'heute');
    expect(ago(DateTime(2026, 12, 20, 23), now), 'gestern');
    expect(ago(DateTime(2026, 12, 16), now), 'vor 5 Tagen');
    expect(ago(DateTime(2026, 11, 16), now), 'vor 5 Wochen');
    expect(ago(DateTime(2026, 6, 1), now), 'vor 6 Monaten');
  });

  test('Backup fällig erst mit Einträgen und nach 30 Tagen', () async {
    expect(backupDue(contents), isFalse, reason: 'leerer Tresor');
    await doc('Brief', 1);
    expect(backupDue(contents), isTrue, reason: 'noch nie');
    final now = DateTime.now();
    await contents.recordBackup(now.subtract(const Duration(days: 10)), 'B');
    expect(backupDue(contents), isFalse);
    expect(backupDue(contents, now.add(const Duration(days: 25))), isTrue);
  });

  test('Platz der Simulation', () async {
    storage.capacity = 1 << 20;
    final s = await storage.space(stick);
    expect(s!.total, 1 << 20);
    expect(s.free, lessThan(1 << 20));
  });
}
