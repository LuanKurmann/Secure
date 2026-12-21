import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/scan/pdf_writer.dart';
import 'package:minta/core/scan/scan_image.dart';

/// Dunkler Tisch mit hellem, schräg liegendem Blatt und etwas „Schrift“.
Rgb _photo(List<(double, double)> corners, {int w = 600, int h = 800}) {
  final img = Rgb(w, h);
  bool inside(double x, double y) {
    var sign = 0;
    for (var i = 0; i < 4; i++) {
      final (ax, ay) = corners[i];
      final (bx, by) = corners[(i + 1) % 4];
      final c = (bx - ax) * (y - ay) - (by - ay) * (x - ax);
      final s = c > 0 ? 1 : -1;
      if (sign == 0) sign = s;
      if (s != sign) return false;
    }
    return true;
  }

  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 3;
      final paper = inside(x.toDouble(), y.toDouble());
      // Leichter Schatten nach rechts unten, damit der Filter etwas zu tun hat.
      final shade = (x + y) * 40 ~/ (w + h);
      final text = paper && y % 40 < 4 && x % 9 < 6;
      final v = paper ? (text ? 40 : 225 - shade) : 50 + shade ~/ 2;
      img.data[i] = v;
      img.data[i + 1] = v;
      img.data[i + 2] = paper ? v - 5 : v + 10;
    }
  }
  return img;
}

void main() {
  test('Blatt wird gefunden (Ecken auf wenige Prozent genau)', () {
    const corners = [(120.0, 90.0), (500.0, 130.0), (470.0, 700.0), (90.0, 660.0)];
    final q = detectDocument(_photo(corners))!;
    for (var i = 0; i < 4; i++) {
      expect(q[i].x * 600, closeTo(corners[i].$1, 18), reason: 'Ecke $i x');
      expect(q[i].y * 800, closeTo(corners[i].$2, 18), reason: 'Ecke $i y');
    }
  });

  test('ohne Blatt → nichts erkannt', () {
    final flat = Rgb(300, 400)..data.fillRange(0, 300 * 400 * 3, 90);
    expect(detectDocument(flat), isNull);
  });

  test('Geradeziehen ergibt ein Rechteck im Seitenverhältnis des Blatts', () {
    const corners = [(100.0, 100.0), (500.0, 100.0), (500.0, 660.0), (100.0, 660.0)];
    final src = _photo(corners);
    final out = warpQuad(src, [for (final (x, y) in corners) (x: x / 600, y: y / 800)]);
    expect(out.width, closeTo(400, 2));
    expect(out.height, closeTo(560, 2));
    // Ecke des Ergebnisses ist Papier (hell), nicht Tisch.
    expect(out.data[(5 * out.width + 5) * 3], greaterThan(150));

    final small = warpQuad(src, [
      for (final (x, y) in corners) (x: x / 600, y: y / 800),
    ], maxSide: 100);
    expect(small.height, 100);
  });

  test('Dokument-Filter: Papier wird weiß, Schrift bleibt dunkel', () {
    final src = _photo([(0, 0), (600, 0), (600, 800), (0, 800)]);
    final out = applyFilter(src, ScanFilter.document);
    // Papier unten rechts (im Schatten) → fast weiß
    final paper = out.data[((790) * 600 + 595) * 3];
    expect(paper, greaterThan(235));
    // Schriftzeile oben links → dunkel
    final text = out.data[((1) * 600 + 2) * 3];
    expect(text, lessThan(60));
  });

  test('YUV → RGB mit Drehung', () {
    // 4×2-Bild, Y = x*10, neutrale Farbe.
    final y = Uint8List.fromList([
      for (var r = 0; r < 2; r++)
        for (var x = 0; x < 4; x++) x * 10 + r,
    ]);
    final uv = Uint8List(4)..fillRange(0, 4, 128);
    final f = YuvFrame(
      width: 4,
      height: 2,
      y: y,
      u: uv,
      v: uv,
      yRowStride: 4,
      uvRowStride: 2,
      uvPixelStride: 1,
      rotation: 90,
    );
    final rgb = yuvToRgb(f);
    expect((rgb.width, rgb.height), (2, 4));
    // Nach 90° im Uhrzeigersinn: oben rechts ist das alte oben links.
    expect(rgb.data[(0 * 2 + 1) * 3], 0);
    expect(rgb.data[(0 * 2 + 0) * 3], 1);
    expect(rgb.data[(3 * 2 + 1) * 3], 30);
  });

  test('JPEG und PDF', () {
    final page = _photo([(0, 0), (600, 0), (600, 800), (0, 800)], w: 60, h: 80);
    final jpg = encodeJpeg(page);
    expect(jpegSize(jpg), (width: 60, height: 80));
    final back = decodeImage(jpg);
    expect((back.width, back.height), (60, 80));

    final pdf = jpegsToPdf([jpg, jpg]);
    final text = latin1.decode(pdf);
    expect(text, startsWith('%PDF-1.4'));
    expect(text, contains('/Count 2'));
    expect(text.trimRight(), endsWith('%%EOF'));
    // xref-Einträge zeigen genau auf die Objekte.
    final xrefAt = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(text)![1]!);
    final lines = text.substring(xrefAt).split('\n');
    final count = int.parse(lines[1].split(' ')[1]);
    for (var n = 1; n < count; n++) {
      final off = int.parse(lines[2 + n].substring(0, 10));
      expect(text.substring(off), startsWith('$n 0 obj'));
    }
  });
}
