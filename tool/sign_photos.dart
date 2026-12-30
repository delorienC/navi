// Reads the photos of the German Traffic Sign Benchmarks (GTSDB and GTSRB); they
// are not part of this repository.
import 'dart:io';
import 'dart:typed_data';

import 'package:navi/services/sign_reader/camera_frame.dart';

/// The limits among the classes of the benchmarks.
const photoLimits = {0: 20, 1: 30, 2: 50, 3: 60, 4: 70, 5: 80, 7: 100, 8: 120};

typedef PhotoSign = ({double x, double y, int size, int cls});

/// The signs in each photo of the GTSDB.
Map<int, List<PhotoSign>> photoSigns(String folder) {
  final truth = <int, List<PhotoSign>>{};
  for (final line in File('$folder/gt.txt').readAsLinesSync()) {
    final p = line.trim().split(';');
    if (p.length < 6) continue;
    final [l, t, r, b, cls] = p.sublist(1).map(int.parse).toList();
    (truth[int.parse(p[0].split('.').first)] ??= []).add((x: (l + r) / 2, y: (t + b) / 2, size: r - l, cls: cls));
  }
  return truth;
}

/// A PPM picture as the camera would deliver it.
CameraFrame loadPhoto(Uint8List file) {
  final head = <int>[];
  var at = 2;
  while (head.length < 3) {
    while (file[at] <= 32) {
      at++;
    }
    if (file[at] == 35) {
      at = file.indexOf(10, at); // a remark up to the end of the line
      continue;
    }
    var n = 0;
    while (file[at] > 32) {
      n = n * 10 + file[at++] - 48;
    }
    head.add(n);
  }
  at++;
  final w = head[0], h = head[1], cw = w ~/ 2, ch = h ~/ 2;
  final y = Uint8List(w * h), u = Uint8List(cw * ch), v = Uint8List(cw * ch);
  int mix(int i, double r, double g, double b) => (r * file[i] + g * file[i + 1] + b * file[i + 2]).round();
  for (var i = 0; i < w * h; i++) {
    y[i] = mix(at + i * 3, .299, .587, .114).clamp(0, 255);
  }
  for (var j = 0; j < ch; j++) {
    for (var i = 0; i < cw; i++) {
      var cb = 0, cr = 0;
      for (final (dx, dy) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
        final p = at + ((j * 2 + dy) * w + i * 2 + dx) * 3;
        cb += mix(p, -.169, -.331, .5);
        cr += mix(p, .5, -.419, -.081);
      }
      u[j * cw + i] = (128 + cb / 4).round().clamp(0, 255);
      v[j * cw + i] = (128 + cr / 4).round().clamp(0, 255);
    }
  }
  return CameraFrame(
    y: y,
    u: u,
    v: v,
    width: w,
    height: h, //
    yStride: w,
    uvStride: cw,
    uvPixelStride: 1,
    rotation: 0,
  );
}
