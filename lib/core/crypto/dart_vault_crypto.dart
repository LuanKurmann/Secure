import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'secret_bytes.dart';
import 'vault_crypto.dart';

/// Übergangs-Implementierung mit `package:cryptography` (reines Dart).
final class DartVaultCrypto implements VaultCrypto {
  DartVaultCrypto({Random? random}) : _random = random ?? Random.secure();

  static const nonceLength = 24;
  static const macLength = 16;
  static const keyLength = 32;

  final Random _random;
  final _aead = Xchacha20.poly1305Aead();

  @override
  Uint8List randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _random.nextInt(256);
    }
    return out;
  }

  @override
  SecretBytes newKey() => SecretBytes(randomBytes(keyLength));

  @override
  Future<SecretBytes> deriveFromPassword(
    List<int> password,
    Uint8List salt,
    KdfParams params,
  ) async {
    // Läuft in einem eigenen Isolate, damit die Oberfläche flüssig bleibt
    // (256 MiB Argon2id dauern auf dem Handy mehrere Sekunden).
    final pw = Uint8List.fromList(password);
    final m = params.memoryKiB, t = params.iterations, p = params.parallelism;
    final out = await Isolate.run(() async {
      final kdf = Argon2id(parallelism: p, memory: m, iterations: t, hashLength: keyLength);
      final key = await kdf.deriveKey(secretKey: SecretKey(pw), nonce: salt);
      return Uint8List.fromList(await key.extractBytes());
    });
    pw.fillRange(0, pw.length, 0);
    return SecretBytes(out);
  }

  @override
  Future<SecretBytes> hkdf(
    SecretBytes input, {
    required List<int> salt,
    required List<int> info,
  }) async {
    final kdf = Hkdf(hmac: Hmac.sha512(), outputLength: keyLength);
    final key = await kdf.deriveKey(
      secretKey: SecretKey(input.unsafeBytes),
      nonce: salt,
      info: info,
    );
    return SecretBytes.copy(await key.extractBytes());
  }

  @override
  Future<Uint8List> seal(SecretBytes key, List<int> plaintext, {required List<int> aad}) async {
    final box = await _aead.encrypt(
      plaintext,
      secretKey: SecretKey(key.unsafeBytes),
      nonce: randomBytes(nonceLength),
      aad: aad,
    );
    return Uint8List.fromList(box.concatenation());
  }

  @override
  Future<Uint8List> open(SecretBytes key, Uint8List sealed, {required List<int> aad}) async {
    if (sealed.length < nonceLength + macLength) throw const DecryptionFailed();
    try {
      final box = SecretBox.fromConcatenation(
        sealed,
        nonceLength: nonceLength,
        macLength: macLength,
        copy: true,
      );
      final clear = await _aead.decrypt(box, secretKey: SecretKey(key.unsafeBytes), aad: aad);
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const DecryptionFailed();
    }
  }
}
