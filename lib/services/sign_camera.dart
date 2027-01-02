import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'sign_reader/camera_frame.dart';
import 'sign_reader/sign_arch.dart';
import 'sign_reader/sign_reader.dart';
import 'sign_reader/sign_view.dart';

/// How starting the camera ended.
enum CameraStart { on, denied, failed }

/// The back camera, for reading road signs.
abstract class SignCamera {
  /// True if this phone can be asked for pictures at all.
  bool get available;

  /// Starts the camera. Only with [ask] the phone asks for the permission;
  /// else a missing one counts as denied. [focus]: the distance to keep the lens at,
  /// as [focusAt] gave it; null lets the camera focus by itself.
  Future<CameraStart> start({bool ask = false, double? focus});

  Future<void> stop();

  /// The newest picture, null if there is none; with every [step]-th pixel only.
  Future<CameraFrame?> frame({int step = 1});

  /// Reads the signs in the newest picture, in the arch over the road: the limits or
  /// [all]. [end]: where the road ends, see SignArch. Null if there is no picture.
  Future<SignView?> look({required bool all, Offset end = Offset.zero});

  /// The whole photo with the number [id] as JPEG, see SignView.photo; the road in it is
  /// blurred already. Only the last ones are there; null for one that is gone.
  Future<Uint8List?> photo(int? id);

  /// How the next pictures shall be taken; what is null the camera decides by itself.
  Future<void> tune({int? nanos, int? iso, double? focus});

  /// Makes the place ([x], [y]), in shares of the picture, sharp and keeps the lens
  /// there. Gives its distance, null if that did not work.
  Future<double?> focusAt(double x, double y);
}

/// Android only (CameraFrames.kt); the iPhone has no camera part yet.
class PlatformSignCamera implements SignCamera {
  static const _channel = MethodChannel('navi/camera');
  final bool _android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  bool get available => _android;

  @override
  Future<CameraStart> start({bool ask = false, double? focus}) async {
    if (!_android) return CameraStart.failed;
    try {
      final answer = await _channel.invokeMethod<Object>('start', {'ask': ask, 'focus': focus});
      if (answer == true) return CameraStart.on;
      return answer == 'denied' ? CameraStart.denied : CameraStart.failed;
    } catch (_) {
      return CameraStart.failed; // without the channel there is no camera
    }
  }

  @override
  Future<void> stop() async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {} // without the channel no camera runs
  }

  @override
  Future<CameraFrame?> frame({int step = 1}) async {
    if (!_android) return null;
    try {
      return _read(await _channel.invokeMethod<Map<Object?, Object?>>('frame', {'step': step}));
    } catch (_) {
      return null; // a missed picture: the next one comes soon
    }
  }

  @override
  Future<double?> focusAt(double x, double y) async {
    if (!_android) return null;
    try {
      return await _channel.invokeMethod<double>('focus', {'x': x, 'y': y});
    } catch (_) {
      return null;
    }
  }

  @override
  Future<SignView?> look({required bool all, Offset end = Offset.zero}) async {
    if (!_android) return null;
    try {
      final arch = Float64List.fromList(SignArch.numbers(end));
      return _view(await _channel.invokeMethod<Map<Object?, Object?>>('look', {'arch': arch, 'all': all}), end.dx);
    } catch (_) {
      return null; // a missed picture: the next one comes soon
    }
  }

  @override
  Future<Uint8List?> photo(int? id) async {
    if (!_android || id == null) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('photo', {'id': id});
    } catch (_) {
      return null; // the small picture is there
    }
  }

  @override
  Future<void> tune({int? nanos, int? iso, double? focus}) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>('tune', {'nanos': nanos, 'iso': iso, 'focus': focus});
    } catch (_) {} // the pictures stay as they are
  }

  static SignView? _view(Map<Object?, Object?>? m, double right) {
    if (m == null) return null;
    final looks = m['looks'], width = m['width'], height = m['height'], rotation = m['rotation'];
    final light = m['light'], sharp = m['sharp'], ms = m['ms'], nanos = m['nanos'], iso = m['iso'], lens = m['lens'];
    final grain = m['grain'], cuts = m['cuts'], cpu = m['cpu'], heat = m['heat'], saver = m['saver'];
    final photo = m['photo'];
    if (looks is! Float32List || width is! int || height is! int || rotation is! int || light is! double) return null;
    if (width <= 0 || height <= 0) return null;
    final read = looksFrom(looks);
    return SignView(
      read,
      width: width,
      height: height,
      rotation: rotation,
      right: right,
      light: light,
      sharp: sharp is double && sharp >= 0 ? sharp : null,
      grain: grain is double ? grain : null,
      cuts: cuts is List ? cutsFrom(read, looks, cuts) : const {},
      photo: photo is int ? photo : null,
      ms: ms is int ? ms : 0,
      cpu: cpu is int ? cpu : null,
      heat: heat is int ? heat : null,
      saver: saver is bool ? saver : null,
      nanos: nanos is int ? nanos : null,
      iso: iso is int ? iso : null,
      lens: lens is double ? lens : null,
    );
  }

  /// Null for a picture whose planes are too short for its size.
  static CameraFrame? _read(Map<Object?, Object?>? m) {
    if (m == null) return null;
    final y = m['y'], u = m['u'], v = m['v'];
    final width = m['width'], height = m['height'], rotation = m['rotation'];
    final yStride = m['yStride'], uvStride = m['uvStride'], step = m['uvPixelStride'];
    if (y is! Uint8List || u is! Uint8List || v is! Uint8List) return null;
    if (width is! int || height is! int || yStride is! int || uvStride is! int || step is! int) return null;
    if (rotation is! int || !const [0, 90, 180, 270].contains(rotation)) return null;
    if (width <= 0 || height <= 0 || yStride < width || step <= 0) return null;
    // The last row of a plane may end with its last value.
    final row = ((width + 1) ~/ 2 - 1) * step + 1;
    final chroma = uvStride * ((height + 1) ~/ 2 - 1) + row;
    if (uvStride < row || y.length < yStride * (height - 1) + width || u.length < chroma || v.length < chroma) {
      return null;
    }
    return CameraFrame(
      y: y,
      u: u,
      v: v,
      width: width,
      height: height,
      yStride: yStride,
      uvStride: uvStride,
      uvPixelStride: step,
      rotation: rotation,
    );
  }
}
