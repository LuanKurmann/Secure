import 'dart:convert';
import 'dart:typed_data';

import '../crypto/vault_crypto.dart';

/// Art eines Schlüssel-Slots: jeder Slot verpackt denselben Tresor-Schlüssel.
enum SlotKind { password, recovery }

final class KeySlot {
  const KeySlot({required this.kind, required this.salt, required this.wrappedKey});

  final SlotKind kind;
  final Uint8List salt;

  /// nonce ‖ verschlüsselter Tresor-Schlüssel ‖ tag
  final Uint8List wrappedKey;

  Map<String, Object> toJson() => {
    'kind': kind.name,
    'salt': base64Encode(salt),
    'key': base64Encode(wrappedKey),
  };

  factory KeySlot.fromJson(Map<String, Object?> json) => KeySlot(
    kind: SlotKind.values.byName(json['kind']! as String),
    salt: base64Decode(json['salt']! as String),
    wrappedKey: base64Decode(json['key']! as String),
  );
}

/// `MINTA/vault.hdr` – der einzige unverschlüsselte Teil auf dem Stick.
///
/// Enthält bewusst nur, was zum Entsperren nötig ist: keine Namen,
/// keine Anzahl Einträge, keine Zeitstempel.
final class VaultHeader {
  VaultHeader({
    required this.vaultId,
    required this.kdf,
    required this.slots,
    this.formatVersion = currentFormat,
  });

  static const currentFormat = 1;
  static final magic = ascii.encode('MINTAHD1');

  final int formatVersion;
  final Uint8List vaultId;
  final KdfParams kdf;
  final List<KeySlot> slots;

  KeySlot slot(SlotKind kind) => slots.firstWhere(
    (s) => s.kind == kind,
    orElse: () => throw StateError('Slot ${kind.name} fehlt.'),
  );

  Uint8List serialize() {
    final body = utf8.encode(
      jsonEncode({
        'format': formatVersion,
        'vault': base64Encode(vaultId),
        'kdf': kdf.toJson(),
        'slots': [for (final s in slots) s.toJson()],
      }),
    );
    return Uint8List.fromList([...magic, ...body]);
  }

  factory VaultHeader.parse(Uint8List bytes) {
    if (bytes.length < magic.length || !_startsWith(bytes, magic)) {
      throw const FormatException('Kein Minta-Tresor (Kennung fehlt).');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes.sublist(magic.length)));
    } on FormatException {
      throw const FormatException('Tresor-Kopf ist beschädigt.');
    }
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Tresor-Kopf ist beschädigt.');
    }
    final format = decoded['format'];
    if (format != currentFormat) {
      throw FormatException('Unbekanntes Format: $format.');
    }
    return VaultHeader(
      formatVersion: format! as int,
      vaultId: base64Decode(decoded['vault']! as String),
      kdf: KdfParams.fromJson(decoded['kdf']! as Map<String, Object?>),
      slots: [
        for (final s in decoded['slots']! as List<Object?>)
          KeySlot.fromJson(s! as Map<String, Object?>),
      ],
    );
  }

  static bool _startsWith(Uint8List bytes, List<int> prefix) {
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }
}
