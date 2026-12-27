import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts_screen.dart';
import 'palette.dart';
import 'sign_icon_pictures.dart';

/// More pictures on the signs, in the same field of 100 x 100 units.

/// The mirror image of [paint]: the left one of a pair.
void Function(Canvas) mirrored(void Function(Canvas) paint) => (canvas) {
      canvas.save();
      canvas.translate(100, 0);
      canvas.scale(-1, 1);
      paint(canvas);
      canvas.restore();
    };

Path _line(List<(double, double)> points) =>
    Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], false);

Paint _thick(double width) => stroke(ink, width)..strokeCap = StrokeCap.butt;

/// A car and the trace of its skid.
void paintSkid(Canvas canvas) {
  canvas.save();
  canvas.translate(50, 48);
  canvas.rotate(0.2);
  canvas.drawPath(polygon([(-8, -14), (8, -14), (12, -4), (-12, -4)]), fill(ink));
  canvas.drawRRect(rounded(-15, -5, 30, 12, 3), fill(ink));
  canvas.drawRect(const Rect.fromLTWH(-12, 6, 6, 5), fill(ink));
  canvas.drawRect(const Rect.fromLTWH(6, 6, 6, 5), fill(ink));
  canvas.drawPath(polygon([(-6, -11.5), (6, -11.5), (8, -5.5), (-8, -5.5)]), fill(Colors.white));
  canvas.restore();
  for (final x in const <double>[32, 52]) {
    canvas.drawPath(
        Path()
          ..moveTo(x + 6, 64)
          ..cubicTo(x + 18, 68, x - 6, 71, x + 2, 74)
          ..cubicTo(x + 8, 77, x + 12, 77, x + 10, 80),
        stroke(ink, 3.4));
  }
}

void paintDanger(Canvas canvas) {
  canvas.drawPath(polygon([(44.5, 31), (55.5, 31), (53, 64), (47, 64)]), fill(ink));
  canvas.drawCircle(const Offset(50, 74), 5.6, fill(ink));
}

/// A rock face on the right, stones falling from it.
void paintRockfall(Canvas canvas) {
  canvas.drawPath(polygon([(55, 32), (62, 44), (60, 52), (67, 60), (66, 70), (76, 80), (82, 80), (58, 36)]), fill(ink));
  canvas.drawPath(polygon([(57, 36), (81, 80), (70, 80), (62, 66), (60, 54), (56, 46)]), fill(ink));
  for (final (x, y, r) in const [(47.0, 47.0, 4.6), (40.0, 58.0, 4.2), (50.0, 62.0, 5.2), (33.0, 72.0, 5.6), (46.0, 75.0, 4.6)]) {
    canvas.drawPath(
        polygon([for (var i = 0; i < 5; i++) (x + r * math.cos(i * 1.256 + x), y + r * math.sin(i * 1.256 + x))]), fill(ink));
  }
}

void paintOncoming(Canvas canvas) {
  canvas.drawPath(polygon([(37, 46), (44, 46), (44, 65), (50, 65), (40.5, 79), (31, 65), (37, 65)]), fill(ink));
  canvas.drawPath(polygon([(56, 79), (63, 79), (63, 56), (69, 56), (59.5, 40), (50, 56), (56, 56)]), fill(ink));
}

void paintWalker(Canvas canvas) => paintFigure(canvas, const Offset(51, 38), 46, ink);

/// The road narrows from both sides.
void paintNarrow(Canvas canvas) {
  canvas.drawPath(_line([(34, 80), (34, 67), (43, 55), (43, 38)]), _thick(9));
  canvas.drawPath(_line([(66, 80), (66, 67), (57, 55), (57, 38)]), _thick(9));
}

/// The road narrows from the right.
void paintNarrowRight(Canvas canvas) {
  canvas.drawPath(_line([(40, 80), (40, 40)]), _thick(9));
  canvas.drawPath(_line([(66, 80), (66, 67), (56, 55), (56, 38)]), _thick(9));
}

/// The arrow of a bend, wider than the one of plain "Kurve".
void paintBend(Canvas canvas) {
  canvas.drawPath(
      Path()
        ..moveTo(36, 80)
        ..lineTo(36, 72)
        ..quadraticBezierTo(36, 60, 48, 60)
        ..lineTo(53, 60),
      _thick(14));
  canvas.drawPath(polygon([(52, 46), (73, 60), (52, 74)]), fill(ink));
}

/// First right, then left, and on.
void paintDoubleBend(Canvas canvas) {
  canvas.drawPath(_line([(38, 80), (38, 71), (54, 65), (54, 54)]), _thick(14));
  canvas.drawPath(polygon([(41, 56), (54, 36), (67, 56)]), fill(ink));
}

void _small(Canvas canvas, double x, double y, double s) {
  canvas.save();
  canvas.translate(x, y);
  canvas.scale(s);
  canvas.drawPath(polygon([(-7, -9), (7, -9), (10, 0), (-10, 0)]), fill(ink));
  canvas.drawRRect(rounded(-13, -1, 26, 10, 3), fill(ink));
  canvas.drawRect(const Rect.fromLTWH(-11, 8, 5, 5), fill(ink));
  canvas.drawRect(const Rect.fromLTWH(6, 8, 5, 5), fill(ink));
  canvas.drawPath(polygon([(-5, -7), (5, -7), (7, -1.5), (-7, -1.5)]), fill(Colors.white));
  canvas.restore();
}

