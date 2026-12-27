import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A roundabout seen from the driver: in from below, the way driven round it
/// and an arrow to where the route leaves. Without a known
/// [angle] (0 is straight on, right is positive) only the ring, no arrow.
class RoundaboutSymbol extends StatelessWidget {
  final double size;
  final Color color;
  final double? angle;

  /// The number of the exit, in the ring; only where there is room.
  final int? exit;
  const RoundaboutSymbol({super.key, required this.size, required this.color, this.angle, this.exit});

  static const _leastForNumber = 40.0;

  /// The directions drawn are 45 degrees apart; back the way one came is drawn
  /// a little beside the way in.
  static double? drawn(double? angle) {
    if (angle == null) return null;
    final steps = (angle / 45).round();
    return steps.abs() >= 4 ? -150 : steps * 45.0;
  }

  @override
  Widget build(BuildContext context) {
    final number = size >= _leastForNumber && exit != null && exit! > 0 ? '$exit' : null;
    return CustomPaint(
      size: Size.square(size),
      painter: _RoundaboutPainter(color, drawn(angle)),
      child: SizedBox.square(
        dimension: size,
        child: number == null
            ? null
            : Align(
                alignment: const Alignment(0, -.1),
                child: Text(
                  number,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: color,
                    fontSize: size >= 48 ? 14 : 12,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
      ),
    );
  }
}

class _RoundaboutPainter extends CustomPainter {
  final Color color;
  final double? angle;
  const _RoundaboutPainter(this.color, this.angle);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide, r = .28 * s;
    final middle = Offset(.5 * s, .45 * s);
    final ring = Rect.fromCircle(center: middle, radius: r);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = .11 * s;
    final a = angle;
    // On its own layer, so that the ring does not shine through the way.
    final pale = Paint()
      ..color = a == null ? color : color.withValues(alpha: color.a * .4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .11 * s;
    canvas.drawCircle(middle, r, pale);
    canvas.drawLine(middle + Offset(0, r), Offset(.5 * s, .94 * s), line);
    if (a == null) return;
    // Against the clock from the way in (below) to the way out.
    canvas.drawArc(ring, math.pi / 2, -(180 - a) * math.pi / 180, false, line);
    final way = Offset(math.sin(a * math.pi / 180), -math.cos(a * math.pi / 180));
    final side = Offset(-way.dy, way.dx);
    final tip = middle + way * (.5 * s), base = middle + way * (.34 * s);
    canvas.drawLine(middle + way * r, base, line);
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo((base + side * (.13 * s)).dx, (base + side * (.13 * s)).dy)
        ..lineTo((base - side * (.13 * s)).dx, (base - side * (.13 * s)).dy)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_RoundaboutPainter old) => old.color != color || old.angle != angle;
}
