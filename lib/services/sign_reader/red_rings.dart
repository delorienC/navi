import 'dart:math';
import 'dart:typed_data';

import 'camera_frame.dart';

/// A red ring, measured in pixels of the y plane as the sensor delivered it.
class RedRing {
  final double x, y;

  /// Half the width of the outer edge.
  final double radius;

  /// How much it looks like a ring, 0 to 1.
  final double score;
  const RedRing(this.x, this.y, this.radius, this.score);

  int get diameter => (radius * 2).round();
}

/// The radii looked for in each layer, in its pixels. A layer is half as large
/// as the one before, so four of them reach from 20 to 300 pixels of the picture.
const _small = 5, _large = 10, _layers = 4;

/// The most places looked at closely, and the most given back.
const _mostCentres = 160, _mostRings = 24;

const _rays = 32;
final List<(double, double)> _dirs = [
  for (var k = 0; k < _rays; k++) (cos(2 * pi * k / _rays), sin(2 * pi * k / _rays)),
];

/// How red each place is, 0 to 255.
typedef _Layer = ({Uint8List red, int w, int h});

/// Places that look like a red ring, the clearest first. Many are something else:
/// what is inside decides.
List<RedRing> findRedRings(CameraFrame f) {
  if (f.width < 48 || f.height < 48) return const [];
  final found = <RedRing>[];
  var layer = _redness(f);
  for (var k = 0, scale = 2.0; k < _layers; k++, scale *= 2) {
    if (min(layer.w, layer.h) < _large * 2) break;
    for (final (x, y) in _centres(layer)) {
      final ring = _measure(layer, x, y, scale);
      if (ring != null) found.add(ring);
    }
    layer = _half(layer);
  }
  found.sort((a, b) => b.score.compareTo(a.score));
  final kept = <RedRing>[];
  for (final r in found) {
    if (kept.length == _mostRings) break;
    final same = kept.any((k) => max((k.x - r.x).abs(), (k.y - r.y).abs()) < max(k.radius, r.radius) * .5);
    if (!same) kept.add(r);
  }
  return kept;
}

/// Red for its brightness: a sign against the light is as red as one in the sun.
_Layer _redness(CameraFrame f) {
  final w = f.width ~/ 2, h = f.height ~/ 2, red = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    var at = y * f.uvStride, light = y * 2 * f.yStride, to = y * w;
    for (var x = 0; x < w; x++, at += f.uvPixelStride, light += 2, to++) {
      final v = f.v[at] - 128;
      if (v < 3) continue;
      final u = f.u[at] - 128;
      // Yellow and brown have far less blue, violet has more.
      final r = v * 2 - u.abs();
      if (r <= 0) continue;
      red[to] = min(255, r * 160 ~/ (f.y[light] + 12));
    }
  }
  return (red: red, w: w, h: h);
}

_Layer _half(_Layer l) {
  final w = l.w ~/ 2, h = l.h ~/ 2, red = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    var at = y * 2 * l.w;
    for (var x = 0; x < w; x++, at += 2) {
      red[y * w + x] = (l.red[at] + l.red[at + 1] + l.red[at + l.w] + l.red[at + l.w + 1]) >> 2;
    }
  }
  return (red: red, w: w, h: h);
}

/// Where the outer edges of a ring point to: every edge votes for the places one
/// radius further into the red.
List<(int, int)> _centres(_Layer l) {
  final (:red, :w, :h) = l;
  final votes = Uint16List(w * h);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final gx = red[i + 1] - red[i - 1], gy = red[i + w] - red[i - w];
      final g2 = gx * gx + gy * gy;
      if (g2 < 24 * 24) continue;
      final g = sqrt(g2), dx = gx / g, dy = gy / g;
      for (var r = _small; r <= _large; r++) {
        final cx = (x + dx * r).round(), cy = (y + dy * r).round();
        if (cx < 0 || cy < 0 || cx >= w || cy >= h) break;
        votes[cy * w + cx]++;
      }
    }
  }
  // The votes of a ring lie close together, not all on one place.
  final best = <(int, int)>[]; // votes, place
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      if (votes[i] < 5) continue;
      var sum = 0, top = true;
      for (var j = -w; j <= w; j += w) {
        for (var k = -1; k <= 1; k++) {
          final n = votes[i + j + k];
          sum += n;
          if (n > votes[i] || (n == votes[i] && j + k < 0)) top = false;
        }
      }
      if (top && sum >= 22) best.add((sum, i));
    }
  }
  best.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final (_, i) in best.take(_mostCentres)) (i % w, i ~/ w)];
}

/// Looks for the middle and the radius around ([x0], [y0]) at which most rays go
/// from not red over red to not red.
RedRing? _measure(_Layer l, int x0, int y0, double scale) {
  final (:red, :w, :h) = l;
  double at(double x, double y) {
    final xi = x.floor(), yi = y.floor();
    if (xi < 0 || yi < 0 || xi >= w - 1 || yi >= h - 1) return 0;
    final ax = x - xi, ay = y - yi, i = yi * w + xi;
    return (red[i] * (1 - ax) + red[i + 1] * ax) * (1 - ay) + (red[i + w] * (1 - ax) + red[i + w + 1] * ax) * ay;
  }

  /// How much a ring with this middle and radius is there, 0 to 1.
  double like(double x, double y, double r, int step) {
    var good = 0.0;
    for (var k = 0; k < _rays; k += step) {
      final (dx, dy) = _dirs[k];
      final ring = at(x + dx * r * .87, y + dy * r * .87);
      if (ring < 14) continue;
      final outside = at(x + dx * r * 1.18, y + dy * r * 1.18), inside = at(x + dx * r * .58, y + dy * r * .58);
      // Each side counts for itself: a red neighbour hides only the outside.
      if (ring > inside) good += .6 * (ring - inside) / ring;
      if (ring > outside) good += .4 * (ring - outside) / ring;
    }
    return good * step / _rays;
  }

  // First roughly, and closely only what is worth it.
  var best = 0.0, bx = 0.0, by = 0.0, br = 0.0;
  void look(double x, double y, double r, int step) {
    final good = like(x, y, r, step);
    if (good > best) (best, bx, by, br) = (good, x, y, r);
  }

  for (var r = _small - .4; r <= _large + 1; r *= 1.13) {
    for (final (ox, oy) in const [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)]) {
      look(x0 + ox * .7, y0 + oy * .7, r, 4);
    }
  }
  if (best < .36) return null;
  final (mx, my, mr) = (bx, by, br);
  best = 0;
  for (final oy in const [-.5, 0, .5]) {
    for (final ox in const [-.5, 0, .5]) {
      for (final s in const [.93, 1, 1.07]) {
        look(mx + ox, my + oy, mr * s, 1);
      }
    }
  }
  if (best < .45) return null;
  return RedRing((bx + .5) * scale, (by + .5) * scale, br * scale, best);
}
