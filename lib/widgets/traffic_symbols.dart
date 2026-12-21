import 'package:material_ui/material_ui.dart';

import '../traffic_models.dart';
import 'palette.dart';

/// Symbol of a report. The shapes differ (square, triangle, circle) so they
/// can be told apart without seeing colours.
class TrafficSymbol extends StatelessWidget {
  final TrafficKind kind;
  final double size;

  const TrafficSymbol({super.key, required this.kind, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return switch (kind) {
      TrafficKind.roadworks => _triangle(),
      TrafficKind.closure => _closure(),
      _ => _jam(),
    };
  }

  Widget _frame(Widget child) => DecoratedBox(
        decoration: const BoxDecoration(boxShadow: [BoxShadow(blurRadius: 3, color: Colors.black38)]),
        child: child,
      );

  Widget _jam() => _frame(Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: hazardRed,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Icon(Icons.directions_car, color: Colors.white, size: size * 0.6),
      ));

  Widget _closure() => _frame(Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: hazardRedDark,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
        alignment: Alignment.center,
        child: Container(width: size * 0.55, height: size * 0.14, color: Colors.white),
      ));

  Widget _triangle() => SizedBox(
        width: size + 2,
        height: size,
        child: CustomPaint(
          painter: _TrianglePainter(),
          child: Align(
            alignment: const Alignment(0, 0.45),
            child: Icon(Icons.construction, color: ink, size: size * 0.5),
          ),
        ),
      );
}

class _TrianglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 2)
      ..lineTo(size.width - 2, size.height - 3)
      ..lineTo(2, size.height - 3)
      ..close();
    canvas.drawShadow(path, Colors.black, 3, false);
    canvas.drawPath(path, Paint()..color = warnAmber);
    canvas.drawPath(
      path,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TrianglePainter oldDelegate) => false;
}
