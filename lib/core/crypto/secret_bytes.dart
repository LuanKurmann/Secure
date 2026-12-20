import 'dart:typed_data';

/// Hält Schlüsselmaterial und kann es gezielt überschreiben.
///
/// Grenze (ehrlich): Die Dart-VM kann Speicher beim GC verschieben und
/// Kopien hinterlassen. Echtes `zeroize` + `mlock` kommt mit dem Rust-Kern
/// (siehe docs/ARCHITEKTUR.md, Abschnitt 4).
final class SecretBytes {
  SecretBytes(Uint8List bytes) : _bytes = bytes;

  /// Kopiert [bytes] – das Original sollte der Aufrufer selbst löschen.
  SecretBytes.copy(List<int> bytes) : _bytes = Uint8List.fromList(bytes);

  final Uint8List _bytes;
  bool _wiped = false;

  bool get isWiped => _wiped;
  int get length => _bytes.length;

  /// Direkter Zugriff – nur innerhalb von core/crypto benutzen.
  Uint8List get unsafeBytes {
    if (_wiped) throw StateError('Schlüssel wurde bereits gelöscht.');
    return _bytes;
  }

  void wipe() {
    _bytes.fillRange(0, _bytes.length, 0);
    _wiped = true;
  }

  @override
  String toString() => 'SecretBytes(${_wiped ? 'gelöscht' : '***'})';
}
