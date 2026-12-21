import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../storage/stick_monitor.dart';
import 'vault.dart';
import 'vault_repository.dart';

/// Verweis auf eine verschlüsselte Datei auf dem Stick (steht im Index).
final class FileRef {
  const FileRef({
    required this.id,
    required this.name,
    required this.mime,
    required this.size,
    this.text,
  });

  /// 128 Bit zufällig, hex – zugleich Dateiname `MINTA/objects/<id>.bin`.
  final String id;
  final String name;
  final String mime;

  /// Größe des Klartexts in Byte.
  final int size;

  /// Erkannter Text (OCR) einer Seite. `null` = noch nicht erkannt,
  /// leer = erkannt, aber kein Text gefunden. Liegt verschlüsselt im Index.
  final String? text;

  bool get isImage => mime.startsWith('image/');
  bool get isPdf => mime == 'application/pdf';

  FileRef withText(String? text) => FileRef(id: id, name: name, mime: mime, size: size, text: text);

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'mime': mime,
    'size': size,
    'text': ?text,
  };

  factory FileRef.fromJson(Map<String, Object?> j) => FileRef(
    id: j['id']! as String,
    name: j['name']! as String,
    mime: j['mime'] as String? ?? 'application/octet-stream',
    size: (j['size'] as num?)?.toInt() ?? 0,
    text: j['text'] as String?,
  );
}

/// Verschlüsselte Einzeldateien (Scans, Fotos, PDFs …).
///
/// Aufbau einer Objektdatei: `MINTAOB1` ‖ versiegelt(Länge u64 ‖ Daten ‖ Füllnullen).
/// Objekte sind unveränderlich: eine geänderte Datei bekommt eine neue ID.
/// Die AAD bindet jedes Objekt an Tresor und ID – vertauschte Dateien fallen auf.
final class VaultFiles {
  VaultFiles(this._vault, this._repo, this._stick);

  final UnlockedVault _vault;
  final VaultRepository _repo;
  final StickInfo _stick;

  static const dir = 'MINTA/objects';
  static final magic = ascii.encode('MINTAOB1');
  static const _version = 1;

  /// Obergrenze pro Datei (alles liegt beim Ver- und Entschlüsseln im Speicher).
  static const maxSize = 64 << 20;

  static String pathOf(String id) => '$dir/$id.bin';

  /// `abc….bin` → ID, sonst `null` (z. B. halbfertige `.tmp`-Dateien).
  static String? idOfName(String name) {
    final m = RegExp(r'^([0-9a-f]{32})\.bin$').firstMatch(name);
    return m?[1];
  }

  /// Bis 1 MiB in 64-KiB-Schritten, darüber in ganzen MiB. Verrät nur die
  /// ungefähre Größe, nicht ob es ein Foto, PDF oder Text ist.
  static int paddedSize(int length) {
    const k64 = 64 << 10;
    const mib = 1 << 20;
    if (length <= mib) return (length + k64 - 1) ~/ k64 * k64;
    return (length + mib - 1) ~/ mib * mib;
  }

  static String newId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  static Uint8List _idBytes(String id) {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) {
      throw const FormatException('Ungültige Objekt-ID.');
    }
    return Uint8List.fromList([
      for (var i = 0; i < 32; i += 2) int.parse(id.substring(i, i + 2), radix: 16),
    ]);
  }

  /// Verschlüsselt [data] und schreibt es auf den Stick.
  Future<FileRef> put(String name, String mime, Uint8List data) async {
    if (data.length > maxSize) {
      throw StateError('Datei ist zu groß (max. ${maxSize >> 20} MB).');
    }
    final id = newId();
    final padded = Uint8List(paddedSize(data.length + 8));
    ByteData.sublistView(padded).setUint64(0, data.length);
    padded.setRange(8, 8 + data.length, data);
    final sealed = await _vault.sealObject(_idBytes(id), _version, padded);
    padded.fillRange(0, padded.length, 0);
    await _repo.storage.write(
      _stick,
      pathOf(id),
      (BytesBuilder(copy: false)
            ..add(magic)
            ..add(sealed))
          .takeBytes(),
    );
    return FileRef(id: id, name: name, mime: mime, size: data.length);
  }

  /// Liest und entschlüsselt. Wirft [StateError], wenn die Datei fehlt.
  Future<Uint8List> get(FileRef ref) async {
    final bytes = await _repo.storage.read(_stick, pathOf(ref.id));
    if (bytes == null) throw StateError('Datei „${ref.name}“ fehlt auf dem Stick.');
    return open(_vault, ref.id, bytes);
  }

  /// Entschlüsseln ohne Stick-Zugriff (z. B. beim Abgleich).
  static Future<Uint8List> open(UnlockedVault vault, String id, Uint8List bytes) async {
    if (bytes.length < 8 || !_startsWith(bytes, magic)) {
      throw const FormatException('Datei ist beschädigt.');
    }
    final padded = await vault.openObject(_idBytes(id), _version, Uint8List.sublistView(bytes, 8));
    final length = ByteData.sublistView(padded).getUint64(0);
    if (length + 8 > padded.length) throw const FormatException('Datei ist beschädigt.');
    final out = Uint8List.fromList(Uint8List.sublistView(padded, 8, 8 + length));
    padded.fillRange(0, padded.length, 0);
    return out;
  }

  /// Löscht Objekte; Fehler einzelner Dateien werden ignoriert (verwaiste
  /// Objekte stören nicht und werden beim Abgleich aufgeräumt).
  Future<void> remove(Iterable<String> ids) async {
    for (final id in ids) {
      try {
        await _repo.storage.delete(_stick, pathOf(id));
      } on Object {
        // bewusst ignoriert
      }
    }
  }

  static bool _startsWith(Uint8List b, List<int> m) {
    for (var i = 0; i < m.length; i++) {
      if (b[i] != m[i]) return false;
    }
    return true;
  }
}
