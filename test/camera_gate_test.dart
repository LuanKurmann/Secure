import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/features/scan/camera_gate.dart';

void main() {
  test('Kamera-Aktionen laufen nacheinander, auch nach einem Fehler', () async {
    final log = <String>[];
    final first = Completer<void>();
    final a = CameraGate.run(() async {
      log.add('a an');
      await first.future;
      log.add('a aus');
      throw StateError('kaputt');
    });
    final b = CameraGate.run(() async => log.add('b'));
    final failed = expectLater(a, throwsStateError);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(log, ['a an']);
    first.complete();
    await failed;
    await b;
    expect(log, ['a an', 'a aus', 'b']);
  });
}
