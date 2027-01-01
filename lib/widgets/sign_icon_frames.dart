import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts_screen.dart';
import 'palette.dart';

/// Shapes and boards of the signs, all in a field of 100 x 100 units.
const signBlue = Color(0xFF15539E);

Paint fill(Color color) => Paint()..color = color;

Paint stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

Path polygon(List<(double, double)> points) => Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], true);

Path circle(double radius) => Path()..addOval(Rect.fromCircle(center: const Offset(50, 50), radius: radius));

RRect rounded(double left, double top, double width, double height, double radius) =>
    RRect.fromRectAndRadius(Rect.fromLTWH(left, top, width, height), Radius.circular(radius));

void _board(Canvas canvas, Path shape, Color color) {
  canvas.drawShadow(shape, Colors.black, 2.5, false);
  canvas.drawPath(shape, fill(color));
}

void paintLetter(Canvas canvas, String text, Offset center, double size, Color color) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontSize: size, height: 1, fontWeight: FontWeight.w800, color: color),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  // A wide word shrinks to stay on the sign.
  final fit = math.min(1.0, 86 / painter.width);
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(fit);
  painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  canvas.restore();
  painter.dispose();
}

/// The thin black bars across an ended sign.
void paintEndBars(Canvas canvas, Path clip, [Color color = ink]) {
  canvas.save();
  canvas.clipPath(clip);
  for (final shift in [-12.0, -6.0, 0.0, 6.0, 12.0]) {
    canvas.drawLine(Offset(shift, 100 + shift), Offset(100 + shift, shift), stroke(color, 2.6));
  }
  canvas.restore();
}

/// The sign that lifts a limit and all bans: a grey rim and five thin bars.
void paintLift(Canvas canvas, {Color rim = neutralGrey, double rimWidth = 7.8, Color bars = ink}) {
  canvas.drawPath(circle(50 - rimWidth / 2), stroke(rim, rimWidth));
  paintEndBars(canvas, circle(50 - rimWidth), bars);
}

void paintAllEnd(Canvas canvas) {
  _board(canvas, circle(49), Colors.white);
  paintLift(canvas);
}

/// The red bar across an ended blue board.
void paintRedBar(Canvas canvas) => canvas.drawLine(const Offset(14, 86), const Offset(86, 14), stroke(hazardRed, 9));

void paintDiamond(Canvas canvas, {required bool ended}) {
  Path diamond(double r) => polygon([(50, 50 - r), (50 + r, 50), (50, 50 + r), (50 - r, 50)]);
  _board(canvas, diamond(49), Colors.white);
  canvas.drawPath(diamond(45), stroke(ink, 1.6));
  canvas.drawPath(diamond(34), fill(townYellow));
  canvas.drawPath(diamond(34), stroke(ink, 1.6));
  if (ended) paintEndBars(canvas, diamond(45));
}

/// The white rim of a triangle, with round corners like the real signs.
void _rim(Canvas canvas, Path shape) {
  _board(canvas, shape, Colors.white);
  canvas.drawPath(shape, stroke(Colors.white, 9));
}

void paintWarningTriangle(Canvas canvas) {
  _rim(canvas, polygon([(50, 9), (94, 87), (6, 87)]));
  canvas.drawPath(polygon([(50, 12), (91, 85.5), (9, 85.5)]), stroke(hazardRed, 9));
}

void paintGiveWay(Canvas canvas) {
  _rim(canvas, polygon([(7, 13), (93, 13), (50, 90)]));
  canvas.drawPath(polygon([(11, 15.5), (89, 15.5), (50, 85)]), stroke(hazardRed, 10));
}

void paintStop(Canvas canvas) {
  Path octagon(double r) => polygon([
    for (var i = 0; i < 8; i++)
      (50 + r * math.cos(math.pi / 8 + i * math.pi / 4), 50 + r * math.sin(math.pi / 8 + i * math.pi / 4)),
  ]);
  _board(canvas, octagon(52), Colors.white);
  canvas.drawPath(octagon(47), fill(hazardRed));
  paintLetter(canvas, ScreenTexts.stop, const Offset(50, 50), 34, Colors.white);
}

/// The round prohibition sign: a ring around white.
void paintRing(Canvas canvas, {required Color ring}) {
  _board(canvas, circle(48), Colors.white);
  canvas.drawCircle(const Offset(50, 50), 41, stroke(ring, 10));
}

void paintNoEntry(Canvas canvas) {
  _board(canvas, circle(48), Colors.white);
  canvas.drawPath(circle(45), fill(hazardRed));
  canvas.drawRect(const Rect.fromLTWH(17, 42, 66, 16), fill(Colors.white));
}

void paintBlueDisc(Canvas canvas) {
  _board(canvas, circle(48), Colors.white);
  canvas.drawPath(circle(44), fill(signBlue));
}

/// A blue board with a white rim; [rect] for the ones that are not square.
void paintBlueBoard(Canvas canvas, [Rect rect = const Rect.fromLTWH(3, 3, 94, 94)]) {
  _board(canvas, Path()..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(9))), Colors.white);
  canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(3.5), const Radius.circular(6)), fill(signBlue));
}

void paintParking(Canvas canvas) {
  paintBlueBoard(canvas);
  paintLetter(canvas, 'P', const Offset(50, 50), 68, Colors.white);
}

void paintZone(Canvas canvas, {required bool ended}) {
  final board = Path()..addRRect(rounded(5, 2, 90, 96, 8));
  _board(canvas, board, Colors.white);
  canvas.drawPath(board, stroke(ink, 1.5));
  final color = ended ? neutralGrey : ink;
  canvas.drawCircle(const Offset(50, 37), 26, stroke(ended ? neutralGrey : hazardRed, 7));
  paintLetter(canvas, '30', const Offset(50, 37), 32, color);
  paintLetter(canvas, ScreenTexts.zone, const Offset(50, 81), 22, color);
  if (ended) paintEndBars(canvas, board);
}

void paintOneWay(Canvas canvas) {
  paintBlueBoard(canvas, const Rect.fromLTWH(1, 27, 98, 46));
  canvas.drawPath(polygon([(10, 43), (62, 43), (62, 34), (91, 50), (62, 66), (62, 57), (10, 57)]), fill(Colors.white));
}
