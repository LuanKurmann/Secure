import 'package:flutter/services.dart';

/// Texterkennung (OCR) – läuft komplett auf dem Gerät (Tesseract), ohne Netz.
abstract interface class OcrPort {
  /// Erkennt Text in einem Bild (JPEG/PNG). `null`, wenn OCR nicht verfügbar ist.
  Future<String?> recognize(Uint8List image);
}

final class AndroidOcrPort implements OcrPort {
  static const _channel = MethodChannel('minta/ocr');

  @override
  Future<String?> recognize(Uint8List image) async {
    try {
      final text = await _channel.invokeMethod<String>('recognize', {'image': image});
      return text == null ? null : cleanOcrText(text);
    } on MissingPluginException {
      return null;
    }
  }
}

/// Ohne OCR (Desktop/Tests) oder mit festen Antworten.
final class FakeOcrPort implements OcrPort {
  FakeOcrPort([this.answer]);

  /// Liefert zu jedem Bild diesen Text; `null` = OCR nicht verfügbar.
  final String? Function(Uint8List image)? answer;
  int calls = 0;

  @override
  Future<String?> recognize(Uint8List image) async {
    calls++;
    return answer?.call(image);
  }
}

/// Aufräumen: Leerzeichen am Zeilenende, mehrfache Leerzeilen, Silbentrennung
/// am Zeilenende („Versiche-\nrung“ → „Versicherung“).
String cleanOcrText(String raw) {
  final lines = raw
      .replaceAll('\r', '')
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .toList();
  final hyphen = RegExp(r'\p{L}-$', unicode: true);
  final lower = RegExp(r'^\p{Ll}', unicode: true);
  for (var i = 0; i + 1 < lines.length; i++) {
    if (!hyphen.hasMatch(lines[i]) || !lower.hasMatch(lines[i + 1])) continue;
    final next = lines[i + 1];
    final cut = next.indexOf(' ');
    final word = cut < 0 ? next : next.substring(0, cut);
    lines[i] = lines[i].substring(0, lines[i].length - 1) + word;
    if (cut < 0) {
      lines.removeAt(i + 1);
      i--; // Die verlängerte Zeile kann wieder auf „-“ enden.
    } else {
      lines[i + 1] = next.substring(cut + 1);
    }
  }
  final out = StringBuffer();
  var blank = false;
  for (final l in lines) {
    if (l.isEmpty) {
      blank = true;
      continue;
    }
    if (out.isNotEmpty) out.write(blank ? '\n\n' : '\n');
    blank = false;
    out.write(l);
  }
  return out.toString();
}
