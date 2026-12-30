import 'dart:math';
import 'dart:typed_data';

import 'camera_frame.dart';

/// A red ring, measured in pixels of the y plane as the sensor delivered it.
class RedRing {
  final double x, y;

  /// Half the width and half the height of the outer edge.
  final double radiusX, radiusY;

  /// The white inside as a share of the outer edge.
  final double inner;
  const RedRing(this.x, this.y, this.radiusX, this.radiusY, this.inner);

  int get diameter => (radiusX + radiusY).round();
}

/// Smaller rings cannot be read: in pixels of the u and v planes.
const _smallest = 12;
const _rays = 72;

/// The red rings with an inside free of red. Stop signs, rear lights and other
/// filled red things are left out.
List<RedRing> findRedRings(CameraFrame f) {
  final w = f.width ~/ 2, h = f.height ~/ 2;
  final mask = _redMask(f, w, h);
  final rings = <RedRing>[];
  final stack = Int32List(w * h);
  // 1: red and not yet visited, 2: visited.
  for (var start = 0; start < mask.length; start++) {
    if (mask[start] != 1) continue;
    var top = 0, count = 0;
    var minX = w, maxX = 0, minY = h, maxY = 0;
    stack[top++] = start;
    mask[start] = 2;
    while (top > 0) {
      final i = stack[--top];
      final x = i % w, y = i ~/ w;
      count++;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
      for (var ny = max(0, y - 1); ny <= min(h - 1, y + 1); ny++) {
        for (var nx = max(0, x - 1); nx <= min(w - 1, x + 1); nx++) {
          final n = ny * w + nx;
          if (mask[n] != 1) continue;
          mask[n] = 2;
          stack[top++] = n;
        }
      }
    }
    final bw = maxX - minX + 1, bh = maxY - minY + 1;
    if (bw < _smallest || bh < _smallest) continue;
    if (bw > bh * 1.35 || bh > bw * 1.35 || count > bw * bh * 0.7) continue;
    final ring = _measure(mask, w, h, (minX + maxX + 1) / 2, (minY + maxY + 1) / 2, bw / 2, bh / 2);
    if (ring != null) rings.add(ring);
  }
  return rings;
}

Uint8List _redMask(CameraFrame f, int w, int h) {
  final mask = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    var at = y * f.uvStride;
    for (var x = 0; x < w; x++, at += f.uvPixelStride) {
      final v = f.v[at], u = f.u[at];
      // Low limits, so that a sign in the dusk is still red enough.
      if (v >= 146 && u <= 150 && v - u >= 26) mask[y * w + x] = 1;
    }
  }
  return mask;
}

/// Looks along rays from the middle: nearly all must meet red at about the same
/// share of the way out, and hardly any near the middle.
RedRing? _measure(Uint8List mask, int w, int h, double cx, double cy, double rx, double ry) {
  final hits = <double>[];
  var inside = 0;
  for (var k = 0; k < _rays; k++) {
    final a = 2 * pi * k / _rays, dx = cos(a) * rx, dy = sin(a) * ry;
    final step = 0.4 / max(rx, ry);
    for (var r = 0.0; r <= 1.12; r += step) {
      final x = (cx + dx * r).floor(), y = (cy + dy * r).floor();
      if (x < 0 || y < 0 || x >= w || y >= h) break;
      if (mask[y * w + x] == 0) continue;
      if (r < 0.5) {
        inside++;
      } else {
        hits.add(r);
      }
      break;
    }
  }
  // A circle leaves the corners of its box free; a red square does not.
  var corners = 0;
  for (final (sx, sy) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
    final x = (cx + sx * rx * 0.86).floor(), y = (cy + sy * ry * 0.86).floor();
    if (x >= 0 && y >= 0 && x < w && y < h && mask[y * w + x] != 0) corners++;
  }
  if (corners > 1) return null;
  if (inside > _rays * 0.04 || hits.length < _rays * 0.8) return null;
  hits.sort();
  final inner = hits[hits.length ~/ 2];
  if (inner > 0.92) return null;
  final even = hits.where((r) => (r - inner).abs() <= 0.12).length;
  if (even < _rays * 0.72) return null;
  return RedRing(cx * 2, cy * 2, rx * 2, ry * 2, inner);
}
