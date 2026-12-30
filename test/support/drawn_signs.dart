import 'dart:math';
import 'dart:typed_data';

import 'package:navi/services/sign_reader/camera_frame.dart';

/// Draws road signs for the tests of the sign reader. The digit shapes are
/// deliberately not those of tool/build_sign_digits.py.
typedef Rgb = (int, int, int);

const Rgb red = (200, 20, 30), white = (235, 235, 235), black = (20, 20, 20), sky = (150, 180, 215);

/// The colour at a place, in shares of the sign's radius; null outside.
typedef Face = Rgb? Function(double x, double y);

List<(double, double)> _arc(double cx, double cy, double rx, double ry, double from, double to) => [
  for (var i = 0; i <= 14; i++)
    (cx + rx * cos((from + (to - from) * i / 14) * pi / 180), cy + ry * sin((from + (to - from) * i / 14) * pi / 180)),
];

/// Middle lines in a box of 1 x 1.
final Map<String, List<List<(double, double)>>> _letters = {
  '0': [
    [..._arc(.5, .26, .5, .26, 180, 360), ..._arc(.5, .74, .5, .26, 0, 180), (0, .26)],
  ],
  '1': [
    [(.15, .24), (.7, 0), (.7, 1)],
  ],
  '2': [
    [..._arc(.5, .28, .48, .28, 185, 375), (.04, .9), (.02, 1), (1, 1)],
  ],
  '3': [
    [(.06, .12), ..._arc(.5, .26, .46, .26, 260, 440), (.34, .48)],
    [(.34, .48), ..._arc(.5, .73, .5, .27, 285, 515)],
  ],
  '4': [
    [(.66, 0), (0, .66), (1, .66)],
    [(.7, .3), (.7, 1)],
  ],
  '5': [
    [(.9, 0), (.1, 0), (.06, .44), ..._arc(.48, .69, .5, .31, 228, 500)],
  ],
  '6': [
    [(.82, .03), (.4, .14), (.1, .42), (0, .7), ..._arc(.5, .7, .5, .3, 180, -180)],
  ],
  '7': [
    [(0, 0), (1, 0), (.62, .42), (.42, 1)],
  ],
  '8': [_arc(.5, .24, .42, .24, 0, 360), _arc(.5, .73, .5, .27, 0, 360)],
  '9': [
    [..._arc(.5, .3, .5, .3, 0, 360), (.95, .6), (.6, .9), (.2, .98)],
  ],
  't': [
    [(.4, 0), (.4, .85), (.6, 1), (.9, .95)],
    [(0, .28), (.9, .28)],
  ],
  'm': [
    [(0, 1), (0, .45), (.25, .35), (.5, .5), (.5, 1)],
    [(.5, .5), (.75, .35), (1, .45), (1, 1)],
  ],
};

double _toSegment(double px, double py, (double, double) a, (double, double) b) {
  final dx = b.$1 - a.$1, dy = b.$2 - a.$2, long = dx * dx + dy * dy;
  final t = long == 0 ? 0.0 : (((px - a.$1) * dx + (py - a.$2) * dy) / long).clamp(0.0, 1.0);
  final ex = px - a.$1 - t * dx, ey = py - a.$2 - t * dy;
  return sqrt(ex * ex + ey * ey);
}

/// True if ([x], [y]) is on a stroke of [text], centred in the sign.
bool Function(double x, double y) writing(String text, {double tall = .84, double stroke = .13, double wide = .5}) {
  final lines = <(List<(double, double)>, bool)>[];
  double widthOf(String c) => c == ',' ? tall * .16 : tall * (c == '1' ? wide * .62 : wide);
  final gap = tall * (text.length > 2 ? .12 : .22);
  // Three digits are set narrower and a little lower, as on real signs.
  if (text.length > 2) {
    tall *= .92;
    wide *= .84;
    stroke *= .9;
  }
  var left = -(text.split('').fold(0.0, (sum, c) => sum + widthOf(c)) + gap * (text.length - 1)) / 2;
  for (final c in text.split('')) {
    final w = widthOf(c);
    if (c == ',') {
      lines.add(([(left + w / 2, tall * .42), (left, tall * .62)], true));
    } else {
      for (final line in _letters[c]!) {
        lines.add((
          [for (final (x, y) in line) (left + stroke / 2 + x * (w - stroke), (y - .5) * (tall - stroke))],
          true,
        ));
      }
    }
    left += w + gap;
  }
  return (x, y) {
    for (final (line, _) in lines) {
      for (var i = 0; i + 1 < line.length; i++) {
        if (_toSegment(x, y, line[i], line[i + 1]) <= stroke / 2) return true;
      }
    }
    return false;
  };
}

/// A round sign with a white edge, a red ring and [ink] on white.
Face ringSign([Rgb? Function(double x, double y)? inside, double inner = .76]) => (x, y) {
  final r = sqrt(x * x + y * y);
  if (r > 1.05) return null;
  if (r > 1) return white;
  if (r > inner) return red;
  return inside?.call(x, y) ?? white;
};

Face limitSign(String text, {double tall = .84, double stroke = .13, double wide = .5}) {
  final ink = writing(text, tall: tall, stroke: stroke, wide: wide);
  return ringSign((x, y) => ink(x, y) ? black : null);
}

