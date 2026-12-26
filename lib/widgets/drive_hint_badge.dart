import 'curve_symbol.dart';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'breathe.dart';
import 'palette.dart';

/// Which drive hint to show; the brake hint wins over the curve hint.
enum DriveHint { curve, brake }

DriveHint? driveHintOf({required bool curve, required bool brake}) =>
    brake ? DriveHint.brake : (curve ? DriveHint.curve : null);

/// The round badge for a drive hint (layout by Susi): red with the hazard
/// triangle after full braking, pulsing like the hazard lights; amber with a
/// curve and an arrow down ("less gas") in a fast curve, calm. It is not
/// operated, so it lets taps through to the map.
class DriveHintBadge extends StatelessWidget {
  final DriveHint hint;
  final double size;

  /// False in the legend: there the badge only explains, it does not pulse.
  final bool pulse;

  const DriveHintBadge({super.key, required this.hint, this.size = 64, this.pulse = true});

  @override
  Widget build(BuildContext context) {
    final brake = hint == DriveHint.brake;
    final badge = Material(
      elevation: 4,
      shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 3)),
      color: brake ? hazardRed : warnAmber,
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: brake
              ? HazardSymbol(size: size * 0.62, color: Colors.white)
              : CurveLessGasSymbol(size: size * 0.62),
        ),
      ),
    );
    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        label: brake ? Texts.brakeHintLabel : Texts.curveHintLabel,
        excludeSemantics: true,
        child: brake && pulse ? Breathe(active: true, low: 0.5, child: badge) : badge,
      ),
    );
  }
}

/// Curve with an arrow down: "take a little gas off".
class CurveLessGasSymbol extends StatelessWidget {
  final double size;

  const CurveLessGasSymbol({super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(children: [
        Align(
          alignment: Alignment.topLeft,
          child: CurveSymbol(size: size * 0.75, color: ink),
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: Icon(Icons.arrow_downward, size: size * 0.5, color: ink),
        ),
      ]),
    );
  }
}

/// The hazard light button: a triangle inside a triangle.
class HazardSymbol extends StatelessWidget {
  final double size;
  final Color color;

  const HazardSymbol({super.key, required this.size, required this.color});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _HazardPainter(color));
}

class _HazardPainter extends CustomPainter {
  final Color color;

  const _HazardPainter(this.color);

  Path _triangle(Offset c, double r) {
    Offset at(double deg) {
      final a = deg * math.pi / 180;
      return c + Offset(math.cos(a), math.sin(a)) * r;
    }

    return Path()
      ..addPolygon([at(-90), at(30), at(150)], true);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * 0.58);
    final r = size.width * 0.5;
    canvas.drawPath(
        _triangle(c, r),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = size.width * 0.12);
    canvas.drawPath(
        _triangle(c, r * 0.42),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = size.width * 0.06);
  }

  @override
  bool shouldRepaint(_HazardPainter old) => old.color != color;
}
