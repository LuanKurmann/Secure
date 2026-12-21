import 'dart:convert';
import 'dart:typed_data';

import 'scan_image.dart';

/// Minimaler PDF-Schreiber: jede Seite ist ein JPEG (DCTDecode), so breit
/// wie A4 (595 pt), Höhe nach Seitenverhältnis. Keine Abhängigkeiten,
/// keine Metadaten (kein Ersteller, kein Datum).
Uint8List jpegsToPdf(List<Uint8List> pages) {
  if (pages.isEmpty) throw ArgumentError('Keine Seiten.');
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  var length = 0;
  void add(List<int> b) {
    out.add(b);
    length += b.length;
  }

  void obj(int n, List<int> body) {
    offsets.add(length);
    add(ascii.encode('$n 0 obj\n'));
    add(body);
    add(ascii.encode('\nendobj\n'));
  }

  add(ascii.encode('%PDF-1.4\n'));
  add([0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]); // Binär-Kennung

  // Objekte: 1 Catalog, 2 Pages, je Seite: Page, Content, Image.
  final n = pages.length;
  final kids = [for (var i = 0; i < n; i++) '${3 + i * 3} 0 R'].join(' ');
  obj(1, ascii.encode('<< /Type /Catalog /Pages 2 0 R >>'));
  obj(2, ascii.encode('<< /Type /Pages /Kids [$kids] /Count $n >>'));
  for (var i = 0; i < n; i++) {
    final jpg = pages[i];
    final size = jpegSize(jpg) ?? (width: 1000, height: 1414);
    const pw = 595.0;
    final ph = (pw * size.height / size.width);
    final pageN = 3 + i * 3;
    final contentN = pageN + 1;
    final imageN = pageN + 2;
    final phs = ph.toStringAsFixed(2);
    obj(
      pageN,
      ascii.encode(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 $phs] '
        '/Resources << /XObject << /Im$i $imageN 0 R >> >> /Contents $contentN 0 R >>',
      ),
    );
    final content = ascii.encode('q 595 0 0 $phs 0 0 cm /Im$i Do Q');
    obj(contentN, [
      ...ascii.encode('<< /Length ${content.length} >>\nstream\n'),
      ...content,
      ...ascii.encode('\nendstream'),
    ]);
    offsets.add(length);
    add(ascii.encode('$imageN 0 obj\n'));
    add(
      ascii.encode(
        '<< /Type /XObject /Subtype /Image /Width ${size.width} /Height ${size.height} '
        '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${jpg.length} >>\n'
        'stream\n',
      ),
    );
    add(jpg);
    add(ascii.encode('\nendstream\nendobj\n'));
  }

  final xref = length;
  final sb = StringBuffer('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    sb.write('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  sb.write('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  add(ascii.encode(sb.toString()));
  return out.takeBytes();
}
