import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/scan/scan_image.dart';
import '../../theme/minta_colors.dart';
import 'scan_jobs.dart';

/// Ecken anpassen, Filter wählen, drehen. Gibt die fertige JPEG-Seite zurück.
class CropScreen extends StatefulWidget {
  const CropScreen({super.key, required this.page});

  final RawPage page;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  late Quad _quad = [...widget.page.quad];
  ScanFilter _filter = ScanFilter.document;
  int _turns = 0;
  bool _busy = false;
  int? _dragging;

  Future<void> _done() async {
    setState(() => _busy = true);
    try {
      final jpg = await finishPage(widget.page.full, _quad, _filter, _turns);
      if (mounted) Navigator.pop(context, jpg);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Seite konnte nicht erstellt werden: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    final full = widget.page.full;
    final aspect = full.width / full.height;
    return Scaffold(
      backgroundColor: const Color(0xFF0E1412),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Zuschneiden'),
        actions: [
          IconButton(
            tooltip: 'Ecken zurücksetzen',
            onPressed: () => setState(() => _quad = [...widget.page.quad]),
            icon: const Icon(Icons.crop_free_rounded),
          ),
          IconButton(
            tooltip: 'Ganzes Bild',
            onPressed: () => setState(
              () => _quad = const [(x: 0, y: 0), (x: 1, y: 0), (x: 1, y: 1), (x: 0, y: 1)],
            ),
            icon: const Icon(Icons.fullscreen_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!widget.page.detected)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'Kein Blatt erkannt – zieh die Ecken auf die Blattkanten.',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: aspect,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final size = box.biggest;
                        Offset at(int i) =>
                            Offset(_quad[i].x * size.width, _quad[i].y * size.height);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (d) {
                            var best = 0;
                            var bestDist = double.infinity;
                            for (var i = 0; i < 4; i++) {
                              final dist = (at(i) - d.localPosition).distance;
                              if (dist < bestDist) {
                                best = i;
                                bestDist = dist;
                              }
                            }
                            setState(() => _dragging = bestDist < 72 ? best : null);
                          },
                          onPanUpdate: (d) {
                            final i = _dragging;
                            if (i == null) return;
                            final p = at(i) + d.delta;
                            setState(() {
                              _quad = [..._quad]
                                ..[i] = (
                                  x: (p.dx / size.width).clamp(0.0, 1.0),
                                  y: (p.dy / size.height).clamp(0.0, 1.0),
                                );
                            });
                          },
                          onPanEnd: (_) => setState(() => _dragging = null),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(
                                widget.page.preview,
                                fit: BoxFit.fill,
                                gaplessPlayback: true,
                              ),
                              CustomPaint(
                                painter: _QuadPainter(
                                  points: [for (var i = 0; i < 4; i++) at(i)],
                                  color: c.mint,
                                  active: _dragging,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final (f, label) in [
                          (ScanFilter.document, 'Dokument'),
                          (ScanFilter.color, 'Farbe'),
                          (ScanFilter.original, 'Original'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Drehen',
                    color: Colors.white,
                    onPressed: () => setState(() => _turns = (_turns + 1) % 4),
                    icon: AnimatedRotation(
                      turns: _turns / 4,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(Icons.rotate_90_degrees_cw_rounded),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.mint,
                    foregroundColor: c.onMint,
                  ),
                  onPressed: _busy ? null : _done,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : const Text('Seite übernehmen'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  _QuadPainter({required this.points, required this.color, required this.active});

  final List<Offset> points;
  final Color color;
  final int? active;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addPolygon(points, true);
    // Außerhalb abdunkeln.
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), path),
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    for (var i = 0; i < points.length; i++) {
      final r = i == active ? 16.0 : 12.0;
      canvas.drawCircle(points[i], r, Paint()..color = Colors.white);
      canvas.drawCircle(
        points[i],
        r,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_QuadPainter old) => old.points != points || old.active != active;
}

/// Hilfsfunktion: [RawPage] zuschneiden lassen; `null` bei Abbruch.
Future<Uint8List?> cropPage(BuildContext context, RawPage page) =>
    Navigator.push<Uint8List>(context, MaterialPageRoute(builder: (_) => CropScreen(page: page)));
