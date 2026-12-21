import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// RGB-Bild (3 Byte pro Pixel). Eigene schlanke Struktur, damit die
/// Verarbeitung ohne Umwege über Pixel-Objekte läuft.
final class Rgb {
  Rgb(this.width, this.height, [Uint8List? data]) : data = data ?? Uint8List(width * height * 3);

  final int width;
  final int height;
  final Uint8List data;

  /// Überschreiben (Bilder sind vertraulich).
  void wipe() => data.fillRange(0, data.length, 0);
}

/// Ein Kamerabild im Format YUV 420 (wie es Android liefert).
final class YuvFrame {
  const YuvFrame({
    required this.width,
    required this.height,
    required this.y,
    required this.u,
    required this.v,
    required this.yRowStride,
    required this.uvRowStride,
    required this.uvPixelStride,
    required this.rotation,
  });

  final int width;
  final int height;
  final Uint8List y;
  final Uint8List u;
  final Uint8List v;
  final int yRowStride;
  final int uvRowStride;
  final int uvPixelStride;

  /// Drehung im Uhrzeigersinn (0, 90, 180, 270), damit das Bild aufrecht steht.
  final int rotation;

  void wipe() {
    for (final b in [y, u, v]) {
      b.fillRange(0, b.length, 0);
    }
  }
}

/// YUV → RGB, gleich passend gedreht.
Rgb yuvToRgb(YuvFrame f) {
  final rot = f.rotation % 360;
  final quarter = rot == 90 || rot == 270;
  final ow = quarter ? f.height : f.width;
  final oh = quarter ? f.width : f.height;
  final out = Rgb(ow, oh);
  final d = out.data;
  var o = 0;
  for (var oy = 0; oy < oh; oy++) {
    for (var ox = 0; ox < ow; ox++) {
      final int sx, sy;
      switch (rot) {
        case 90:
          sx = oy;
          sy = f.height - 1 - ox;
        case 180:
          sx = f.width - 1 - ox;
          sy = f.height - 1 - oy;
        case 270:
          sx = f.width - 1 - oy;
          sy = ox;
        default:
          sx = ox;
          sy = oy;
      }
      final yy = f.y[sy * f.yRowStride + sx];
      final uvi = (sy >> 1) * f.uvRowStride + (sx >> 1) * f.uvPixelStride;
      final uu = f.u[uvi] - 128;
      final vv = f.v[uvi] - 128;
      d[o++] = _clamp(yy + ((1436 * vv) >> 10));
      d[o++] = _clamp(yy - ((352 * uu + 731 * vv) >> 10));
      d[o++] = _clamp(yy + ((1815 * uu) >> 10));
    }
  }
  return out;
}

int _clamp(num v) => v < 0 ? 0 : (v > 255 ? 255 : v.toInt());

/// Vier Ecken in relativen Koordinaten (0…1): oben links, oben rechts,
/// unten rechts, unten links.
typedef Quad = List<({double x, double y})>;

/// Ganzes Bild mit etwas Rand – wenn nichts erkannt wird.
Quad defaultQuad() => const [
  (x: 0.08, y: 0.08),
  (x: 0.92, y: 0.08),
  (x: 0.92, y: 0.92),
  (x: 0.08, y: 0.92),
];

