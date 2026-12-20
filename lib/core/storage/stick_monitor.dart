import 'dart:async';

/// Ein erkannter USB-Stick.
final class StickInfo {
  const StickInfo({required this.id, required this.label, required this.hasVault});

  /// Plattform-ID (Android: USB-Gerät + Volume-UUID).
  final String id;
  final String label;

  /// Liegt `MINTA/vault.hdr` darauf?
  final bool hasVault;
}

/// Meldet An- und Abstecken. Android-Umsetzung folgt über einen
/// Platform-Channel (USB_DEVICE_ATTACHED/DETACHED + SAF), siehe
/// docs/ARCHITEKTUR.md, Abschnitt 6.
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
