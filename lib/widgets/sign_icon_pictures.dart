import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts_game.dart';
import 'palette.dart';
import 'sign_icon_frames.dart';

export 'sign_icon_frames.dart';

/// The pictures on the signs, in the same field of 100 x 100 units. Those of
/// the warning triangle stand between y = 30 and y = 80.
void paintPriorityArrow(Canvas canvas) {
  canvas.drawPath(polygon([(50, 30), (59, 45), (54, 45), (54, 78), (46, 78), (46, 45), (41, 45)]), fill(ink));
  canvas.drawRect(const Rect.fromLTWH(32, 60, 36, 6), fill(ink));
}

void paintCross(Canvas canvas) {
  final line = stroke(ink, 8)..strokeCap = StrokeCap.butt;
  canvas.drawLine(const Offset(36, 50), const Offset(64, 78), line);
  canvas.drawLine(const Offset(64, 50), const Offset(36, 78), line);
}

void paintLights(Canvas canvas) {
  canvas.drawRRect(rounded(40, 33, 20, 48, 5), fill(ink));
  canvas.drawCircle(const Offset(50, 42), 6, fill(const Color(0xFFFF3B30)));
  canvas.drawCircle(const Offset(50, 57), 6, fill(const Color(0xFFFFCC00)));
  canvas.drawCircle(const Offset(50, 72), 6, fill(const Color(0xFF34C759)));
}

/// The traffic light itself, not the warning of one: an upright dark housing
/// with a white rim and no triangle, over the whole height of the sign.
void paintLightItself(Canvas canvas) {
  canvas.drawRRect(rounded(25, 0, 50, 100, 14), fill(Colors.white));
  canvas.drawRRect(rounded(28, 3, 44, 94, 11), fill(ink));
  canvas.drawCircle(const Offset(50, 20), 13, fill(const Color(0xFFFF3B30)));
  canvas.drawCircle(const Offset(50, 50), 13, fill(const Color(0xFFFFCC00)));
  canvas.drawCircle(const Offset(50, 80), 13, fill(const Color(0xFF34C759)));
}

void paintRoundabout(Canvas canvas) {
  paintBlueDisc(canvas);
  const c = Offset(50, 50);
  const r = 23.0;
  const sweep = -1.35; // counter-clockwise, as one drives in a German roundabout
  for (var i = 0; i < 3; i++) {
    final start = -math.pi / 2 - i * 2 * math.pi / 3;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      start,
      sweep,
      false,
      stroke(Colors.white, 9)..strokeCap = StrokeCap.butt,
    );
    final end = start + sweep;
    final out = Offset(math.cos(end), math.sin(end));
    final ahead = Offset(math.sin(end), -math.cos(end));
    final base = c + out * r;
    final tip = base + ahead * 13;
    canvas.drawPath(Path()..addPolygon([base + out * 10, tip, base - out * 10], true), fill(Colors.white));
  }
}

/// A line through the points, each given relative to [origin] in units of [s].
Path _through(Offset origin, double s, List<(double, double)> points) =>
    Path()..addPolygon([for (final (x, y) in points) origin + Offset(x * s, y * s)], false);

/// A walking figure, [s] units high from the head to the feet.
void paintFigure(Canvas canvas, Offset head, double s, Color color) {
  canvas.drawCircle(head, s * 0.11, fill(color));
  final body = stroke(color, s * 0.13);
  canvas.drawPath(_through(head, s, [(0, .2), (-.05, .52), (-.27, .88)]), body);
  canvas.drawPath(_through(head, s, [(-.05, .52), (.2, .68), (.24, .9)]), body);
  canvas.drawPath(_through(head, s, [(-.25, .42), (0, .24), (.23, .4)]), stroke(color, s * 0.09));
}

void paintCrossing(Canvas canvas) {
  paintBlueBoard(canvas);
  canvas.drawPath(polygon([(50, 10), (91, 84), (9, 84)]), fill(Colors.white));
  paintFigure(canvas, const Offset(51, 33), 38, ink);
  for (final x in const <double>[24, 40, 56, 72]) {
    canvas.drawPath(polygon([(x, 72), (x + 8, 72), (x + 6, 81), (x - 2, 81)]), fill(ink));
  }
}

void paintChildren(Canvas canvas) {
  paintFigure(canvas, const Offset(42, 45), 36, ink);
  paintFigure(canvas, const Offset(64, 56), 26, ink);
}

