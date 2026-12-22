import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// The general sign of a town (no place name): a yellow rounded board, 4:3,
/// black border, the town symbol. [ended] crosses it with a red bar. [width]
/// is the width; the height is three quarters of it (Susi).
class TownSign extends StatelessWidget {
  final double width;
  final bool ended;

  const TownSign({super.key, required this.width, this.ended = false});

  @override
  Widget build(BuildContext context) {
    final height = width * 0.75;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: townYellow,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ink, width: (width * 0.07).clamp(1.5, 3)),
              boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black38)],
            ),
            child: SizedBox.expand(
              child: Icon(Icons.location_city, color: ink, size: height * 0.55),
            ),
          ),
          if (ended)
            CustomPaint(size: Size(width, height), painter: _BarPainter(width * 0.1)),
        ],
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  final double thickness;
  const _BarPainter(this.thickness);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(size.width * 0.08, size.height * 0.92),
      Offset(size.width * 0.92, size.height * 0.08),
      Paint()
        ..color = hazardRed
        ..strokeWidth = thickness
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.thickness != thickness;
}
