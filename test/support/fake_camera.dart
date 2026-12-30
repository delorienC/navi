import 'dart:typed_data';

import 'package:navi/services/sign_camera.dart';
import 'package:navi/services/sign_reader/camera_frame.dart';

/// A camera that gives the same small picture; [none]: another app has it.
class FakeCamera implements SignCamera {
  CameraStart answer = CameraStart.on;
  bool none = false, running = false;
  int starts = 0, asked = 0, frames = 0;

  @override
  bool available = true;

  @override
  Future<CameraStart> start({bool ask = false}) async {
    starts++;
    if (ask) asked++;
    running = answer == CameraStart.on;
    return answer;
  }

  @override
  Future<void> stop() async => running = false;

  @override
  Future<CameraFrame?> frame() async {
    frames++;
    return none || !running ? null : picture;
  }

  /// A road into the distance, in grey.
  static final CameraFrame picture = () {
    const w = 320, h = 180;
    final y = Uint8List(w * h);
    for (var r = 0; r < h; r++) {
      for (var c = 0; c < w; c++) {
        final half = (r - 70) * 1.3, off = (c - w / 2).abs();
        y[r * w + c] = r < 70
            ? 210
            : off > half
            ? 130
            : (off < half * 0.03 && r ~/ 12 % 2 == 0 ? 240 : 80);
      }
    }
    return CameraFrame(
      y: y,
      u: Uint8List(w * h ~/ 4)..fillRange(0, w * h ~/ 4, 128),
      v: Uint8List(w * h ~/ 4)..fillRange(0, w * h ~/ 4, 128),
      width: w,
      height: h,
      yStride: w,
      uvStride: w ~/ 2,
      uvPixelStride: 1,
      rotation: 0,
    );
  }();
}