/// Sucht ein helles Blatt auf dunklerem Grund. `null`, wenn nichts
/// Plausibles gefunden wird (dann stellt man die Ecken von Hand ein).
Quad? detectDocument(Rgb image) {
  // 1) Klein rechnen, Graustufen.
  const target = 240;
  final scale = target / math.max(image.width, image.height);
  final w = math.max(8, (image.width * scale).round());
  final h = math.max(8, (image.height * scale).round());
  var g = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    final sy = math.min(image.height - 1, (y / scale).floor());
    for (var x = 0; x < w; x++) {
      final sx = math.min(image.width - 1, (x / scale).floor());
      final i = (sy * image.width + sx) * 3;
      g[y * w + x] = (image.data[i] * 77 + image.data[i + 1] * 150 + image.data[i + 2] * 29) >> 8;
    }
  }
  g = _boxBlur(_boxBlur(g, w, h, 2), w, h, 2);

  // 2) Schwelle nach Otsu → hell/dunkel.
  final t = _otsu(g);
  final bright = Uint8List(w * h);
  for (var i = 0; i < g.length; i++) {
    bright[i] = g[i] > t ? 1 : 0;
  }

  // 3) Größte helle Fläche, die die Bildmitte enthält (sonst größte überhaupt).
  final label = Int32List(w * h);
  var next = 0;
  var best = -1;
  var bestArea = 0;
  var bestCenter = false;
  final center = (h ~/ 2) * w + w ~/ 2;
  final stack = <int>[];
  for (var start = 0; start < bright.length; start++) {
    if (bright[start] == 0 || label[start] != 0) continue;
    next++;
    var area = 0;
    var hasCenter = false;
    stack.add(start);
    label[start] = next;
    while (stack.isNotEmpty) {
      final p = stack.removeLast();
      area++;
      if (p == center) hasCenter = true;
      final x = p % w;
      final y = p ~/ w;
      for (final q in [
        if (x > 0) p - 1,
        if (x < w - 1) p + 1,
        if (y > 0) p - w,
        if (y < h - 1) p + w,
      ]) {
        if (bright[q] == 1 && label[q] == 0) {
          label[q] = next;
          stack.add(q);
        }
      }
    }
    final better = (hasCenter && !bestCenter) || (hasCenter == bestCenter && area > bestArea);
    if (better) {
      best = next;
      bestArea = area;
      bestCenter = hasCenter;
    }
  }
  final total = w * h;
  if (best < 0 || bestArea < total * 0.12 || bestArea > total * 0.97) return null;

  // 4) Ecken = Extrempunkte entlang der Diagonalen.
  var tl = (x: 0, y: 0, v: 1 << 30);
  var br = (x: 0, y: 0, v: -(1 << 30));
  var tr = (x: 0, y: 0, v: -(1 << 30));
  var bl = (x: 0, y: 0, v: 1 << 30);
  for (var p = 0; p < label.length; p++) {
    if (label[p] != best) continue;
    final x = p % w;
    final y = p ~/ w;
    if (x + y < tl.v) tl = (x: x, y: y, v: x + y);
    if (x + y > br.v) br = (x: x, y: y, v: x + y);
    if (x - y > tr.v) tr = (x: x, y: y, v: x - y);
    if (x - y < bl.v) bl = (x: x, y: y, v: x - y);
  }
  final quad = [
    for (final c in [tl, tr, br, bl]) (x: (c.x + 0.5) / w, y: (c.y + 0.5) / h),
  ];
  if (_quadArea(quad) < 0.12 || !_isConvex(quad)) return null;
  return quad;
}

Uint8List _boxBlur(Uint8List src, int w, int h, int r) {
  final tmp = Uint8List(w * h);
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0;
      var n = 0;
      for (var k = -r; k <= r; k++) {
        final xx = x + k;
        if (xx < 0 || xx >= w) continue;
        sum += src[y * w + xx];
        n++;
      }
      tmp[y * w + x] = sum ~/ n;
    }
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0;
      var n = 0;
      for (var k = -r; k <= r; k++) {
        final yy = y + k;
        if (yy < 0 || yy >= h) continue;
        sum += tmp[yy * w + x];
        n++;
      }
      out[y * w + x] = sum ~/ n;
    }
  }
  return out;
}

int _otsu(Uint8List g) {
  final hist = List<int>.filled(256, 0);
  for (final v in g) {
    hist[v]++;
  }
  final total = g.length;
  var sum = 0.0;
  for (var i = 0; i < 256; i++) {
    sum += i * hist[i];
  }
  var sumB = 0.0;
  var wB = 0;
  var best = 0.0;
  var t = 127;
  for (var i = 0; i < 256; i++) {
    wB += hist[i];
    if (wB == 0) continue;
    final wF = total - wB;
    if (wF == 0) break;
    sumB += i * hist[i];
    final mB = sumB / wB;
    final mF = (sum - sumB) / wF;
    final between = wB * wF * (mB - mF) * (mB - mF);
    if (between > best) {
      best = between;
      t = i;
    }
  }
  return t;
}

double _quadArea(Quad q) {
  var a = 0.0;
  for (var i = 0; i < 4; i++) {
    final p = q[i];
    final n = q[(i + 1) % 4];
    a += p.x * n.y - n.x * p.y;
  }
  return a.abs() / 2;
}

bool _isConvex(Quad q) {
  var sign = 0;
  for (var i = 0; i < 4; i++) {
    final a = q[i];
    final b = q[(i + 1) % 4];
    final c = q[(i + 2) % 4];
    final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
    final s = cross > 0 ? 1 : (cross < 0 ? -1 : 0);
    if (s == 0) return false;
    if (sign == 0) sign = s;
    if (s != sign) return false;
  }
  return true;
}

