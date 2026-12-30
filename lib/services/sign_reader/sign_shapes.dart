import 'dart:math';
import 'dart:typed_data';

import 'camera_frame.dart';
import 'red_rings.dart';

/// Smaller than this (pixels of the picture) a sign cannot be told from others.
const _least = 24;

/// The most places given back, of coloured signs and of white ones.
const _mostColoured = 36, _mostWhite = 14;

/// One value for every fourth pixel of the picture.
typedef _Plane = ({Uint8List of, int w, int h});

/// Places that may be a sign other than a limit: triangles, the octagon, discs and
/// diamonds by their colour, the white discs that end a ban by their round edge.
/// What it is, the net decides.
List<RedRing> findSignShapes(CameraFrame f) {
  if (f.width < 96 || f.height < 96) return const [];
  final (:red, :yellow, :blue, :light) = _planes(f);
  final found = <RedRing>[
    // Red with several bounds: a pale sign needs a low one, one before red bricks a high one.
    for (final bound in const [13, 22, 36, 60]) ..._patches(red, bound, 1.06),
    // The yellow of a priority road is only the middle of the sign.
    for (final bound in const [28, 50, 90]) ..._patches(yellow, bound, 2),
    ..._patches(blue, 40, 1),
    ..._patches(blue, 80, 1),
  ]..sort((a, b) => b.score.compareTo(a.score));
  return [..._apart(found, _mostColoured), ..._apart(_discs(light), _mostWhite)];
}

List<RedRing> _apart(List<RedRing> found, int most) {
  final kept = <RedRing>[];
  for (final r in found) {
    if (kept.length == most) break;
    final same = kept.any(
      (k) => max((k.x - r.x).abs(), (k.y - r.y).abs()) < r.radius * .25 && (k.radius / r.radius - 1).abs() < .25,
    );
    if (!same) kept.add(r);
  }
  return kept;
}

({_Plane red, _Plane yellow, _Plane blue, _Plane light}) _planes(CameraFrame f) {
  final w = f.width ~/ 4, h = f.height ~/ 4, n = w * h;
  final red = Uint8List(n), yellow = Uint8List(n), blue = Uint8List(n), light = Uint8List(n);
  for (var y = 0; y < h; y++) {
    var c = y * 2 * f.uvStride, b = y * 4 * f.yStride, to = y * w;
    for (var x = 0; x < w; x++, c += 2 * f.uvPixelStride, b += 4, to++) {
      final right = c + f.uvPixelStride, below = c + f.uvStride, cross = below + f.uvPixelStride;
      final u = ((f.u[c] + f.u[right] + f.u[below] + f.u[cross]) >> 2) - 128;
      final v = ((f.v[c] + f.v[right] + f.v[below] + f.v[cross]) >> 2) - 128;
      final l = (f.y[b] + f.y[b + 2] + f.y[b + 2 * f.yStride] + f.y[b + 2 * f.yStride + 2]) >> 2;
      light[to] = l;
      // For its brightness: a sign in the shade is as coloured as one in the sun.
      if (v > 2) red[to] = min(255, max(0, (v * 2 - u.abs()) * 160 ~/ (l + 12)));
      if (u < -4) yellow[to] = min(255, max(0, (-u * 2 - v.abs() ~/ 2) * 160 ~/ (l + 12)));
      if (u > 4) blue[to] = min(255, max(0, (u * 2 + min(0, v)) * 160 ~/ (l + 12)));
    }
  }
  _Plane plane(Uint8List of) => (of: of, w: w, h: h);
  return (red: plane(red), yellow: plane(yellow), blue: plane(blue), light: plane(light));
}

/// The patches of one colour stronger than [bound] that are about as high as wide.
/// [reach]: how much larger than its colour the sign is.
List<RedRing> _patches(_Plane p, int bound, double reach) {
  final (:of, :w, :h) = p;
  final seen = Uint8List(w * h), stack = Int32List(w * h);
  final found = <RedRing>[];
  for (var start = 0; start < of.length; start++) {
    if (of[start] < bound || seen[start] != 0) continue;
    var n = 0, count = 0, left = w, right = 0, top = h, bottom = 0, sum = 0;
    stack[n++] = start;
    seen[start] = 1;
    while (n > 0) {
      final i = stack[--n], x = i % w, y = i ~/ w;
      count++;
      sum += of[i];
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      if (y > bottom) bottom = y;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          final j = ny * w + nx;
          if (seen[j] != 0 || of[j] < bound) continue;
          seen[j] = 1;
          stack[n++] = j;
        }
      }
    }
    final wide = right - left + 1, high = bottom - top + 1, size = max(wide, high);
    if (size * 4 * reach < _least || size > min(w, h) * .4) continue;
    final shape = wide / high;
    if (shape < .55 || shape > 1.7 || count < size * 1.6) continue;
    found.add(
      RedRing(
        (left + right + 1) * 2.0,
        (top + bottom + 1) * 2.0,
        size * 2 * reach,
        sum / count / 255 * min(shape, 1 / shape) * min(1, count / (size * size * .25)),
      ),
    );
  }
  return found;
}

/// Round light discs: every edge votes for the places one radius into the light.
List<RedRing> _discs(_Plane p) {
  final found = <RedRing>[];
  var layer = p;
  for (var scale = 4.0; scale <= 8; scale *= 2) {
    final (:of, :w, :h) = layer;
    const small = 3, large = 8;
    if (min(w, h) < large * 3) break;
    final votes = [for (var r = small; r <= large; r++) Uint8List(w * h)];
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final gx = of[i + 1] - of[i - 1], gy = of[i + w] - of[i - w], g2 = gx * gx + gy * gy;
        if (g2 < 20 * 20) continue;
        final g = sqrt(g2), dx = gx / g, dy = gy / g;
        for (final to in const [1, -1]) {
          for (var r = small; r <= large; r++) {
            final cx = (x + dx * r * to).round(), cy = (y + dy * r * to).round();
            if (cx < 1 || cy < 1 || cx >= w - 1 || cy >= h - 1) break;
            final plane = votes[r - small];
            if (plane[cy * w + cx] < 255) plane[cy * w + cx]++;
          }
        }
      }
    }
    for (var r = small; r <= large; r++) {
      final plane = votes[r - small];
      for (var i = w + 1; i < plane.length - w - 1; i++) {
        final v = plane[i];
        if (v < 3) continue;
        var sum = 0, top = true;
        for (var j = -w; j <= w; j += w) {
          for (var k = -1; k <= 1; k++) {
            final n = plane[i + j + k];
            sum += n;
            if (n > v || (n == v && j + k < 0)) top = false;
          }
        }
        // As a share of the edge a disc of this size has.
        final share = sum / (2 * pi * r);
        if (top && share > .55) {
          found.add(RedRing((i % w + .5) * scale, (i ~/ w + .5) * scale, (r + .5) * scale, share));
        }
      }
    }
    final hw = w ~/ 2, hh = h ~/ 2, half = Uint8List(hw * hh);
    for (var y = 0; y < hh; y++) {
      var at = y * 2 * w;
      for (var x = 0; x < hw; x++, at += 2) {
        half[y * hw + x] = (of[at] + of[at + 1] + of[at + w] + of[at + w + 1]) >> 2;
      }
    }
    layer = (of: half, w: hw, h: hh);
  }
  return found..sort((a, b) => b.score.compareTo(a.score));
}
