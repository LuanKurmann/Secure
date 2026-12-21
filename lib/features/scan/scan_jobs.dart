import 'dart:isolate';
import 'dart:typed_data';

import '../../core/scan/pdf_writer.dart';
import '../../core/scan/scan_image.dart';

/// Eine aufgenommene, noch nicht zugeschnittene Seite (nur im Speicher).
final class RawPage {
  RawPage({required this.full, required this.preview, required this.quad, required this.detected});

  /// Volles Bild (RGB).
  final Rgb full;

  /// Kleine JPEG-Vorschau für den Zuschnitt-Bildschirm.
  final Uint8List preview;
  final Quad quad;

  /// `true`, wenn die Ecken automatisch gefunden wurden.
  final bool detected;

  void wipe() {
    full.wipe();
    preview.fillRange(0, preview.length, 0);
  }
}

RawPage _prepare(Rgb full) {
  final small = downscale(full, 1400);
  final found = detectDocument(small);
  return RawPage(
    full: full,
    preview: encodeJpeg(small, quality: 85),
    quad: found ?? defaultQuad(),
    detected: found != null,
  );
}

/// Kamerabild → aufrechtes RGB + Ecken-Vorschlag (im Hintergrund).
Future<RawPage> prepareFromCamera(YuvFrame frame) => Isolate.run(() {
  final rgb = yuvToRgb(frame);
  frame.wipe();
  return _prepare(rgb);
});

/// Vorhandenes Bild (JPEG/PNG) → wie eine Aufnahme behandeln.
Future<RawPage> prepareFromImage(Uint8List bytes) =>
    Isolate.run(() => _prepare(decodeImage(bytes)));

/// Zuschneiden, geradeziehen, Filter, Drehung → fertige JPEG-Seite.
Future<Uint8List> finishPage(Rgb full, Quad quad, ScanFilter filter, int quarterTurns) =>
    Isolate.run(() {
      var page = warpQuad(full, quad);
      page = applyFilter(page, filter);
      for (var i = 0; i < quarterTurns % 4; i++) {
        page = rotate90(page);
      }
      final jpg = encodeJpeg(page, quality: filter == ScanFilter.document ? 75 : 82);
      page.wipe();
      return jpg;
    });

/// Seiten → PDF (im Hintergrund).
Future<Uint8List> pagesToPdf(List<Uint8List> pages) => Isolate.run(() => jpegsToPdf(pages));
