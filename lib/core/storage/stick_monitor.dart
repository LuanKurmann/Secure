import 'dart:async';

/// Ein erkannter USB-Stick.
final class StickInfo {
  const StickInfo({required this.id, required this.label});

  /// Plattform-ID (Android: Volume-UUID, z. B. `1A2B-3C4D`).
  final String id;
  final String label;

  @override
  bool operator ==(Object other) => other is StickInfo && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Meldet An- und Abstecken. Android: `AndroidStick` (Platform-Channel).
abstract interface class StickMonitor {
  /// Aktuell gesteckter Stick oder `null`.
  StickInfo? get current;

  /// Neuer Wert bei jeder Änderung (`null` = abgezogen).
  Stream<StickInfo?> get changes;

  Future<void> dispose();
}

/// Für Tests und den Simulator-Modus in Debug-Builds.
final class FakeStickMonitor implements StickMonitor {
  final _controller = StreamController<StickInfo?>.broadcast();
  StickInfo? _current;

  @override
  StickInfo? get current => _current;

  @override
  Stream<StickInfo?> get changes => _controller.stream;

  void insert(StickInfo stick) {
    _current = stick;
    _controller.add(stick);
  }

  void remove() {
    _current = null;
    _controller.add(null);
  }

  @override
  Future<void> dispose() => _controller.close();
}

/// Optional: technischer Bericht für Test-Builds (was das System sieht).
abstract interface class StickDiagnostics {
  Future<String> diagnose();
}
