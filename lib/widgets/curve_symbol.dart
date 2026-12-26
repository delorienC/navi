import 'package:flutter/widgets.dart';

/// A winding road without a tip: the side of the curve is not known, so it
/// must not point to one (Susi).
class CurveSymbol extends StatelessWidget {
  final double size;
  final Color color;
  const CurveSymbol({super.key, required this.size, required this.color});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _CurvePainter(color));
}

class _CurvePainter extends CustomPainter {
  final Color color;
  const _CurvePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.drawPath(
      Path()
        ..moveTo(.32 * s, .88 * s)
        ..cubicTo(.32 * s, .5 * s, .68 * s, .5 * s, .68 * s, .12 * s),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = .11 * s,
    );
  }

  @override
  bool shouldRepaint(_CurvePainter old) => old.color != color;
}
