import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/features/vault/qr_scanner_screen.dart';
import 'package:zxing2/qrcode.dart';

void main() {
  test('QR aus einem Graustufen-Bild mit Zeilenabstand (stride) lesen', () async {
    const text = 'otpauth://totp/Demo:demo?secret=JBSWY3DPEHPK3PXP&issuer=Demo';
    final qr = Encoder.encode(text, ErrorCorrectionLevel.m);
    final m = qr.matrix!;
    const scale = 6;
    const quiet = 4 * scale;
    final w = m.width * scale + 2 * quiet;
    final stride = w + 16; // wie bei echten Kamerabildern
    final bytes = Uint8List(stride * w)..fillRange(0, stride * w, 255);
    for (var y = 0; y < m.height; y++) {
      for (var x = 0; x < m.width; x++) {
        if (m.get(x, y) == 1) {
          for (var dy = 0; dy < scale; dy++) {
            for (var dx = 0; dx < scale; dx++) {
              bytes[(quiet + y * scale + dy) * stride + quiet + x * scale + dx] = 0;
            }
          }
        }
      }
    }
    expect(await decodeInBackground((bytes: bytes, stride: stride, width: w, height: w)), text);
    expect(decodeYPlane(bytes: bytes, stride: stride, width: w, height: w), text);
  });
}
