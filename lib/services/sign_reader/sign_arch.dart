import 'dart:ui';

/// Where signs are looked for: an arch along the edges of the picture, right, above and
/// left. The road in the middle is left out, with the lorry in front. What is drawn while
/// the camera is aligned and what is read are the same numbers.
///
/// The numbers are measured from the end of the road, which belongs in the middle of the
/// whole picture: [down] in shares of its height, all others of its long side.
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

  /// Where the end of the road belongs, in shares of the height of what is given.
  static const roadEnd = .5 / given;

  static const numbers = [side, up, down, gapSide, gapUp];

  /// The outer edge and the free middle in shares of an upright picture of the camera
  /// that is [width] x [height] pixels large.
  static ({Rect outer, Rect gap}) of(double width, double height) {
    final whole = height / given, long = width > whole ? width : whole;
    Rect at(double side, double up) => Rect.fromLTRB(
      (.5 - side * long / width).clamp(0, 1),
      ((whole / 2 - up * long) / height).clamp(0, 1),
      (.5 + side * long / width).clamp(0, 1),
      1,
    );
    return (outer: at(side, up), gap: at(gapSide, gapUp));
  }
}
