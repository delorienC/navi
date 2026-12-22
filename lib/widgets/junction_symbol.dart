import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// The warning sign "Kreuzung oder Einmündung" (Zeichen 102): a triangle with
/// a red border, white ground and a black cross, the upright bar stronger.
class JunctionSymbol extends StatelessWidget {
  final double size;

  const JunctionSymbol({super.key, this.size = 28});

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(size: Size(size, size), painter: _JunctionPainter()));
}

class _JunctionPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final tri = Path()
      ..moveTo(w / 2, h * 0.04)
      ..lineTo(w * 0.97, h * 0.92)
      ..lineTo(w * 0.03, h * 0.92)
      ..close();
    canvas.drawPath(tri, Paint()..color = Colors.white);
    canvas.drawPath(
        tri,
        Paint()
          ..color = hazardRed
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.12
          ..strokeJoin = StrokeJoin.round);
    final black = Paint()..color = ink;
    canvas.drawRect(Rect.fromLTWH(w * 0.455, h * 0.28, w * 0.09, h * 0.52), black); // upright, strong
    canvas.drawRect(Rect.fromLTWH(w * 0.30, h * 0.53, w * 0.40, h * 0.06), black);
  }

  @override
  bool shouldRepaint(_JunctionPainter old) => false;
}