/// Zieht das Viereck [quad] perspektivisch auf ein Rechteck gerade.
/// Die längere Seite des Ergebnisses ist höchstens [maxSide] Pixel.
Rgb warpQuad(Rgb src, Quad quad, {int maxSide = 2400}) {
  final p = [for (final c in quad) (x: c.x * src.width, y: c.y * src.height)];
  double dist(int a, int b) =>
      math.sqrt(math.pow(p[a].x - p[b].x, 2) + math.pow(p[a].y - p[b].y, 2));
  var w = math.max(dist(0, 1), dist(3, 2));
  var h = math.max(dist(0, 3), dist(1, 2));
  final s = math.min(1.0, maxSide / math.max(w, h));
  w *= s;
  h *= s;
  final ow = math.max(1, w.round());
  final oh = math.max(1, h.round());

  // Homographie Ziel-Rechteck → Quell-Viereck.
  final m = _homography([
    (x: 0.0, y: 0.0),
    (x: ow - 1.0, y: 0.0),
    (x: ow - 1.0, y: oh - 1.0),
    (x: 0.0, y: oh - 1.0),
  ], p);
  final out = Rgb(ow, oh);
  final d = out.data;
  final sd = src.data;
  final sw = src.width;
  var o = 0;
  for (var y = 0; y < oh; y++) {
    for (var x = 0; x < ow; x++) {
      final den = m[6] * x + m[7] * y + 1;
      var fx = (m[0] * x + m[1] * y + m[2]) / den;
      var fy = (m[3] * x + m[4] * y + m[5]) / den;
      fx = fx.clamp(0, src.width - 1.001);
      fy = fy.clamp(0, src.height - 1.001);
      final x0 = fx.floor();
      final y0 = fy.floor();
      final ax = fx - x0;
      final ay = fy - y0;
      final i00 = (y0 * sw + x0) * 3;
      final i10 = i00 + 3;
      final i01 = i00 + sw * 3;
      final i11 = i01 + 3;
      for (var c = 0; c < 3; c++) {
        final top = sd[i00 + c] + (sd[i10 + c] - sd[i00 + c]) * ax;
        final bottom = sd[i01 + c] + (sd[i11 + c] - sd[i01 + c]) * ax;
        d[o++] = (top + (bottom - top) * ay).round();
      }
    }
  }
  return out;
}

/// Löst die 8 Unbekannten der Abbildung from[i] → to[i].
List<double> _homography(List<({double x, double y})> from, List<({double x, double y})> to) {
  final a = List.generate(8, (_) => List<double>.filled(9, 0));
  for (var i = 0; i < 4; i++) {
    final (x, y) = (from[i].x, from[i].y);
    final (u, v) = (to[i].x, to[i].y);
    a[2 * i]
      ..setAll(0, [x, y, 1, 0, 0, 0, -u * x, -u * y])
      ..[8] = u;
    a[2 * i + 1]
      ..setAll(0, [0, 0, 0, x, y, 1, -v * x, -v * y])
      ..[8] = v;
  }
  // Gauß mit Pivotsuche.
  for (var col = 0; col < 8; col++) {
    var piv = col;
    for (var r = col + 1; r < 8; r++) {
      if (a[r][col].abs() > a[piv][col].abs()) piv = r;
    }
    final tmp = a[col];
    a[col] = a[piv];
    a[piv] = tmp;
    final div = a[col][col];
    if (div.abs() < 1e-12) throw StateError('Ecken liegen auf einer Linie.');
    for (var k = col; k < 9; k++) {
      a[col][k] /= div;
    }
    for (var r = 0; r < 8; r++) {
      if (r == col) continue;
      final f = a[r][col];
      if (f == 0) continue;
      for (var k = col; k < 9; k++) {
        a[r][k] -= f * a[col][k];
      }
    }
  }
  return [for (var r = 0; r < 8; r++) a[r][8]];
}

enum ScanFilter {
  /// Weißes Papier, satte Schrift, Graustufen – für Briefe und Formulare.
  document,

  /// Farbe, nur Helligkeit ausgeglichen – für Ausweise, Fotos, Stempel.
  color,

  /// Unverändert.
  original,
}

