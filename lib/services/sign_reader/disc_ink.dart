import 'dart:math';
import 'dart:typed_data';

import 'camera_frame.dart';
import 'red_rings.dart';

/// Width of the square the inside of a ring is drawn into.
const _size = 64;

/// The dark marks of one digit, stretched to [glyphWidth] x [glyphHeight].
const glyphWidth = 16, glyphHeight = 24;

class Glyph {
  /// 0 is paper, 1 is ink.
  final Float64List ink;

  /// Width divided by height before stretching.
  final double shape;

  /// Closed white areas inside the digit.
  final int holes;
  const Glyph(this.ink, this.shape, this.holes);
}

class _Part {
  final pixels = <int>[];
  var minX = _size, maxX = 0, minY = _size, maxY = 0;

  /// Nearest distance to the middle, as a share of the radius.
  var near = 2.0;
  var atEdge = false;

  int get width => maxX - minX + 1;
  int get height => maxY - minY + 1;
}

/// The digits inside [ring] from left to right, upright; null if the inside
/// holds anything that is not a row of one to three digits in the middle.
List<Glyph>? discDigits(CameraFrame f, RedRing ring) {
  final grey = _sample(f, ring);
  final dark = _darkMask(grey);
  if (dark == null) return null;
  final digits = <_Part>[];
  for (final part in _parts(dark)) {
    if (part.pixels.length < 10) continue; // noise
    if (part.atEdge) {
      if (part.near > 0.84) continue; // a rest of the ring
      return null; // something reaches into the sign
    }
    digits.add(part);
  }
  if (digits.isEmpty || digits.length > 3) return null;
  digits.sort((a, b) => a.minX.compareTo(b.minX));
  final first = digits.first;
  for (final d in digits) {
    final tall = d.height / _size;
    if (tall < 0.36 || tall > 0.86 || d.width > d.height) return null;
    if ((d.height - first.height).abs() > first.height * 0.15) return null;
    if ((d.minY - first.minY).abs() > first.height * 0.18) return null;
  }
  // A covered digit would leave the others off the middle.
  final middleX = (first.minX + digits.last.maxX + 1) / 2, middleY = (first.minY + first.maxY + 1) / 2;
  if ((middleX - _size / 2).abs() > _size * 0.09 || (middleY - _size / 2).abs() > _size * 0.11) return null;
  return [for (final d in digits) _glyph(d)];
}

/// The brightness inside the ring, turned upright; -1 outside the circle.
Int16List _sample(CameraFrame f, RedRing ring) {
  final grey = Int16List(_size * _size)..fillRange(0, _size * _size, -1);
  final turned = f.rotation == 90 || f.rotation == 270;
  // Radii as they are on the upright picture.
  final rx = (turned ? ring.radiusY : ring.radiusX) * ring.inner * 0.96;
  final ry = (turned ? ring.radiusX : ring.radiusY) * ring.inner * 0.96;
  for (var j = 0; j < _size; j++) {
    for (var i = 0; i < _size; i++) {
      final a = (i + 0.5) / _size * 2 - 1, b = (j + 0.5) / _size * 2 - 1;
      if (a * a + b * b > 1) continue;
      final ux = a * rx, uy = b * ry;
      final (dx, dy) = switch (f.rotation) {
        90 => (uy, -ux),
        180 => (-ux, -uy),
        270 => (-uy, ux),
        _ => (ux, uy),
      };
      grey[j * _size + i] = _luma(f, ring.x + dx - 0.5, ring.y + dy - 0.5);
    }
  }
  return grey;
}

int _luma(CameraFrame f, double x, double y) {
  final x0 = x.floor().clamp(0, f.width - 2), y0 = y.floor().clamp(0, f.height - 2);
  final ax = (x - x0).clamp(0.0, 1.0), ay = (y - y0).clamp(0.0, 1.0);
  final at = y0 * f.yStride + x0, below = at + f.yStride;
  final top = f.y[at] * (1 - ax) + f.y[at + 1] * ax;
  final bottom = f.y[below] * (1 - ax) + f.y[below + 1] * ax;
  return (top * (1 - ay) + bottom * ay).round();
}