/// Cars behind each other.
void paintJam(Canvas canvas) {
  _small(canvas, 41, 47, .62);
  _small(canvas, 48, 57.5, .8);
  _small(canvas, 60, 69.5, 1);
}

void paintBumps(Canvas canvas) {
  canvas.drawPath(
      Path()
        ..moveTo(22, 78)
        ..lineTo(22, 70)
        ..lineTo(30, 70)
        ..cubicTo(35, 70, 36, 58, 41, 58)
        ..cubicTo(46, 58, 46, 68, 50, 68)
        ..cubicTo(54, 68, 54, 58, 59, 58)
        ..cubicTo(64, 58, 65, 70, 70, 70)
        ..lineTo(78, 70)
        ..lineTo(78, 78)
        ..close(),
      fill(ink));
}

/// A car throwing up loose stones.
void paintChippings(Canvas canvas) {
  _small(canvas, 40, 61, 1.05);
  canvas.drawRect(const Rect.fromLTWH(22, 76, 56, 3.5), fill(ink));
  for (final (x, y) in const [(57.0, 71.0), (62.0, 65.0), (63.0, 72.0), (68.0, 69.0), (69.0, 61.0), (74.0, 73.0)]) {
    canvas.drawCircle(Offset(x, y), 2.1, fill(ink));
  }
}

void paintNoUTurn(Canvas canvas) {
  paintRing(canvas, ring: hazardRed);
  canvas.drawPath(
      Path()
        ..moveTo(62, 74)
        ..lineTo(62, 45)
        ..arcToPoint(const Offset(40, 45), radius: const Radius.circular(11), clockwise: false)
        ..lineTo(40, 58),
      _thick(10));
  canvas.drawPath(polygon([(28, 56), (52, 56), (40, 73)]), fill(ink));
  canvas.drawLine(const Offset(21, 21), const Offset(79, 79), stroke(hazardRed, 9)..strokeCap = StrokeCap.butt);
}

void paintGreenArrow(Canvas canvas) {
  final board = Path()..addRRect(rounded(3, 3, 94, 94, 6));
  canvas.drawPath(board, fill(Colors.white));
  canvas.drawRRect(rounded(6, 6, 88, 88, 4), fill(const Color(0xFF111111)));
  final arrow = polygon([(14, 41), (50, 41), (36, 19), (53, 19), (87, 50), (53, 81), (36, 81), (50, 59), (14, 59)]);
  canvas.drawPath(arrow, fill(const Color(0xFF0B9444)));
  canvas.drawPath(arrow, stroke(Colors.white, 3));
}

/// The white plate below a sign;
/// [small]: on the map and as a badge; higher there, to be seen.
void _plate(Canvas canvas, {bool small = false}) {
  final top = small ? 14.0 : 22.0, height = 100 - 2 * top;
  final board = Path()..addRRect(rounded(1, top, 98, height, 7));
  canvas.drawShadow(board, Colors.black, 2.5, false);
  canvas.drawPath(board, fill(Colors.white));
  canvas.drawRRect(rounded(4, top + 3, 92, height - 6, 5), stroke(ink, small ? 4 : 2.6));
}

void paintPlateArrow(Canvas canvas) {
  _plate(canvas);
  canvas.drawLine(const Offset(16, 50), const Offset(78, 50), _thick(10));
  canvas.drawPath(_line([(62, 33), (80, 50), (62, 67)]), stroke(ink, 10)..strokeJoin = StrokeJoin.miter);
}

void paintPlateBend(Canvas canvas) {
  _plate(canvas);
  canvas.drawPath(
      Path()
        ..moveTo(28, 70)
        ..lineTo(28, 56)
        ..quadraticBezierTo(28, 45, 40, 45)
        ..lineTo(66, 45),
      _thick(11));
  canvas.drawPath(polygon([(62, 29), (86, 45), (62, 61)]), fill(ink));
}

/// The word; [small], where nobody could read it, the stones.
void paintPlateChippings(Canvas canvas, {bool small = false}) {
  _plate(canvas, small: small);
  if (small) {
    for (final (x, y, r) in const [(28.0, 61.0, 9.0), (50.0, 61.0, 9.0), (72.0, 61.0, 9.0), (39.0, 40.0, 9.0), (61.0, 40.0, 9.0)]) {
      canvas.drawCircle(Offset(x, y), r, fill(ink));
    }
    return;
  }
  paintLetter(canvas, ScreenTexts.loseGravel, const Offset(50, 50), 19, ink);
}

/// The parking disc on its plate; [hours] beside it, if they were said.
/// [small]: only the number of [hours].
void paintParkingDisc(Canvas canvas, {String? hours, bool small = false}) {
  _plate(canvas, small: small);
  final x = hours == null ? 36.0 : 10.0;
  canvas.drawRect(Rect.fromLTWH(x, 30, 28, 40), fill(signBlue));
  canvas.drawArc(Rect.fromCircle(center: Offset(x + 14, 47), radius: 9.5), math.pi, math.pi, true, fill(Colors.white));
  canvas.drawLine(Offset(x + 14, 47), Offset(x + 18, 40), stroke(signBlue, 1.8));
  paintLetter(canvas, 'P', Offset(x + 14, 60), 15, Colors.white);
  if (hours != null) paintLetter(canvas, hours, const Offset(66, 50), small ? 48 : 17, ink);
}
