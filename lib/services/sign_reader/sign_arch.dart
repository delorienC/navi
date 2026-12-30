import 'dart:ui';

/// Where signs are looked for: an arch over the road, right, above and left. The road
/// in the middle is left out, with the lorry in front. What is drawn while the camera
/// is aligned and what is read are the same numbers.
///
/// All numbers are shares of the long side of the whole picture, measured from the end
/// of the road, which belongs in the middle of the whole picture. With a usual back
/// camera .07 is 230 pixels: a sign beside the road leaves the middle some 45 m ahead.
abstract final class SignArch {
  /// How far the arch reaches to each side, up and down.
  static const side = .37, up = .2, down = .06;

  /// The free middle: half its width, and how far it reaches up.
  static const gapSide = .07, gapUp = .075;

  /// The share of the whole upright picture that the camera gives, from its top.
  static const given = .6;

  static const numbers = [side, up, down, gapSide, gapUp];

  /// The outer edge and the free middle in shares of an upright picture of the camera
  /// that is [width] x [height] pixels large.
  static ({Rect outer, Rect gap}) of(double width, double height) {
    final whole = height / given, long = width > whole ? width : whole;
    Rect at(double side, double up, double down) => Rect.fromLTRB(
      (.5 - side * long / width).clamp(0, 1),
      ((whole / 2 - up * long) / height).clamp(0, 1),
      (.5 + side * long / width).clamp(0, 1),
      ((whole / 2 + down * long) / height).clamp(0, 1),
    );
    return (outer: at(side, up, down), gap: at(gapSide, gapUp, down));
  }
}
