import 'dart:math';
import 'dart:typed_data';

import 'camera_frame.dart';
import 'red_rings.dart';

/// Width and height of the picture the net gets.
const patchSize = 32;

/// How far the picture reaches beyond the ring, as a share of its radius.
const _reach = 1.12;

/// The inside of [ring] with the ring, turned upright: first the brightness, then
/// how red it is, each 0 to 255 and evenly bright whatever the light was.
Uint8List signPatch(CameraFrame f, RedRing ring) {
  final (:light, blue: _, :red, :low, :high) = _look(f, ring, blue: false);
  final spread = max(8.0, high - low);
  final out = Uint8List(2 * patchSize * patchSize);
  for (var i = 0; i < light.length; i++) {
    out[i] = (40 + (light[i] - low) / spread * 175).round().clamp(0, 255);
    out[light.length + i] = (red[i] * 300 / (high + 12)).round().clamp(0, 255);
  }
  return out;
}

/// As [signPatch], but with all colours: the brightness, how blue and how red it is;
/// 128 is no colour.
Uint8List colourPatch(CameraFrame f, RedRing place) {
  final (:light, :blue, :red, :low, :high) = _look(f, place, blue: true);
  final spread = max(8.0, high - low), n = light.length;
  final out = Uint8List(3 * n);
  for (var i = 0; i < n; i++) {
    out[i] = (40 + (light[i] - low) / spread * 175).round().clamp(0, 255);
    out[n + i] = (128 + blue[i] * 200 / (high + 12)).round().clamp(0, 255);
    out[2 * n + i] = (128 + red[i] * 200 / (high + 12)).round().clamp(0, 255);
  }
  return out;
}

/// The square around [ring] in cells: brightness, blue and red around 0, and the dark
/// and the light inside.
({Float64List light, Float64List blue, Float64List red, double low, double high}) _look(
  CameraFrame f,
  RedRing ring, {
  required bool blue,
}) {
  final cell = ring.radius * 2 * _reach / patchSize;
  // Looks per side of a cell. A few are enough to tell the shapes of a large sign.
  final n = blue ? cell.round().clamp(1, 3) : max(1, cell.round());
  const cells = patchSize * patchSize;
  final light = Float64List(cells), red = Float64List(cells), blues = Float64List(blue ? cells : 0);
  for (var j = 0; j < patchSize; j++) {
    for (var i = 0; i < patchSize; i++) {
      var sum = 0.0, reds = 0.0, blueness = 0.0;
      for (var b = 0; b < n; b++) {
        for (var a = 0; a < n; a++) {
          final ux = (i + (a + .5) / n - patchSize / 2) * cell, uy = (j + (b + .5) / n - patchSize / 2) * cell;
          final (dx, dy) = switch (f.rotation) {
            90 => (uy, -ux),
            180 => (-ux, -uy),
            270 => (-uy, ux),
            _ => (ux, uy),
          };
          final x = ring.x + dx - .5, y = ring.y + dy - .5;
          sum += _smooth(f.y, f.yStride, 1, f.width, f.height, x, y);
          final w = f.width ~/ 2, h = f.height ~/ 2;
          reds += _smooth(f.v, f.uvStride, f.uvPixelStride, w, h, x / 2 - .25, y / 2 - .25);
          if (blue) blueness += _smooth(f.u, f.uvStride, f.uvPixelStride, w, h, x / 2 - .25, y / 2 - .25);
        }
      }
      light[j * patchSize + i] = sum / (n * n);
      red[j * patchSize + i] = reds / (n * n) - 128;
      if (blue) blues[j * patchSize + i] = blueness / (n * n) - 128;
    }
  }
  // Dark and light as they are inside the sign, without the few extremes.
  final inside = <double>[
    for (var j = 0; j < patchSize; j++)
      for (var i = 0; i < patchSize; i++)
        if (pow(i + .5 - patchSize / 2, 2) + pow(j + .5 - patchSize / 2, 2) < 121) light[j * patchSize + i],
  ]..sort();
  final low = inside[inside.length ~/ 25], high = inside[inside.length - 1 - inside.length ~/ 25];
  return (light: light, blue: blues, red: red, low: low, high: high);
}

double _smooth(Uint8List plane, int stride, int step, int w, int h, double x, double y) {
  final x0 = x.floor().clamp(0, w - 2), y0 = y.floor().clamp(0, h - 2);
  final ax = (x - x0).clamp(0.0, 1.0), ay = (y - y0).clamp(0.0, 1.0);
  final a = y0 * stride + x0 * step, b = a + stride;
  return (plane[a] * (1 - ax) + plane[a + step] * ax) * (1 - ay) + (plane[b] * (1 - ax) + plane[b + step] * ax) * ay;
}
