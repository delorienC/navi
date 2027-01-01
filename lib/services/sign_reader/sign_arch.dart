import 'dart:math' as math;
import 'dart:ui';

/// Where the end of the road lies too close to an edge of the picture.
enum RoadOff { left, right, above, below }

/// Where signs are looked for: an arch along the edges of the picture, right, above and
/// left. The road in the middle is left out, with the lorry in front. What is drawn while
/// the camera is aligned and what is read are the same numbers.
///
/// The numbers are measured from the middle of the whole picture: [down] in shares of its
/// height, all others of its long side. There the end of the road belongs, unless the
/// driver has shown another place: [Offset] `end` says how far to the right and down of
/// the middle it is, in shares of the long side. The free middle moves with it.
abstract final class SignArch {
  /// The share of the whole upright picture that the camera gives, from its top.
  static const given = .6;

  /// How far the arch reaches to each side, up and down: to the edges of what is given.
  static const side = .5, up = .5, down = given - .5;

  /// The free middle, round at the top and open at the bottom: half its width, and how
  /// far it reaches up. With a usual back camera .1225 is 400 pixels: a sign 4 m beside
  /// the car leaves the middle some 24 m ahead, a second before it is out of view at
  /// 50 km/h. Were the middle half of the picture wide, half a second would be left.
  static const gapSide = .1225, gapUp = .276;

  /// So much must be left between the end of the road and the edge beside it: a sign 4 m
  /// beside the car is then in view until some 13 m before it, .8 seconds at 50 km/h
  /// after it has left the free middle.
  static const beside = .22;

  /// And so much (shares of the height) below it.
  static const below = .02;

  /// For the reader, see archOf in sign_reader.cpp.
  static List<double> numbers([Offset end = Offset.zero]) => [side, up, down, gapSide, gapUp, end.dx, end.dy];

  /// The height of the whole picture and its long side, of which the camera gives a part
  /// that is [width] x [height] large.
  static ({double whole, double long}) _size(double width, double height) =>
      (whole: height / given, long: math.max(width, height / given));

  /// The outer edge, the free middle and the end of the road in shares of an upright
  /// picture of the camera that is [width] x [height] pixels large.
  static ({Rect outer, Rect gap, Offset road}) of(double width, double height, [Offset end = Offset.zero]) {
    final (:whole, :long) = _size(width, height);
    Rect at(double side, double up, Offset by) => Rect.fromLTRB(
      (.5 + (by.dx - side) * long / width).clamp(0, 1),
      ((whole / 2 + (by.dy - up) * long) / height).clamp(0, 1),
      (.5 + (by.dx + side) * long / width).clamp(0, 1),
      1,
    );
    return (
      outer: at(side, up, Offset.zero),
      gap: at(gapSide, gapUp, end),
      road: Offset(.5 + end.dx * long / width, (whole / 2 + end.dy * long) / height),
    );
  }

  /// The end of the road where the driver has shown it: [at], in shares of the upright
  /// picture. Too close to an edge it stays as near as it may be, and [off] tells where.
  static ({Offset end, RoadOff? off}) endAt(Offset at, double width, double height) {
    final (:whole, :long) = _size(width, height);
    return within(Offset((at.dx - .5) * width / long, (at.dy * height - whole / 2) / long), width, height);
  }

  /// The same for an [end] of the road that is known already.
  static ({Offset end, RoadOff? off}) within(Offset wanted, double width, double height) {
    final (:whole, :long) = _size(width, height);
    final Offset(dx: x, dy: y) = wanted;
    final aside = math.max(0.0, width / 2 / long - beside);
    final highest = gapUp - whole / 2 / long, lowest = (down - below) * whole / long;
    final end = Offset(x.clamp(-aside, aside), y.clamp(highest, lowest));
    final off = x < -aside
        ? RoadOff.left
        : x > aside
        ? RoadOff.right
        : y < highest
        ? RoadOff.above
        : y > lowest
        ? RoadOff.below
        : null;
    return (end: end, off: off);
  }

  /// [share] of an upright picture as a share of the picture that has to be turned
  /// clockwise by [turns] quarters until it is upright, and back.
  static Offset lying(Offset share, int turns) => switch (turns % 4) {
    1 => Offset(share.dy, 1 - share.dx),
    2 => Offset(1 - share.dx, 1 - share.dy),
    3 => Offset(1 - share.dy, share.dx),
    _ => share,
  };
  static Offset upright(Offset share, int turns) => lying(share, 4 - turns % 4);
}
