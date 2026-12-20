import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/crypto/dart_vault_crypto.dart';
import 'package:minta/core/crypto/secret_bytes.dart';
import 'package:minta/core/crypto/vault_crypto.dart';

void main() {
  final crypto = DartVaultCrypto();
  final aad = utf8.encode('kontext');

  test('seal/open ergibt wieder den Klartext', () async {
    final key = crypto.newKey();
    final sealed = await crypto.seal(key, utf8.encode('geheim'), aad: aad);
    expect(sealed.length, 24 + 6 + 16);
    expect(utf8.decode(await crypto.open(key, sealed, aad: aad)), 'geheim');
  });

  test('jede Verschlüsselung nutzt eine neue Nonce', () async {
    final key = crypto.newKey();
    final a = await crypto.seal(key, [1, 2, 3], aad: aad);
    final b = await crypto.seal(key, [1, 2, 3], aad: aad);
    expect(a.sublist(0, 24), isNot(equals(b.sublist(0, 24))));
  });

  test('verändertes Byte, falscher Schlüssel oder falscher Kontext schlagen fehl', () async {
    final key = crypto.newKey();
    final sealed = await crypto.seal(key, utf8.encode('geheim'), aad: aad);

    final tampered = Uint8List.fromList(sealed)..[30] ^= 1;
    await expectLater(crypto.open(key, tampered, aad: aad), throwsA(isA<DecryptionFailed>()));
    await expectLater(
      crypto.open(crypto.newKey(), sealed, aad: aad),
      throwsA(isA<DecryptionFailed>()),
    );
    await expectLater(
      crypto.open(key, sealed, aad: utf8.encode('anders')),
      throwsA(isA<DecryptionFailed>()),
    );
    await expectLater(crypto.open(key, Uint8List(10), aad: aad), throwsA(isA<DecryptionFailed>()));
  });

  test('Argon2id ist deterministisch und hängt vom Salt ab', () async {
    final salt = Uint8List(32);
    const p = KdfParams.insecureTestOnly;
    final a = await crypto.deriveFromPassword(utf8.encode('pw'), salt, p);
    final b = await crypto.deriveFromPassword(utf8.encode('pw'), salt, p);
    final c = await crypto.deriveFromPassword(utf8.encode('pw'), Uint8List(32)..[0] = 1, p);
    expect(a.unsafeBytes, b.unsafeBytes);
    expect(a.unsafeBytes, isNot(c.unsafeBytes));
    expect(a.length, 32);
  });

  test('SecretBytes.wipe überschreibt und sperrt den Zugriff', () {
    final s = SecretBytes(Uint8List.fromList([1, 2, 3]));
    final view = s.unsafeBytes;
    s.wipe();
    expect(view, [0, 0, 0]);
    expect(s.isWiped, isTrue);
    expect(() => s.unsafeBytes, throwsStateError);
  });
}
