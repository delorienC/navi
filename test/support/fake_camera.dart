import 'dart:typed_data';
import 'dart:ui';

import 'package:navi/services/sign_camera.dart';
import 'package:navi/services/sign_reader/camera_frame.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/sign_reader/sign_view.dart';

/// A camera that gives the same small picture; [none]: another app has it.
class FakeCamera implements SignCamera {
  CameraStart answer = CameraStart.on;

  /// Shown instead of [picture].
  CameraFrame? show;

  /// What is seen in the next picture; the picture has the size of [picture].
  List<SignLook> Function() road = () => const [];

  /// The small picture that comes with each of them, and the grain.
  Uint8List? cut;
  double? grain;

  /// The whole photo of each picture, null for none.
  Uint8List? photograph;

  /// How the pictures are.
  double light = 110;
  double? sharp = .6;
  int ms = 60;
  int? nanos = 2000000, iso = 100;

  /// What the phone was told about the next pictures.
  final tuned = <({int? nanos, int? iso, double? focus})>[];
  bool none = false, running = false;

  /// How long the phone looks at a picture.
  Duration takes = Duration.zero;
  int starts = 0, asked = 0, frames = 0;

  /// Every picture asked for, small ones too.
  int asks = 0;

  /// What the phone was told to keep sharp at the last start.
  double? startedWith;

  /// The distance the next tap gets, null: it does not get sharp.
  double? distance = 0.2;

  /// How long the lens searches.
  Duration searches = Duration.zero;
  final taps = <(double, double)>[];

  /// How the pictures that are read lie, in degrees.
  int turned = 0;

  /// Where the road ended in each picture, see SignArch.
  final ends = <Offset>[];

  @override
  bool available = true;

  @override
  Future<CameraStart> start({bool ask = false, double? focus}) async {
    starts++;
    startedWith = focus;
    if (ask) asked++;
    running = answer == CameraStart.on;
    return answer;
  }

  @override
  Future<void> stop() async => running = false;

  @override
  Future<double?> focusAt(double x, double y) async {
    taps.add((x, y));
    final found = distance;
    if (searches > Duration.zero) await Future<void>.delayed(searches);
    return found;
  }

  @override
  Future<Uint8List?> photo(int? id) async => id == null ? null : photograph;

  @override
  Future<void> tune({int? nanos, int? iso, double? focus}) async => tuned.add((nanos: nanos, iso: iso, focus: focus));

  @override
  Future<SignView?> look({required bool all, Offset end = Offset.zero}) async {
    ends.add(end);
    asks++;
    frames++;
    if (takes > Duration.zero) await Future<void>.delayed(takes);
    if (none || !running) return null;
    final looks = road();
    final cuts = {for (final l in looks) l: ?cut};
    return SignView(
      looks,
      cuts: cuts,
      photo: photograph == null ? null : frames,
      grain: grain,
      width: 320,
      height: 180,
      rotation: turned,
      right: end.dx,
      light: light,
      sharp: sharp,
      ms: ms,
      nanos: nanos,
      iso: iso,
    );
  }

  @override
  Future<CameraFrame?> frame({int step = 1}) async {
    asks++;
    return none || !running ? null : show ?? picture;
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
