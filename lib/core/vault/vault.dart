import 'dart:convert';
import 'dart:typed_data';

import '../crypto/secret_bytes.dart';
import '../crypto/vault_crypto.dart';
import 'recovery_phrase.dart';
import 'vault_header.dart';

/// Falsches Master-Passwort oder falsche Notfall-Wörter.
final class WrongCredentials implements Exception {
  const WrongCredentials();
  @override
  String toString() => 'WrongCredentials';
}

/// Ergebnis der Einrichtung: Kopf für den Stick, Wörter zum Abschreiben,
/// und der bereits entsperrte Tresor.
typedef CreatedVault = ({VaultHeader header, RecoveryPhrase recovery, UnlockedVault vault});

/// Kontext-Strings (Domain Separation). Nie ändern – sonst sind alte
/// Tresore unlesbar. Neue Version = neuer String.
abstract final class _Ctx {
  static final slotPrefix = ascii.encode('minta/v1/slot/');
  static final recoveryInfo = ascii.encode('minta/v1/kek-recovery');
  static final dek = ascii.encode('minta/v1/dek');
  static final object = ascii.encode('minta/v1/object');
}

/// Einrichten und Entsperren eines Tresors.
final class VaultKeys {
  VaultKeys(this.crypto);

  final VaultCrypto crypto;

  static const _saltLength = 32;
  static const _vaultIdLength = 16;

  Future<CreatedVault> create({required String password, KdfParams kdf = KdfParams.mobile}) async {
    final vaultId = crypto.randomBytes(_vaultIdLength);
    final vmk = crypto.newKey();

    final pwSalt = crypto.randomBytes(_saltLength);
    final pwKek = await _passwordKek(password, pwSalt, kdf);
    final pwSlot = KeySlot(
      kind: SlotKind.password,
      salt: pwSalt,
      wrappedKey: await crypto.seal(
        pwKek,
        vmk.unsafeBytes,
        aad: _slotAad(SlotKind.password, vaultId),
      ),
    );
    pwKek.wipe();

    final recovery = await RecoveryPhrase.fromEntropy(
      crypto.randomBytes(RecoveryPhrase.entropyLength),
    );
    final recSalt = crypto.randomBytes(_saltLength);
    final recKek = await _recoveryKek(recovery, recSalt);
    final recSlot = KeySlot(
      kind: SlotKind.recovery,
      salt: recSalt,
      wrappedKey: await crypto.seal(
        recKek,
        vmk.unsafeBytes,
        aad: _slotAad(SlotKind.recovery, vaultId),
      ),
    );
    recKek.wipe();

    final header = VaultHeader(vaultId: vaultId, kdf: kdf, slots: [pwSlot, recSlot]);
    return (header: header, recovery: recovery, vault: UnlockedVault._(crypto, vaultId, vmk));
  }

  Future<UnlockedVault> unlockWithPassword(VaultHeader header, String password) async {
    final slot = header.slot(SlotKind.password);
    final kek = await _passwordKek(password, slot.salt, header.kdf);
    return _unwrap(header, slot, kek);
  }

  Future<UnlockedVault> unlockWithRecovery(VaultHeader header, RecoveryPhrase phrase) async {
    final slot = header.slot(SlotKind.recovery);
    final kek = await _recoveryKek(phrase, slot.salt);
    return _unwrap(header, slot, kek);
  }

