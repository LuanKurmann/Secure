import 'dart:typed_data';

import 'stick_monitor.dart';

/// Ergebnis der Zugriffs-Anfrage (Android: Dateiauswahl-Dialog).
enum AccessResult { granted, cancelled, wrongFolder, wrongVolume }

/// Dateizugriff auf den Stick. Pfade sind relativ zur obersten Ebene,
/// z. B. `MINTA/vault.hdr`.
abstract interface class StickStorage {
  Future<bool> hasAccess(StickInfo stick);

  Future<AccessResult> requestAccess(StickInfo stick);

  /// `null`, wenn die Datei nicht existiert.
  Future<Uint8List?> read(StickInfo stick, String path);

  /// Schreibt über eine temporäre Datei und benennt dann um, damit ein
  /// Abziehen mitten im Schreiben die alte Datei nicht zerstört.
  Future<void> write(StickInfo stick, String path, Uint8List data);

  /// Datei löschen; fehlt sie, passiert nichts.
  Future<void> delete(StickInfo stick, String path);

  /// Dateinamen in einem Ordner (leer, wenn es ihn nicht gibt).
  Future<List<String>> list(StickInfo stick, String dir);

  /// Grösse und freier Platz des Sticks; `null`, wenn Android es nicht verrät.
  Future<StickSpace?> space(StickInfo stick);
}

/// Speicherplatz eines Sticks in Byte.
final class StickSpace {
  const StickSpace({required this.total, required this.free});
  final int total;
  final int free;
  int get used => total - free;
}

/// Simulation im Arbeitsspeicher (Debug-Builds und Tests).
final class SimulatedStickStorage implements StickStorage {
  /// Passwort des simulierten Tresor-Sticks.
  static const demoPassword = 'minta-demo';

  final _files = <String, Map<String, Uint8List>>{};
  final _access = <String>{};

  /// Grösse des simulierten Sticks (Tests können sie verkleinern).
  int capacity = 32 << 30;

  /// Simulierten Stick mit Dateien vorbelegen.
  void preload(String stickId, Map<String, Uint8List> files) {
    _files[stickId] = {...files};
    _access.add(stickId);
  }

  @override
  Future<bool> hasAccess(StickInfo stick) async => _access.contains(stick.id);

  @override
  Future<AccessResult> requestAccess(StickInfo stick) async {
    _access.add(stick.id);
    return AccessResult.granted;
  }

  @override
  Future<Uint8List?> read(StickInfo stick, String path) async => _files[stick.id]?[path];

  @override
  Future<void> write(StickInfo stick, String path, Uint8List data) async {
    if (!_access.contains(stick.id)) throw StateError('Kein Zugriff.');
    (_files[stick.id] ??= {})[path] = Uint8List.fromList(data);
  }

  @override
  Future<void> delete(StickInfo stick, String path) async {
    if (!_access.contains(stick.id)) throw StateError('Kein Zugriff.');
    _files[stick.id]?.remove(path);
  }

  @override
  Future<List<String>> list(StickInfo stick, String dir) async {
    final prefix = '$dir/';
    return [
      for (final p in (_files[stick.id] ?? const {}).keys)
        if (p.startsWith(prefix) && !p.substring(prefix.length).contains('/'))
          p.substring(prefix.length),
    ];
  }

  @override
  Future<StickSpace?> space(StickInfo stick) async {
    final used = (_files[stick.id] ?? const {}).values.fold(0, (a, b) => a + b.length);
    return StickSpace(total: capacity, free: capacity - used);
  }

  /// Nur für Tests: Datei direkt verändern (z. B. Beschädigung simulieren).
  Map<String, Uint8List> filesOf(String stickId) => _files[stickId] ??= {};
}
