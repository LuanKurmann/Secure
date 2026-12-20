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
}

/// Simulation im Arbeitsspeicher (Debug-Builds und Tests).
final class SimulatedStickStorage implements StickStorage {
  /// Passwort des simulierten Tresor-Sticks.
  static const demoPassword = 'minta-demo';

  final _files = <String, Map<String, Uint8List>>{};
  final _access = <String>{};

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
}
