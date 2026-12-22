import 'dart:async';

import 'package:camera/camera.dart';

/// Öffnet und schliesst die Kamera streng nacheinander.
///
/// Wer den Scanner schliesst und sofort wieder öffnet, startet sonst eine Kamera,
/// während die vorige noch startet oder schliesst – Android bricht das ab.
abstract final class CameraGate {
  static Future<void> _last = Future.value();

  static Future<T> run<T>(Future<T> Function() action) {
    // Höchstens 8 s warten, damit ein Hänger die Kamera nicht für immer sperrt.
    final result = _last
        .timeout(const Duration(seconds: 8), onTimeout: () {})
        .then((_) => action());
    _last = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Startet die Kamera; `null`, wenn die Seite inzwischen zu ist.
  static Future<CameraController?> open(
    CameraController Function() create, {
    required bool Function() wanted,
  }) => run(() async {
    for (var attempt = 0; ; attempt++) {
      if (!wanted()) return null;
      final cam = create();
      try {
        await cam.initialize();
        if (wanted()) return cam;
        await cam.dispose();
        return null;
      } on CameraException catch (e) {
        await cam.dispose().catchError((_) {});
        if (attempt > 0 || isDenied(e)) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
    }
  });

  static Future<void> close(CameraController cam) => run(() async {
    if (cam.value.isStreamingImages) await cam.stopImageStream().catchError((_) {});
    await cam.dispose().catchError((_) {});
  });

  static bool isDenied(CameraException e) =>
      e.code.contains('Access') || e.code.contains('ermission');
}
