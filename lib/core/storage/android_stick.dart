import 'dart:async';

import 'package:flutter/services.dart';

import 'stick_monitor.dart';
import 'stick_storage.dart';

/// Android-Anbindung über `StickPlugin.kt` (USB-Erkennung + SAF).
final class AndroidStick implements StickMonitor, StickStorage, StickDiagnostics {
  AndroidStick() {
    _sub = _events.receiveBroadcastStream().listen(_onVolumes);
  }

  static const _methods = MethodChannel('minta/stick');
  static const _events = EventChannel('minta/stick/events');

  final _controller = StreamController<StickInfo?>.broadcast();
  late final StreamSubscription<Object?> _sub;
  StickInfo? _current;

  void _onVolumes(Object? event) {
    final list = (event as List<Object?>? ?? const [])
        .cast<Map<Object?, Object?>>()
        .map((m) => StickInfo(id: m['id']! as String, label: m['label']! as String))
        .toList();
    // Bleibt der bisherige Stick gesteckt, bei ihm bleiben.
    final next = list.contains(_current) ? _current : list.firstOrNull;
    if (next == _current) return;
    _current = next;
    _controller.add(next);
  }

  @override
  StickInfo? get current => _current;

  @override
  Stream<StickInfo?> get changes => _controller.stream;

  @override
  Future<String> diagnose() async =>
      await _methods.invokeMethod<String>('diagnose') ?? 'Keine Antwort vom System.';

  @override
  Future<bool> hasAccess(StickInfo stick) async =>
      await _methods.invokeMethod<bool>('hasAccess', {'id': stick.id}) ?? false;

  @override
  Future<AccessResult> requestAccess(StickInfo stick) async {
    final r = await _methods.invokeMethod<String>('requestAccess', {'id': stick.id});
    return AccessResult.values.asNameMap()[r] ?? AccessResult.cancelled;
  }

  @override
  Future<Uint8List?> read(StickInfo stick, String path) =>
      _methods.invokeMethod<Uint8List>('read', {'id': stick.id, 'path': path});

  @override
  Future<void> write(StickInfo stick, String path, Uint8List data) =>
      _methods.invokeMethod<void>('write', {'id': stick.id, 'path': path, 'data': data});

  @override
  Future<void> delete(StickInfo stick, String path) =>
      _methods.invokeMethod<void>('delete', {'id': stick.id, 'path': path});

  @override
  Future<List<String>> list(StickInfo stick, String dir) async =>
      (await _methods.invokeListMethod<String>('list', {'id': stick.id, 'path': dir})) ?? const [];

  @override
  Future<StickSpace?> space(StickInfo stick) async {
    final m = await _methods.invokeMapMethod<String, Object?>('space', {'id': stick.id});
    final total = (m?['total'] as num?)?.toInt() ?? 0;
    if (m == null || total <= 0) return null;
    return StickSpace(total: total, free: (m['free'] as num?)?.toInt() ?? 0);
  }

  @override
  Future<void> dispose() async {
    await _sub.cancel();
    await _controller.close();
  }
}
