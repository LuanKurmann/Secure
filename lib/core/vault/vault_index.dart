import 'dart:convert';
import 'dart:typed_data';

import 'entry.dart';
import 'vault.dart';

/// `MINTA/index.bin` – alle Einträge, verschlüsselt in einer Datei.
///
/// Aufbau: `MINTAIX1` ‖ Version (u64, BE) ‖ versiegelt(Länge u32 ‖ JSON ‖ Füllnullen).
/// Die Version steht im Klartext, ist aber über die AAD gebunden: wer sie
/// ändert, bricht die Entschlüsselung.
///
/// Grenze: Ein komplettes Zurückspielen einer älteren index.bin ist nur über
/// einen zweiten Ort erkennbar (Backup-Stick, M2).
abstract final class VaultIndexCodec {
  static final magic = ascii.encode('MINTAIX1');

  /// Objekt-ID des Index: 16 Nullbytes (Einträge bekommen Zufalls-IDs).
  static final indexObjectId = Uint8List(16);

  static const _sizeClasses = [16 << 10, 64 << 10, 256 << 10, 1 << 20];

  /// Nächste Größenklasse; darüber in ganzen MiB.
  static int paddedSize(int length) {
    for (final c in _sizeClasses) {
      if (length <= c) return c;
    }
    const mib = 1 << 20;
    return (length + mib - 1) ~/ mib * mib;
  }

  static Future<Uint8List> encode(
    UnlockedVault vault,
    int version,
    List<VaultEntry> entries, {
    VaultMeta meta = const VaultMeta(),
  }) async {
    final json = utf8.encode(
      jsonEncode({
        'format': 1,
        if (!meta.isEmpty) 'meta': meta.toJson(),
        'entries': [for (final e in entries) e.toJson()],
      }),
    );
    final padded = Uint8List(paddedSize(json.length + 4));
    ByteData.sublistView(padded).setUint32(0, json.length);
    padded.setRange(4, 4 + json.length, json);

    final sealed = await vault.sealObject(indexObjectId, version, padded);
    padded.fillRange(0, padded.length, 0);
    final out = BytesBuilder(copy: false)
      ..add(magic)
      ..add((ByteData(8)..setUint64(0, version)).buffer.asUint8List())
      ..add(sealed);
    return out.takeBytes();
  }

  /// Wirft [FormatException] bei fremden Daten, `DecryptionFailed` bei
  /// Manipulation.
  static Future<({int version, List<VaultEntry> entries, VaultMeta meta})> decode(
    UnlockedVault vault,
    Uint8List bytes,
  ) async {
    if (bytes.length < 16 || !_startsWith(bytes, magic)) {
      throw const FormatException('Index ist beschädigt.');
    }
    final version = ByteData.sublistView(bytes, 8, 16).getUint64(0);
    final padded = await vault.openObject(indexObjectId, version, Uint8List.sublistView(bytes, 16));
    try {
      final length = ByteData.sublistView(padded).getUint32(0);
      if (length + 4 > padded.length) throw const FormatException('Index ist beschädigt.');
      final json = jsonDecode(utf8.decode(Uint8List.sublistView(padded, 4, 4 + length)));
      final map = json as Map<String, Object?>;
      final list = map['entries']! as List<Object?>;
      return (
        version: version,
        entries: [for (final e in list) VaultEntry.fromJson(e! as Map<String, Object?>)],
        meta: VaultMeta.fromJson(map['meta'] as Map<String, Object?>?),
      );
    } finally {
      padded.fillRange(0, padded.length, 0);
    }
  }

  static bool _startsWith(Uint8List bytes, List<int> prefix) {
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }
}

/// Angaben zum Tresor selbst (verschlüsselt im Index).
final class VaultMeta {
  const VaultMeta({this.backupAt, this.backupStick = ''});

  /// Zeitpunkt des letzten erfolgreichen Abgleichs mit einem Backup-Stick.
  final DateTime? backupAt;

  /// Name des Backup-Sticks (wie Android ihn nennt).
  final String backupStick;

  bool get isEmpty => backupAt == null;

  VaultMeta withBackup(DateTime at, String stick) => VaultMeta(backupAt: at, backupStick: stick);

  Map<String, Object> toJson() => {
    if (backupAt case final at?) 'backupAt': at.toUtc().toIso8601String(),
    if (backupStick.isNotEmpty) 'backupStick': backupStick,
  };

  factory VaultMeta.fromJson(Map<String, Object?>? j) {
    if (j == null) return const VaultMeta();
    return VaultMeta(
      backupAt: DateTime.tryParse(j['backupAt'] as String? ?? ''),
      backupStick: j['backupStick'] as String? ?? '',
    );
  }
}
