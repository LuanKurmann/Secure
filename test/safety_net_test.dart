import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/storage/stick_monitor.dart';
import 'package:minta/core/storage/stick_storage.dart';
import 'package:minta/core/vault/backup_sync.dart';
import 'package:minta/core/vault/entry.dart';
import 'package:minta/core/vault/recovery_phrase.dart';
import 'package:minta/core/vault/vault.dart';
import 'package:minta/core/vault/vault_contents.dart';
import 'package:minta/core/vault/vault_files.dart';
import 'package:minta/core/vault/vault_header.dart';
import 'package:minta/core/vault/vault_index.dart';
import 'package:minta/core/vault/vault_repository.dart';

void main() {
  final keys = VaultKeys(DartVaultCrypto());
  const origin = StickInfo(id: 'a', label: 'Haupt');
  const backup = StickInfo(id: 'b', label: 'Backup');

  VaultEntry entry(String title) {
    final now = DateTime.utc(2026, 12, 20);
    return VaultEntry(
      id: VaultContents.newId(),
      kind: EntryKind.password,
      title: title,
      username: 'demo',
      password: 'pw-$title',
      created: now,
      updated: now,
    );
  }

  group('Passwort ändern', () {
    test('altes Passwort weg, neues gilt, Notfall-Wörter bleiben', () async {
      final created = await keys.create(password: 'alt', kdf: KdfParams.insecureTestOnly);
      final next = await keys.changePassword(
        created.header,
        created.vault,
        'neu',
        kdf: KdfParams.insecureTestOnly,
      );
      final parsed = VaultHeader.parse(next.serialize());
      expect(parsed.vaultId, created.header.vaultId);

      await expectLater(keys.unlockWithPassword(parsed, 'alt'), throwsA(isA<WrongCredentials>()));
      final viaNew = await keys.unlockWithPassword(parsed, 'neu');
      expect(viaNew.vaultId, created.vault.vaultId);

      final phrase = await RecoveryPhrase.parse(created.recovery.words.join(' '));
      final viaWords = await keys.unlockWithRecovery(parsed, phrase);
      expect(viaWords.vaultId, created.vault.vaultId);
    });

    test('Daten bleiben lesbar (gleicher Tresor-Schlüssel)', () async {
      final storage = SimulatedStickStorage();
      final repo = VaultRepository(storage);
      final created = await keys.create(password: 'alt', kdf: KdfParams.insecureTestOnly);
      storage.preload(origin.id, {VaultRepository.headerPath: created.header.serialize()});
      final contents = await VaultContents.load(created.vault, repo, origin);
      await contents.upsert(entry('Bank'));

      final next = await keys.changePassword(
        created.header,
        created.vault,
        'neu',
        kdf: KdfParams.insecureTestOnly,
      );
      await repo.writeHeader(origin, next);
      final vault = await keys.unlockWithPassword(await repo.readHeader(origin), 'neu');
      final reloaded = await VaultContents.load(vault, repo, origin);
      expect(reloaded.entries.single.title, 'Bank');
    });
  });

  group('Backup-Stick', () {
    late SimulatedStickStorage storage;
    late VaultRepository repo;
    late CreatedVault created;
    late VaultContents contents;
    late BackupSync sync;
    var timedOut = false;

    setUp(() async {
      storage = SimulatedStickStorage();
      repo = VaultRepository(storage);
      created = await keys.create(password: 'pw', kdf: KdfParams.insecureTestOnly);
      storage.preload(origin.id, {VaultRepository.headerPath: created.header.serialize()});
      contents = await VaultContents.load(created.vault, repo, origin);
      await contents.upsert(entry('Eins'));
      await contents.upsert(entry('Zwei'));
      timedOut = false;
    });

    var pre = (objects: <String, Uint8List>{}, have: <String>{});
    BackupSync start({Duration window = const Duration(seconds: 60)}) => sync = BackupSync(
      originObjects: pre.objects,
      originHave: pre.have,
      origin: origin,
      originHeader: created.header.serialize(),
      vault: created.vault,
      contents: contents,
      repo: repo,
      onTimeout: () => timedOut = true,
      onExternalActivity: (_) {},
      window: window,
    );

    Future<void> until(SyncStep step) async {
      for (var i = 0; i < 200 && sync.step != step; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(sync.step, step, reason: sync.message);
    }

    tearDown(() => sync.dispose());

    test('leerer Stick bekommt eine vollständige Kopie', () async {
      storage.preload(backup.id, {});
      start();
      sync.onStick(null);
      expect(sync.step, SyncStep.insertOther);
      sync.onStick(backup);
      await until(SyncStep.done);

      final header = await repo.readHeader(backup);
      final vault = await keys.unlockWithPassword(header, 'pw');
      final copy = await VaultContents.load(vault, repo, backup);
      expect(copy.entries.map((e) => e.title), unorderedEquals(['Eins', 'Zwei']));
      expect(copy.version, contents.version);
      // Backup-Datum steht verschlüsselt auf dem Backup-Stick …
      expect(copy.meta.backupAt, isNotNull);
      expect(copy.meta.backupStick, 'Backup');
      // … und kommt auf den ersten Stick, sobald er wieder steckt.
      expect(sync.backupDoneAt, isNotNull);
      expect(contents.meta.backupAt, isNull);
      await contents.recordBackup(sync.backupDoneAt!, sync.other!.label);
      final reloaded = await VaultContents.load(created.vault, repo, origin);
      expect(reloaded.meta.backupAt, sync.backupDoneAt!.toUtc());
      expect(reloaded.entries, hasLength(2));
    });

    test('derselbe Stick wird erkannt', () async {
      start();
      sync.onStick(null);
      sync.onStick(origin);
      expect(sync.step, SyncStep.removeOrigin);
    });

    test('fremder Tresor wird nicht überschrieben', () async {
      final foreign = await keys.create(password: 'x', kdf: KdfParams.insecureTestOnly);
      final foreignHeader = foreign.header.serialize();
      storage.preload(backup.id, {VaultRepository.headerPath: foreignHeader});
      start();
      sync.onStick(null);
      sync.onStick(backup);
      await until(SyncStep.failed);
      expect(await storage.read(backup, VaultRepository.headerPath), foreignHeader);
    });

    test('ohne Freigabe → Freigabe anfragen, dann kopieren', () async {
      start();
      sync.onStick(null);
      sync.onStick(backup);
      await until(SyncStep.otherNeedsAccess);
      expect(await sync.requestOtherAccess(), AccessResult.granted);
      await until(SyncStep.done);
    });

    test('neuerer Backup-Stick: übernehmen schreibt zurück auf den Haupt-Stick', () async {
      // Backup hat einen neueren Stand mit drei Einträgen.
      final newer = [...contents.entries, entry('Drei')];
      final bytes = await VaultIndexCodec.encode(created.vault, contents.version + 5, newer);
      storage.preload(backup.id, {
        VaultRepository.headerPath: created.header.serialize(),
        VaultRepository.indexPath: bytes,
      });
      start();
      sync.onStick(null);
      sync.onStick(backup);
      await until(SyncStep.confirmDirection);
      expect(sync.theirCount, 3);

      await sync.chooseTheirs(true);
      expect(sync.step, SyncStep.reinsertOrigin);
      sync.onStick(null);
      sync.onStick(origin);
      await until(SyncStep.done);

      expect(contents.entries, hasLength(3));
      final reloaded = await VaultContents.load(created.vault, repo, origin);
      expect(reloaded.entries, hasLength(3));
      expect(reloaded.version, contents.version);
    });

    test('neuerer Backup-Stick: eigenen Stand behalten überschreibt ihn', () async {
      final bytes = await VaultIndexCodec.encode(created.vault, contents.version + 5, []);
      storage.preload(backup.id, {
        VaultRepository.headerPath: created.header.serialize(),
        VaultRepository.indexPath: bytes,
      });
      start();
      sync.onStick(null);
      sync.onStick(backup);
      await until(SyncStep.confirmDirection);
      await sync.chooseTheirs(false);
      await until(SyncStep.done);
      final copy = await VaultContents.load(created.vault, repo, backup);
      expect(copy.entries, hasLength(2));
    });

    test('Dateien werden mitkopiert, verwaiste entfernt', () async {
      final f1 = await contents.files.put('a.jpg', 'image/jpeg', Uint8List.fromList([1, 2, 3]));
      final now = DateTime.utc(2026, 12, 21);
      await contents.upsert(
        VaultEntry(
          id: VaultContents.newId(),
          kind: EntryKind.document,
          title: 'Scan',
          files: [f1],
          created: now,
          updated: now,
        ),
      );
      // Auf dem Backup liegt noch eine alte, nicht mehr benutzte Datei.
      storage.preload(backup.id, {'${VaultFiles.dir}/${'0' * 32}.bin': Uint8List(10)});
      pre = await BackupSync.readObjects(repo, origin, contents.referencedFiles);
      expect(pre.objects.keys, [f1.id]);
      start();
      sync.onStick(null);
      sync.onStick(backup);
      await until(SyncStep.done);
      expect(await storage.list(backup, VaultFiles.dir), ['${f1.id}.bin']);

      final copy = await VaultContents.load(created.vault, repo, backup);
      final doc = copy.entries.firstWhere((e) => e.kind == EntryKind.document);
      expect(await copy.files.get(doc.files.single), [1, 2, 3]);
    });

    test('neuerer Backup mit neuer Datei: kommt auf den Haupt-Stick', () async {
      // Backup-Stick: gleicher Tresor, neuere Version mit einer zusätzlichen Datei.
      storage.preload(backup.id, {VaultRepository.headerPath: created.header.serialize()});
      final onBackup = await VaultContents.load(created.vault, repo, backup);
      final f = await onBackup.files.put('neu.pdf', 'application/pdf', Uint8List.fromList([9, 9]));
      final now = DateTime.utc(2026, 12, 21);
      final entries = [
        ...contents.entries,
        VaultEntry(
          id: VaultContents.newId(),
          kind: EntryKind.file,
          title: 'PDF',
          files: [f],
          created: now,
          updated: now,
        ),
      ];
      await repo.writeIndex(
        backup,
        await VaultIndexCodec.encode(created.vault, contents.version + 3, entries),
      );
      pre = await BackupSync.readObjects(repo, origin, contents.referencedFiles);
      start();
      sync.onStick(null);
      sync.onStick(backup);
      await until(SyncStep.confirmDirection);
      await sync.chooseTheirs(true);
      await until(SyncStep.reinsertOrigin);
      sync.onStick(null);
      sync.onStick(origin);
      await until(SyncStep.done);
      expect(await contents.files.get(f), [9, 9]);
      expect(contents.entries, hasLength(3));
    });

    test('Zeitfenster abgelaufen → sperren', () async {
      start(window: const Duration(milliseconds: 10));
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(timedOut, isTrue);
    });
  });
}