/// A leaping stag, facing left.
void paintDeer(Canvas canvas) {
  canvas.drawPath(
    polygon([
      (30, 52),
      (36, 47),
      (42, 50),
      (45, 60),
      (62, 58),
      (72, 62),
      (70, 68),
      (55, 70),
      (42, 68),
      (37, 56),
      (31, 57),
    ]),
    fill(ink),
  );
  void line(List<(double, double)> points, double width) =>
      canvas.drawPath(_through(Offset.zero, 1, points), stroke(ink, width));
  line([(45, 66), (34, 70), (28, 79)], 3.6);
  line([(49, 68), (42, 74), (36, 80)], 3.6);
  line([(67, 65), (72, 73), (70, 80)], 3.6);
  line([(70, 63), (78, 70), (80, 78)], 3.6);
  line([(37, 48), (40, 37), (48, 33)], 2.6);
  line([(40, 40), (34, 34)], 2.6);
  line([(43, 36), (42, 30)], 2.6);
}

/// A steam engine, as on the sign for a level crossing.
void paintTrain(Canvas canvas) {
  for (final box in const [
    Rect.fromLTWH(30, 57, 26, 14),
    Rect.fromLTWH(56, 46, 15, 25),
    Rect.fromLTWH(34, 46, 7, 11),
  ]) {
    canvas.drawRect(box, fill(ink));
  }
  canvas.drawRect(const Rect.fromLTWH(59.5, 50, 8, 7), fill(Colors.white));
  canvas.drawCircle(const Offset(48, 56), 4, fill(ink));
  canvas.drawPath(polygon([(30, 62), (30, 75), (22, 75)]), fill(ink));
  for (final x in const <double>[37, 50, 64]) {
    canvas.drawCircle(Offset(x, 74), 5.5, fill(ink));
    canvas.drawCircle(Offset(x, 74), 1.8, fill(Colors.white));
  }
}

/// A bend to the right.
void paintCurve(Canvas canvas) {
  canvas.drawPath(
    Path()
      ..moveTo(44, 79)
      ..lineTo(44, 66)
      ..quadraticBezierTo(44, 58, 52, 52)
      ..lineTo(56, 49),
    stroke(ink, 8.5)..strokeCap = StrokeCap.butt,
  );
  canvas.drawPath(polygon([(50, 40), (66, 40), (63, 57)]), fill(ink));
}

void paintSnowflake(Canvas canvas) {
  const c = Offset(50, 60);
  final line = stroke(ink, 3.4);
  for (var i = 0; i < 6; i++) {
    final a = i * math.pi / 3 - math.pi / 2;
    final dir = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(c, c + dir * 20, line);
    for (final turn in [-0.8, 0.8]) {
      final from = c + dir * 12;
      canvas.drawLine(from, from + Offset(math.cos(a + turn), math.sin(a + turn)) * 7, line);
    }
  }
}

/// A wedge that rises or falls in driving direction.
void paintSlope(Canvas canvas, {required bool up}) {
  canvas.drawPath(polygon(up ? [(24, 79), (76, 79), (76, 52)] : [(24, 52), (24, 79), (76, 79)]), fill(ink));
  paintLetter(canvas, '%', Offset(up ? 43 : 57, 49), 19, ink);
}

void _car(Canvas canvas, double x, Color color) {
  canvas.drawPath(polygon([(x + 5, 40), (x + 19, 40), (x + 22, 51), (x + 2, 51)]), fill(color));
  canvas.drawRRect(rounded(x, 49, 24, 13, 4), fill(color));
  canvas.drawRect(Rect.fromLTWH(x + 2, 61, 5, 6), fill(color));
  canvas.drawRect(Rect.fromLTWH(x + 17, 61, 5, 6), fill(color));
  canvas.drawPath(polygon([(x + 7, 43), (x + 17, 43), (x + 19, 49), (x + 5, 49)]), fill(Colors.white));
}

/// A lorry seen from the side.
void _truck(Canvas canvas, double x, Color color) {
  canvas.drawRRect(rounded(x, 37, 19, 24, 2), fill(color));
  canvas.drawPath(polygon([(x + 20, 45), (x + 26, 45), (x + 29, 53), (x + 29, 61), (x + 20, 61)]), fill(color));
  for (final wheel in [x + 6, x + 23]) {
    canvas.drawCircle(Offset(wheel, 63), 4, fill(color));
    canvas.drawCircle(Offset(wheel, 63), 1.4, fill(Colors.white));
  }
}

