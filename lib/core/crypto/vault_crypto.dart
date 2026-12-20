import 'dart:typed_data';

import 'secret_bytes.dart';

/// Parameter für Argon2id. Werden im Header gespeichert, damit sie später
/// angehoben werden können, ohne alte Tresore unlesbar zu machen.
final class KdfParams {
  const KdfParams({required this.memoryKiB, required this.iterations, required this.parallelism});

  /// Handy: 256 MiB, t=3, p=1.
  static const mobile = KdfParams(memoryKiB: 256 * 1024, iterations: 3, parallelism: 1);

  /// Desktop: 1 GiB, t=3, p=1.
  static const desktop = KdfParams(memoryKiB: 1024 * 1024, iterations: 3, parallelism: 1);

  /// Nur für den Simulations-Modus (Debug): OWASP-Minimum 19 MiB.
  static const simulation = KdfParams(memoryKiB: 19 * 1024, iterations: 2, parallelism: 1);

  /// Nur für Tests – absichtlich schwach.
  static const insecureTestOnly = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);

  final int memoryKiB;
  final int iterations;
  final int parallelism;

  Map<String, Object> toJson() => {
    'alg': 'argon2id',
    'm': memoryKiB,
    't': iterations,
    'p': parallelism,
  };

  factory KdfParams.fromJson(Map<String, Object?> json) {
    if (json['alg'] != 'argon2id') {
      throw const FormatException('Unbekannte KDF.');
    }
    return KdfParams(
      memoryKiB: json['m']! as int,
      iterations: json['t']! as int,
      parallelism: json['p']! as int,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KdfParams &&
      other.memoryKiB == memoryKiB &&
      other.iterations == iterations &&
      other.parallelism == parallelism;

  @override
  int get hashCode => Object.hash(memoryKiB, iterations, parallelism);
}

/// Wird geworfen, wenn Entschlüsseln fehlschlägt (falscher Schlüssel,
/// veränderte Daten oder falscher Kontext/AAD). Absichtlich ohne Details.
final class DecryptionFailed implements Exception {
  const DecryptionFailed();
  @override
  String toString() => 'DecryptionFailed';
}

/// Einzige Schnittstelle zur Kryptografie. Heute in Dart umgesetzt
/// ([DartVaultCrypto]), Ziel ist ein Rust-Kern mit derselben Schnittstelle.
abstract interface class VaultCrypto {
  /// Zufallsbytes aus dem System-CSPRNG.
  Uint8List randomBytes(int length);

  /// Neuer zufälliger 256-Bit-Schlüssel.
  SecretBytes newKey();

  /// Argon2id(passwort, salt) → 256-Bit-Schlüssel.
  Future<SecretBytes> deriveFromPassword(List<int> password, Uint8List salt, KdfParams params);

  /// HKDF-SHA-512 → 256-Bit-Schlüssel.
  Future<SecretBytes> hkdf(SecretBytes input, {required List<int> salt, required List<int> info});

  /// XChaCha20-Poly1305. Ergebnis: nonce(24) ‖ ciphertext ‖ tag(16).
  Future<Uint8List> seal(SecretBytes key, List<int> plaintext, {required List<int> aad});

  /// Gegenstück zu [seal]. Wirft [DecryptionFailed].
  Future<Uint8List> open(SecretBytes key, Uint8List sealed, {required List<int> aad});
}
