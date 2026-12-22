import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zxing2/qrcode.dart';

import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import '../../widgets/minta_ui.dart';
import '../scan/camera_gate.dart';

/// Liest einen QR-Code mit der Kamera. Alles passiert auf dem Gerät:
/// Bilder werden nur im Speicher ausgewertet und nie gespeichert.
///
/// Gibt den Text des QR-Codes zurück (oder `null` bei Abbruch).
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key, this.hint = 'QR-Code in den Rahmen halten'});

  final String hint;

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> with SingleTickerProviderStateMixin {
  CameraController? _camera;
  String? _error;
  bool _busy = false;
  bool _done = false;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  late final _line = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
    ..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _error = 'Keine Kamera gefunden.');
        return;
      }
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final cam = await CameraGate.open(
        () => CameraController(
          back,
          ResolutionPreset.high,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.yuv420,
        ),
        wanted: () => mounted,
      );
      if (cam == null) return;
      if (!mounted) return await CameraGate.close(cam);
      setState(() => _camera = cam);
      await cam.startImageStream(_onFrame);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = CameraGate.isDenied(e)
            ? 'Minta darf die Kamera nicht verwenden. Du kannst das in den Android-Einstellungen '
                  'erlauben oder den Schlüssel von Hand eingeben.'
            : 'Kamera konnte nicht gestartet werden (${e.code}).',
      );
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Kamera ist nicht verfügbar ($e).');
    }
  }

  void _onFrame(CameraImage img) {
    if (_busy || _done) return;
    final now = DateTime.now();
    if (now.difference(_last) < const Duration(milliseconds: 250)) return;
    _last = now;
    _busy = true;
    final y = img.planes.first;
    final frame = (
      bytes: Uint8List.fromList(y.bytes),
      stride: y.bytesPerRow,
      width: img.width,
      height: img.height,
    );
    decodeInBackground(frame)
        .then((text) {
          if (text != null && !_done && mounted) {
            _done = true;
            _camera?.stopImageStream().catchError((_) {});
            Navigator.pop(context, text);
          }
        })
        .whenComplete(() => _busy = false);
  }

  @override
  void dispose() {
    _line.dispose();
    final cam = _camera;
    _camera = null;
    if (cam != null) CameraGate.close(cam);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final cam = _camera;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: darkAppBar(title: 'QR-Code scannen'),
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (cam != null && cam.value.isInitialized)
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: cam.value.previewSize?.height ?? 1,
                height: cam.value.previewSize?.width ?? 1,
                child: CameraPreview(cam),
              ),
            ),
          if (_error == null)
            LayoutBuilder(
              builder: (context, box) {
                final side = math.min(box.maxWidth, box.maxHeight) * 0.68;
                return Stack(
                  children: [
                    Center(
                      child: SizedBox.square(
                        dimension: side,
                        child: AnimatedBuilder(
                          animation: _line,
                          builder: (context, _) => CustomPaint(
                            painter: _FramePainter(color: c.mint, progress: _line.value),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: 48,
                      child: Text(
                        widget.hint,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 16),
                      ),
                    ),
                  ],
                );
              },
            )
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(MintaIcons.cameraOff, color: Colors.white, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Zurück'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _Frame = ({Uint8List bytes, int stride, int width, int height});

/// Läuft in einem eigenen Isolate.
/// Bewusst ausserhalb der Seite: Eine Funktion in `_onFrame` nähme die ganze Seite mit in
/// den Isolate, und Dart bricht dann bei jedem Bild ab.
@visibleForTesting
Future<String?> decodeInBackground(({Uint8List bytes, int stride, int width, int height}) frame) =>
    Isolate.run(() => _decode(frame));

String? _decode(_Frame f) =>
    decodeYPlane(bytes: f.bytes, stride: f.stride, width: f.width, height: f.height);

/// Sucht einen QR-Code im Helligkeitskanal; `null`, wenn keiner gefunden wird.
@visibleForTesting
String? decodeYPlane({
  required Uint8List bytes,
  required int stride,
  required int width,
  required int height,
}) {
  final f = (bytes: bytes, stride: stride, width: width, height: height);
  try {
    final source = _YPlane(f);
    final result = QRCodeReader().decode(
      BinaryBitmap(HybridBinarizer(source)),
      hints: DecodeHints()..put(DecodeHintType.tryHarder),
    );
    return result.text;
  } on Object {
    return null;
  }
}

/// Helligkeitskanal (Y) eines YUV-Kamerabilds; `stride` kann größer als die Breite sein.
class _YPlane extends LuminanceSource {
  _YPlane(_Frame f)
    : _data = Int8List.view(f.bytes.buffer, f.bytes.offsetInBytes, f.bytes.length),
      _stride = f.stride,
      super(f.width, f.height);

  final Int8List _data;
  final int _stride;

  @override
  Int8List getRow(int y, Int8List? row) {
    final out = (row == null || row.length < width) ? Int8List(width) : row;
    out.setRange(0, width, _data, y * _stride);
    return out;
  }

  @override
  Int8List getMatrix() {
    if (_stride == width) return Int8List.sublistView(_data, 0, width * height);
    final m = Int8List(width * height);
    for (var y = 0; y < height; y++) {
      m.setRange(y * width, (y + 1) * width, _data, y * _stride);
    }
    return m;
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const len = 28.0;
    const r = 18.0;
    final w = size.width;
    final h = size.height;
    for (final (dx, dy) in [(0.0, 0.0), (w, 0.0), (0.0, h), (w, h)]) {
      final sx = dx == 0 ? 1.0 : -1.0;
      final sy = dy == 0 ? 1.0 : -1.0;
      final path = Path()
        ..moveTo(dx, dy + sy * (len + r))
        ..lineTo(dx, dy + sy * r)
        ..quadraticBezierTo(dx, dy, dx + sx * r, dy)
        ..lineTo(dx + sx * (len + r), dy);
      canvas.drawPath(path, p);
    }
    final y = 12 + (h - 24) * progress;
    canvas.drawLine(
      Offset(16, y),
      Offset(w - 16, y),
      Paint()
        ..shader = LinearGradient(
          colors: [color.withValues(alpha: 0), color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, y, w, 2))
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.progress != progress || old.color != color;
}
