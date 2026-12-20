import 'package:material_ui/material_ui.dart';

/// Logo C: „M“ im Schild, auf Mint. Gezeichnet statt SVG → kein Zusatzpaket.
class MintaLogo extends StatelessWidget {
  const MintaLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: const CustomPaint(painter: _LogoPainter()),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  static const _mint = Color(0xFF5EEAD4);
  static const _ink = Color(0xFF0E1512);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 100, 100), const Radius.circular(24)),
      Paint()..color = _mint,
    );
    final shield = Path()
      ..moveTo(50, 10)
      ..lineTo(82, 22)
      ..lineTo(82, 48)
      ..cubicTo(82, 69, 68, 83, 50, 91)
      ..cubicTo(32, 83, 18, 69, 18, 48)
      ..lineTo(18, 22)
      ..close();
    canvas.drawPath(shield, Paint()..color = _ink);
    final m = Path()
      ..moveTo(33, 64)
      ..lineTo(33, 36)
      ..lineTo(50, 53)
      ..lineTo(67, 36)
      ..lineTo(67, 64);
    canvas.drawPath(
      m,
      Paint()
        ..color = _mint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