  /// Neues Master-Passwort: Der Tresor-Schlüssel bleibt gleich, nur der
  /// Passwort-Slot wird mit neuem Salt neu verpackt. Einträge müssen nicht
  /// neu verschlüsselt werden; der Notfall-Slot bleibt unverändert.
  Future<VaultHeader> changePassword(
    VaultHeader header,
    UnlockedVault vault,
    String newPassword, {
    KdfParams? kdf,
  }) async {
    if (!_bytesEqual(header.vaultId, vault.vaultId)) {
      throw ArgumentError('Kopf und Tresor passen nicht zusammen.');
    }
    final params = kdf ?? header.kdf;
    final salt = crypto.randomBytes(_saltLength);
    final kek = await _passwordKek(newPassword, salt, params);
    try {
      final slot = KeySlot(
        kind: SlotKind.password,
        salt: salt,
        wrappedKey: await crypto.seal(
          kek,
          vault._vmk.unsafeBytes,
          aad: _slotAad(SlotKind.password, header.vaultId),
        ),
      );
      return VaultHeader(
        vaultId: header.vaultId,
        kdf: params,
        slots: [slot, ...header.slots.where((s) => s.kind != SlotKind.password)],
      );
    } finally {
      kek.wipe();
    }
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  Future<UnlockedVault> _unwrap(VaultHeader header, KeySlot slot, SecretBytes kek) async {
    try {
      final vmk = await crypto.open(kek, slot.wrappedKey, aad: _slotAad(slot.kind, header.vaultId));
      return UnlockedVault._(crypto, header.vaultId, SecretBytes(vmk));
    } on DecryptionFailed {
      throw const WrongCredentials();
    } finally {
      kek.wipe();
    }
  }

  Future<SecretBytes> _passwordKek(String password, Uint8List salt, KdfParams kdf) async {
    final pw = Uint8List.fromList(utf8.encode(password));
    try {
      return await crypto.deriveFromPassword(pw, salt, kdf);
    } finally {
      pw.fillRange(0, pw.length, 0);
    }
  }

  Future<SecretBytes> _recoveryKek(RecoveryPhrase phrase, Uint8List salt) {
    final input = SecretBytes.copy(phrase.entropy);
    return crypto.hkdf(input, salt: salt, info: _Ctx.recoveryInfo).whenComplete(input.wipe);
  }

  static List<int> _slotAad(SlotKind kind, Uint8List vaultId) => [
    ..._Ctx.slotPrefix,
    ...ascii.encode(kind.name),
    0,
    ...vaultId,
  ];
}

/// Entsperrter Tresor. Hält den Tresor-Schlüssel nur im Arbeitsspeicher.
final class UnlockedVault {
  UnlockedVault._(this._crypto, this.vaultId, this._vmk);

  final VaultCrypto _crypto;
  final Uint8List vaultId;
  final SecretBytes _vmk;

  bool get isLocked => _vmk.isWiped;

  /// Verschlüsselt ein Objekt mit eigenem Schlüssel (DEK).
  ///
  /// Aufbau: dekLänge(2) ‖ verpackter DEK ‖ Daten.
  /// AAD bindet an Tresor, Objekt und Version → kein Vertauschen, kein
  /// unbemerktes Zurückspielen einer alten Version.
  Future<Uint8List> sealObject(Uint8List objectId, int version, List<int> plaintext) async {
    final dek = _crypto.newKey();
    try {
      final wrapped = await _crypto.seal(
        _vmk,
        dek.unsafeBytes,
        aad: _aad(_Ctx.dek, objectId, version),
      );
      final data = await _crypto.seal(dek, plaintext, aad: _aad(_Ctx.object, objectId, version));
      return (BytesBuilder(copy: false)
            ..addByte(wrapped.length >> 8)
            ..addByte(wrapped.length & 0xff)
            ..add(wrapped)
            ..add(data))
          .takeBytes();
    } finally {
      dek.wipe();
    }
  }

  /// Gegenstück zu [sealObject]. Wirft [DecryptionFailed].
  Future<Uint8List> openObject(Uint8List objectId, int version, Uint8List sealed) async {
    if (sealed.length < 2) throw const DecryptionFailed();
    final len = (sealed[0] << 8) | sealed[1];
    if (sealed.length < 2 + len) throw const DecryptionFailed();
    final dek = SecretBytes(
      await _crypto.open(
        _vmk,
        Uint8List.sublistView(sealed, 2, 2 + len),
        aad: _aad(_Ctx.dek, objectId, version),
      ),
    );
    try {
      return await _crypto.open(
        dek,
        Uint8List.sublistView(sealed, 2 + len),
        aad: _aad(_Ctx.object, objectId, version),
      );
    } finally {
      dek.wipe();
    }
  }

  /// Sperren: Schlüssel überschreiben. Danach ist das Objekt unbrauchbar.
  void lock() => _vmk.wipe();

  List<int> _aad(List<int> ctx, Uint8List objectId, int version) {
    final v = ByteData(8)..setUint64(0, version);
    return [...ctx, 0, ...vaultId, ...objectId, ...v.buffer.asUint8List()];
  }
}