/// Where a sign stands in the upright picture; [diameter] is that of the red ring.
class Placed {
  final Face face;
  final double x, y, diameter;

  /// Degrees the sign is turned.
  final double tilt;
  const Placed(this.face, this.x, this.y, this.diameter, {this.tilt = 0});
}

/// A picture with signs, as the sensor would deliver it.
CameraFrame picture(
  List<Placed> signs, {
  int width = 320,
  int height = 240,
  Rgb Function(int x, int y)? background,
  double light = 1,
  double noise = 0,
  int blur = 0,
  int rotation = 0,
  int padding = 0,
  int pixelStride = 1,
  int seed = 1,
}) {
  final random = Random(seed);
  var rgb = Float32List(width * height * 3);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final c = background?.call(x, y) ?? sky;
      rgb.setAll((y * width + x) * 3, [c.$1.toDouble(), c.$2.toDouble(), c.$3.toDouble()]);
    }
  }
  for (final sign in signs) {
    _paint(rgb, width, height, sign);
  }
  for (var i = 0; i < blur; i++) {
    rgb = _blurred(rgb, width, height);
  }
  for (var i = 0; i < rgb.length; i++) {
    var v = rgb[i] * light;
    if (noise > 0) v += (random.nextDouble() + random.nextDouble() - 1) * noise;
    rgb[i] = v.clamp(0, 255);
  }
  return _toFrame(rgb, width, height, rotation, padding, pixelStride);
}

void _paint(Float32List rgb, int width, int height, Placed sign) {
  final radius = sign.diameter / 2, reach = radius * 1.5;
  final a = -sign.tilt * pi / 180, ca = cos(a), sa = sin(a);
  for (var y = max(0, (sign.y - reach).floor()); y < min(height, sign.y + reach); y++) {
    for (var x = max(0, (sign.x - reach).floor()); x < min(width, sign.x + reach); x++) {
      final at = (y * width + x) * 3;
      var r = 0.0, g = 0.0, b = 0.0, covered = 0;
      for (final (ox, oy) in const [(.25, .25), (.75, .25), (.25, .75), (.75, .75)]) {
        final dx = (x + ox - sign.x) / radius, dy = (y + oy - sign.y) / radius;
        final c = sign.face(dx * ca - dy * sa, dx * sa + dy * ca);
        if (c == null) continue;
        covered++;
        r += c.$1;
        g += c.$2;
        b += c.$3;
      }
      if (covered == 0) continue;
      rgb[at] = (r + rgb[at] * (4 - covered)) / 4;
      rgb[at + 1] = (g + rgb[at + 1] * (4 - covered)) / 4;
      rgb[at + 2] = (b + rgb[at + 2] * (4 - covered)) / 4;
    }
  }
}

Float32List _blurred(Float32List from, int width, int height) {
  final to = Float32List(from.length);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      for (var c = 0; c < 3; c++) {
        var sum = 0.0;
        for (var j = -1; j <= 1; j++) {
          for (var i = -1; i <= 1; i++) {
            sum += from[((y + j).clamp(0, height - 1) * width + (x + i).clamp(0, width - 1)) * 3 + c];
          }
        }
        to[(y * width + x) * 3 + c] = sum / 9;
      }
    }
  }
  return to;
}

CameraFrame _toFrame(Float32List rgb, int width, int height, int rotation, int padding, int pixelStride) {
  final turned = rotation == 90 || rotation == 270;
  final w = turned ? height : width, h = turned ? width : height;
  final yStride = w + padding, uvStride = w ~/ 2 * pixelStride + padding;
  final y = Uint8List(yStride * h), u = Uint8List(uvStride * (h ~/ 2)), v = Uint8List(uvStride * (h ~/ 2));
  // Where a pixel of the sensor is in the upright picture.
  (int, int) upright(int x, int y) => switch (rotation) {
    90 => (h - 1 - y, x),
    180 => (w - 1 - x, h - 1 - y),
    270 => (y, w - 1 - x),
    _ => (x, y),
  };
  (double, double, double) at(int x, int y) {
    final (ux, uy) = upright(x, y);
    final i = (uy * width + ux) * 3;
    return (rgb[i], rgb[i + 1], rgb[i + 2]);
  }

  for (var row = 0; row < h; row++) {
    for (var col = 0; col < w; col++) {
      final (r, g, b) = at(col, row);
      y[row * yStride + col] = (.299 * r + .587 * g + .114 * b).round().clamp(0, 255);
    }
  }
  for (var row = 0; row < h ~/ 2; row++) {
    for (var col = 0; col < w ~/ 2; col++) {
      var r = 0.0, g = 0.0, b = 0.0;
      for (final (i, j) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
        final p = at(col * 2 + i, row * 2 + j);
        r += p.$1 / 4;
        g += p.$2 / 4;
        b += p.$3 / 4;
      }
      final i = row * uvStride + col * pixelStride;
      u[i] = (128 - .169 * r - .331 * g + .5 * b).round().clamp(0, 255);
      v[i] = (128 + .5 * r - .419 * g - .081 * b).round().clamp(0, 255);
    }
  }
  return CameraFrame(
    y: y,
    u: u,
    v: v,
    width: w,
    height: h,
    yStride: yStride,
    uvStride: uvStride,
    uvPixelStride: pixelStride,
    rotation: rotation,
  );
}