/// Splits dark from light (Otsu); null if the two hardly differ.
Uint8List? _darkMask(Int16List grey) {
  final histogram = Int32List(256);
  var total = 0, sum = 0;
  for (final g in grey) {
    if (g < 0) continue;
    histogram[g]++;
    total++;
    sum += g;
  }
  var below = 0, belowSum = 0, best = 0.0, cut = 0;
  var darkMean = 0.0, lightMean = 0.0;
  for (var t = 0; t < 255; t++) {
    below += histogram[t];
    belowSum += t * histogram[t];
    if (below == 0 || below == total) continue;
    final d = belowSum / below, l = (sum - belowSum) / (total - below);
    final spread = below * (total - below) * (l - d) * (l - d);
    if (spread <= best) continue;
    best = spread;
    cut = t;
    darkMean = d;
    lightMean = l;
  }
  if (lightMean - darkMean < 30 || darkMean > lightMean * 0.68) return null;
  final mask = Uint8List(grey.length);
  for (var i = 0; i < grey.length; i++) {
    final g = grey[i];
    mask[i] = g < 0 ? 2 : (g <= cut ? 1 : 0); // 2: outside the circle
  }
  return mask;
}

List<_Part> _parts(Uint8List mask) {
  final seen = Uint8List(mask.length);
  final parts = <_Part>[];
  for (var start = 0; start < mask.length; start++) {
    if (mask[start] != 1 || seen[start] != 0) continue;
    final part = _Part();
    final stack = [start];
    seen[start] = 1;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final x = i % _size, y = i ~/ _size;
      part.pixels.add(i);
      part.minX = min(part.minX, x);
      part.maxX = max(part.maxX, x);
      part.minY = min(part.minY, y);
      part.maxY = max(part.maxY, y);
      final a = (x + 0.5) / _size * 2 - 1, b = (y + 0.5) / _size * 2 - 1;
      part.near = min(part.near, sqrt(a * a + b * b));
      for (final (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]) {
        if (nx < 0 || ny < 0 || nx >= _size || ny >= _size || mask[ny * _size + nx] == 2) {
          part.atEdge = true;
          continue;
        }
        final n = ny * _size + nx;
        if (mask[n] != 1 || seen[n] != 0) continue;
        seen[n] = 1;
        stack.add(n);
      }
    }
    parts.add(part);
  }
  return parts;
}

Glyph _glyph(_Part p) {
  final w = p.width, h = p.height;
  final box = Uint8List(w * h);
  for (final i in p.pixels) {
    box[(i ~/ _size - p.minY) * w + (i % _size - p.minX)] = 1;
  }
  final ink = Float64List(glyphWidth * glyphHeight);
  const n = 3; // samples per side of each cell
  for (var y = 0; y < glyphHeight; y++) {
    for (var x = 0; x < glyphWidth; x++) {
      var sum = 0;
      for (var j = 0; j < n; j++) {
        for (var i = 0; i < n; i++) {
          final bx = ((x + (i + 0.5) / n) * w / glyphWidth).floor();
          final by = ((y + (j + 0.5) / n) * h / glyphHeight).floor();
          sum += box[by * w + bx];
        }
      }
      ink[y * glyphWidth + x] = sum / (n * n);
    }
  }
  return Glyph(ink, w / h, _holes(box, w, h));
}

int _holes(Uint8List box, int w, int h) {
  final seen = Uint8List.fromList(box);
  var holes = 0;
  for (var start = 0; start < seen.length; start++) {
    if (seen[start] != 0) continue;
    final stack = [start];
    seen[start] = 1;
    var size = 0, open = false;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final x = i % w, y = i ~/ w;
      size++;
      if (x == 0 || y == 0 || x == w - 1 || y == h - 1) open = true;
      for (final n in [if (x > 0) i - 1, if (x < w - 1) i + 1, if (y > 0) i - w, if (y < h - 1) i + w]) {
        if (seen[n] != 0) continue;
        seen[n] = 1;
        stack.add(n);
      }
    }
    if (!open && size >= 4) holes++;
  }
  return holes;
}
