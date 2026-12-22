import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/scan/scan_image.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import 'crop_screen.dart';
import 'scan_jobs.dart';

/// Mehrseitig scannen. Gibt die fertigen JPEG-Seiten zurück (`null` bei Abbruch).
///
/// Bilder werden direkt aus dem Kamera-Datenstrom genommen und nur im
/// Speicher verarbeitet – es entsteht keine Datei auf dem Handy.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  CameraController? _camera;
  String? _error;
  bool _busy = false;
  bool _torch = false;
  final _pages = <Uint8List>[];

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      final back = cams.where((c) => c.lensDirection == CameraLensDirection.back).firstOrNull;
      if (back == null) {
        setState(() => _error = 'Keine Rückkamera gefunden.');
        return;
      }
      final cam = CameraController(
        back,
        ResolutionPreset.ultraHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await cam.initialize();
      if (!mounted) {
        await cam.dispose();
        return;
      }
      await cam.lockCaptureOrientation(DeviceOrientation.portraitUp).catchError((_) {});
      setState(() => _camera = cam);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.code.contains('Access') || e.code.contains('ermission')
            ? 'Minta darf die Kamera nicht verwenden. Du kannst das in den Android-Einstellungen '
                  'erlauben.'
            : 'Kamera konnte nicht gestartet werden (${e.code}).',
      );
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Kamera ist nicht verfügbar ($e).');
    }
  }

  /// Ein einzelnes Bild aus dem Datenstrom holen.
  Future<YuvFrame> _grab(CameraController cam) async {
    final done = Completer<YuvFrame>();
    var skip = 2; // erste Bilder nach dem Start sind oft unscharf/dunkel
    await cam.startImageStream((img) {
      if (done.isCompleted) return;
      if (skip-- > 0) return;
      final rotation = (cam.description.sensorOrientation) % 360;
      done.complete(
        YuvFrame(
          width: img.width,
          height: img.height,
          y: Uint8List.fromList(img.planes[0].bytes),
          u: Uint8List.fromList(img.planes[1].bytes),
          v: Uint8List.fromList(img.planes[2].bytes),
          yRowStride: img.planes[0].bytesPerRow,
          uvRowStride: img.planes[1].bytesPerRow,
          uvPixelStride: img.planes[1].bytesPerPixel ?? 1,
          rotation: rotation,
        ),
      );
    });
    try {
      return await done.future.timeout(const Duration(seconds: 5));
    } finally {
      await cam.stopImageStream().catchError((_) {});
    }
  }

  Future<void> _capture() async {
    final cam = _camera;
    if (cam == null || _busy) return;
    setState(() => _busy = true);
    HapticFeedback.mediumImpact();
    try {
      final frame = await _grab(cam);
      final raw = await prepareFromCamera(frame);
      if (!mounted) return raw.wipe();
      final page = await cropPage(context, raw);
      raw.wipe();
      if (page != null && mounted) setState(() => _pages.add(page));
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Aufnahme fehlgeschlagen: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleTorch() async {
    final cam = _camera;
    if (cam == null) return;
    try {
      await cam.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      setState(() => _torch = !_torch);
    } on CameraException {
      // Keine Lampe vorhanden.
    }
  }

  Future<bool> _confirmDiscard() async {
    if (_pages.isEmpty) return true;
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Scan verwerfen?'),
        content: Text('${_pages.length} Seite(n) gehen verloren.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Weiter scannen'),
          ),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Verwerfen')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  void dispose() {
    final cam = _camera;
    _camera = null;
    if (cam != null) {
      () async {
        if (cam.value.isStreamingImages) await cam.stopImageStream().catchError((_) {});
        await cam.dispose();
      }();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final cam = _camera;
    return PopScope(
      canPop: _pages.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          for (final p in _pages) {
            p.fillRange(0, p.length, 0);
          }
          _pages.clear();
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          title: const Text('Scannen'),
          actions: [
            if (cam != null)
              IconButton(
                tooltip: _torch ? 'Licht aus' : 'Licht an',
                onPressed: _toggleTorch,
                icon: Icon(_torch ? MintaIcons.torch : MintaIcons.torchOff),
              ),
          ],
        ),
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
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.5),
                  ),
                ),
              ),
            if (_busy)
              const ColoredBox(
                color: Colors.black38,
                child: Center(child: CircularProgressIndicator()),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_pages.isNotEmpty)
                        SizedBox(
                          height: 72,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _pages.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 8),
                            itemBuilder: (context, i) => ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.memory(_pages[i], height: 72, gaplessPlayback: true),
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Expanded(child: SizedBox()),
                          // Auslöser
                          Semantics(
                            button: true,
                            label: 'Seite aufnehmen',
                            child: GestureDetector(
                              onTap: cam == null || _busy ? null : _capture,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                width: 76,
                                height: 76,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 4),
                                ),
                                padding: const EdgeInsets.all(5),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _busy ? Colors.white54 : c.mint,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: AnimatedOpacity(
                                opacity: _pages.isEmpty ? 0 : 1,
                                duration: const Duration(milliseconds: 200),
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: c.mint,
                                    foregroundColor: c.onMint,
                                  ),
                                  onPressed: _pages.isEmpty || _busy
                                      ? null
                                      : () => Navigator.pop(context, [..._pages]),
                                  child: Text('Fertig (${_pages.length})'),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scanner öffnen; liefert die Seiten oder `null`.
Future<List<Uint8List>?> scanPages(BuildContext context) =>
    Navigator.push<List<Uint8List>>(context, MaterialPageRoute(builder: (_) => const ScanScreen()));
