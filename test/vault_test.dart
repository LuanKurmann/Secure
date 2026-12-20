import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/vault_crypto.dart';
import 'package:minta/core/vault/recovery_phrase.dart';
import 'package:minta/core/vault/vault.dart';
import 'package:minta/core/vault/vault_header.dart';

void main() {
  final keys = VaultKeys(DartVaultCrypto());

  Future<CreatedVault> create() =>
      keys.create(password: 'richtig horse battery', kdf: KdfParams.insecureTestOnly);

  test('Kopf übersteht Speichern und Lesen', () async {
    final created = await create();
    final bytes = created.header.serialize();
    expect(ascii.decode(bytes.sublist(0, 8)), 'MINTAHD1');

    final parsed = VaultHeader.parse(bytes);
    expect(parsed.vaultId, created.header.vaultId);
    expect(parsed.kdf, KdfParams.insecureTestOnly);
    expect(parsed.slots.map((s) => s.kind), [SlotKind.password, SlotKind.recovery]);
  });

  test('Kopf verrät keine Inhalte', () async {
    final created = await create();
    final json = utf8.decode(created.header.serialize().sublist(8));
    expect(json, isNot(contains('richtig')));
    // Weder die Wörter noch die Entropie dahinter dürfen im Kopf stehen.
    // (Einzelne Wörter wie „salt“ sind zufällig auch JSON-Feldnamen.)
    expect(json, isNot(contains(created.recovery.words.join(' '))));
    expect(json, isNot(contains(base64Encode(created.recovery.entropy))));
  });

  test('Entsperren mit Passwort und mit Notfall-Wörtern', () async {
    final created = await create();
    final header = VaultHeader.parse(created.header.serialize());
    final objectId = Uint8List(16)..[0] = 7;
    final sealed = await created.vault.sealObject(objectId, 1, utf8.encode('Eintrag'));

    final viaPw = await keys.unlockWithPassword(header, 'richtig horse battery');
    expect(utf8.decode(await viaPw.openObject(objectId, 1, sealed)), 'Eintrag');

    final phrase = await RecoveryPhrase.parse(created.recovery.words.join(' '));
    final viaWords = await keys.unlockWithRecovery(header, phrase);
    expect(utf8.decode(await viaWords.openObject(objectId, 1, sealed)), 'Eintrag');
  });

  test('falsches Passwort wird abgelehnt', () async {
    final created = await create();
    await expectLater(
      keys.unlockWithPassword(created.header, 'falsch'),
      throwsA(isA<WrongCredentials>()),
    );
  });

  test('Objekt ist an ID und Version gebunden', () async {
    final created = await create();
    final id = Uint8List(16);
    final sealed = await created.vault.sealObject(id, 3, [1, 2, 3]);
    await expectLater(created.vault.openObject(id, 2, sealed), throwsA(isA<DecryptionFailed>()));
    await expectLater(
      created.vault.openObject(Uint8List(16)..[0] = 1, 3, sealed),
      throwsA(isA<DecryptionFailed>()),
    );
  });

  test('nach dem Sperren ist der Schlüssel weg', () async {
    final created = await create();
    created.vault.lock();
    expect(created.vault.isLocked, isTrue);
    await expectLater(created.vault.sealObject(Uint8List(16), 1, [1]), throwsStateError);
  });

  test('fremde oder kaputte Daten werden als Kopf abgelehnt', () {
    expect(
      () => VaultHeader.parse(Uint8List.fromList(utf8.encode('hallo'))),
      throwsFormatException,
    );
    expect(
      () => VaultHeader.parse(Uint8List.fromList([...ascii.encode('MINTAHD1'), 1, 2])),
      throwsFormatException,
    );
  });
}