/// [truck]: the sign for lorries, with a lorry in the place of the red car.
void paintOvertaking(Canvas canvas, {required bool ended, bool truck = false}) {
  paintRing(canvas, ring: ended ? neutralGrey : hazardRed);
  final left = ended ? const Color(0xFFBDC1C6) : hazardRed;
  truck ? _truck(canvas, 19, left) : _car(canvas, 22, left);
  _car(canvas, 54, ended ? neutralGrey : ink);
  if (ended) paintEndBars(canvas, circle(46));
}

/// Two lanes running into the distance and the bridge across them.
void paintMotorway(Canvas canvas, {required bool ended}) {
  paintBlueBoard(canvas, const Rect.fromLTWH(7, 2, 86, 96));
  final white = fill(Colors.white);
  canvas.drawPath(polygon([(17, 88), (38, 22), (45, 22), (42, 88)]), white);
  canvas.drawPath(polygon([(83, 88), (62, 22), (55, 22), (58, 88)]), white);
  canvas.drawRect(const Rect.fromLTWH(14, 34, 72, 9), white);
  canvas.drawRect(const Rect.fromLTWH(22, 43, 6, 14), white);
  canvas.drawRect(const Rect.fromLTWH(72, 43, 6, 14), white);
  if (ended) paintRedBar(canvas);
}

/// A car seen from the front.
void paintExpressway(Canvas canvas, {required bool ended}) {
  paintBlueBoard(canvas);
  final white = fill(Colors.white);
  canvas.drawPath(polygon([(31, 28), (69, 28), (77, 49), (23, 49)]), white);
  canvas.drawRRect(rounded(18, 47, 64, 24, 7), white);
  canvas.drawRect(const Rect.fromLTWH(23, 68, 11, 10), white);
  canvas.drawRect(const Rect.fromLTWH(66, 68, 11, 10), white);
  canvas.drawPath(polygon([(35, 33), (65, 33), (70, 47), (30, 47)]), fill(signBlue));
  canvas.drawCircle(const Offset(29, 58), 4.5, fill(signBlue));
  canvas.drawCircle(const Offset(71, 58), 4.5, fill(signBlue));
  if (ended) paintRedBar(canvas);
}

/// House, grown-up, child with ball and a car in front.
void paintCalmArea(Canvas canvas, {required bool ended}) {
  paintBlueBoard(canvas, const Rect.fromLTWH(1, 17, 98, 66));
  final white = fill(Colors.white);
  canvas.drawPath(polygon([(9, 41), (21, 29), (33, 41), (30, 41), (30, 54), (12, 54), (12, 41)]), white);
  paintFigure(canvas, const Offset(51, 31), 37, Colors.white);
  paintFigure(canvas, const Offset(73, 43), 25, Colors.white);
  canvas.drawCircle(const Offset(88, 61), 4.5, white);
  canvas.drawRRect(rounded(10, 64, 26, 9, 3), white);
  canvas.drawRect(const Rect.fromLTWH(15, 59, 14, 6), white);
  if (ended) paintRedBar(canvas);
}

/// The petrol pump in a white field.
void paintFuel(Canvas canvas) {
  paintBlueBoard(canvas);
  canvas.drawRRect(rounded(17, 17, 66, 66, 3), fill(Colors.white));
  canvas.drawRRect(rounded(30, 28, 27, 47, 3), fill(ink));
  canvas.drawRect(const Rect.fromLTWH(34, 33, 19, 13), fill(Colors.white));
  canvas.drawRect(const Rect.fromLTWH(26, 72, 35, 5), fill(ink));
  canvas.drawPath(
    _through(Offset.zero, 1, [(57, 55), (65, 57), (66, 66), (72, 66), (72, 40), (64, 31)]),
    stroke(ink, 3.6),
  );
}

/// The changeable display over the motorway: a dark board with its name and
/// no value, so no limit can be read from it. [named]: false where the
/// words would be too small to read.
void paintDigitalSign(Canvas canvas, {required bool named}) {
  final board = Path()..addRRect(rounded(2, 14, 96, 72, 8));
  canvas.drawShadow(board, Colors.black, 2.5, false);
  canvas.drawPath(board, fill(const Color(0xFF111111)));
  canvas.drawPath(board, stroke(const Color(0xFFD0D0D0), 4));
  if (!named) return;
  final (first, second) = GameTexts.digitalSignLines;
  paintLetter(canvas, first, const Offset(50, 39), 20, Colors.white);
  paintLetter(canvas, second, const Offset(50, 63), 20, Colors.white);
}