/// Wendet [filter] an (liefert ein neues Bild).
Rgb applyFilter(Rgb src, ScanFilter filter) {
  if (filter == ScanFilter.original) {
    return Rgb(src.width, src.height, Uint8List.fromList(src.data));
  }
  final w = src.width;
  final h = src.height;
  // Hintergrund-Helligkeit schätzen: stark verkleinern, weichzeichnen.
  const cell = 16;
  final bw = (w + cell - 1) ~/ cell;
  final bh = (h + cell - 1) ~/ cell;
  var bg = Uint8List(bw * bh);
  for (var by = 0; by < bh; by++) {
    for (var bx = 0; bx < bw; bx++) {
      // Hellster Wert der Zelle ≈ Papier.
      var maxV = 0;
      for (var y = by * cell; y < math.min(h, (by + 1) * cell); y += 2) {
        for (var x = bx * cell; x < math.min(w, (bx + 1) * cell); x += 2) {
          final i = (y * w + x) * 3;
          final l = (src.data[i] * 77 + src.data[i + 1] * 150 + src.data[i + 2] * 29) >> 8;
          if (l > maxV) maxV = l;
        }
      }
      bg[by * bw + bx] = maxV;
    }
  }
  bg = _boxBlur(_boxBlur(bg, bw, bh, 2), bw, bh, 2);

  final out = Rgb(w, h);
  final d = out.data;
  for (var y = 0; y < h; y++) {
    final gy = (y / cell - 0.5).clamp(0.0, bh - 1.0);
    final y0 = gy.floor();
    final y1 = math.min(bh - 1, y0 + 1);
    final ay = gy - y0;
    for (var x = 0; x < w; x++) {
      final gx = (x / cell - 0.5).clamp(0.0, bw - 1.0);
      final x0 = gx.floor();
      final x1 = math.min(bw - 1, x0 + 1);
      final ax = gx - x0;
      final top = bg[y0 * bw + x0] + (bg[y0 * bw + x1] - bg[y0 * bw + x0]) * ax;
      final bottom = bg[y1 * bw + x0] + (bg[y1 * bw + x1] - bg[y1 * bw + x0]) * ax;
      final paper = math.max(40.0, top + (bottom - top) * ay);
      final i = (y * w + x) * 3;
      if (filter == ScanFilter.document) {
        final l = (src.data[i] * 77 + src.data[i + 1] * 150 + src.data[i + 2] * 29) >> 8;
        // Papier → weiß, Schrift dunkler und kräftiger.
        var v = l * 255 / paper;
        v = (v - 70) * 255 / (245 - 70);
        final c = _clamp(v);
        d[i] = c;
        d[i + 1] = c;
        d[i + 2] = c;
      } else {
        for (var k = 0; k < 3; k++) {
          d[i + k] = _clamp(src.data[i + k] * 245 / paper);
        }
      }
    }
  }
  return out;
}

/// 90° im Uhrzeigersinn drehen.
Rgb rotate90(Rgb src) {
  final out = Rgb(src.height, src.width);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final si = (y * src.width + x) * 3;
      final ox = src.height - 1 - y;
      final oi = (x * out.width + ox) * 3;
      out.data[oi] = src.data[si];
      out.data[oi + 1] = src.data[si + 1];
      out.data[oi + 2] = src.data[si + 2];
    }
  }
  return out;
}

/// Verkleinert (für Vorschauen); behält das Seitenverhältnis.
Rgb downscale(Rgb src, int maxSide) {
  final s = maxSide / math.max(src.width, src.height);
  if (s >= 1) return src;
  final w = math.max(1, (src.width * s).round());
  final h = math.max(1, (src.height * s).round());
  final out = Rgb(w, h);
  for (var y = 0; y < h; y++) {
    final sy = math.min(src.height - 1, (y / s).floor());
    for (var x = 0; x < w; x++) {
      final sx = math.min(src.width - 1, (x / s).floor());
      final si = (sy * src.width + sx) * 3;
      final oi = (y * w + x) * 3;
      out.data[oi] = src.data[si];
      out.data[oi + 1] = src.data[si + 1];
      out.data[oi + 2] = src.data[si + 2];
    }
  }
  return out;
}

Uint8List encodeJpeg(Rgb image, {int quality = 82}) {
  final i = img.Image.fromBytes(
    width: image.width,
    height: image.height,
    bytes: image.data.buffer,
    bytesOffset: image.data.offsetInBytes,
    numChannels: 3,
  );
  return img.encodeJpg(i, quality: quality);
}

Rgb decodeImage(Uint8List bytes) {
  final i = img.decodeImage(bytes);
  if (i == null) throw const FormatException('Bild konnte nicht gelesen werden.');
  final rgb = i.convert(numChannels: 3, format: img.Format.uint8);
  return Rgb(rgb.width, rgb.height, Uint8List.fromList(rgb.getBytes(order: img.ChannelOrder.rgb)));
}

/// Bildgröße aus JPEG-Daten (für das PDF), ohne komplett zu dekodieren.
({int width, int height})? jpegSize(Uint8List b) {
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) return null;
    final marker = b[i + 1];
    final len = (b[i + 2] << 8) | b[i + 3];
    if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
      return (height: (b[i + 5] << 8) | b[i + 6], width: (b[i + 7] << 8) | b[i + 8]);
    }
    i += 2 + len;
  }
  return null;
}
