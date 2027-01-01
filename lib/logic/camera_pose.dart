import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'camera_level.dart';
import 'drive_hints.dart';

/// How well the camera knows where the road ends.
enum AimState {
  /// The driver pulled the arch there, and the phone still sits like that.
  byHand,

  /// The phone found it by itself.
  aligned,

  /// Only how high: the side comes when the car drives.
  height,

  /// It lies too close to an edge of the picture.
  edge,

  /// The phone lies flat or the camera looks up or down.
  flat,

  /// Driven long enough, and the side is still not known.
  failed,

  /// The phone does not feel how it is held.
  blind,
}

/// Feeds the motion sensors into [CameraLevel] while the camera runs, and keeps what it
/// found for the next drive.
class CameraPose {
  static const _key = 'camera_pose';

  /// So many seconds of speeding up and braking are enough to find the side.
  static const _enough = 60;

  /// Without a sample for so long the phone has no such sensor.
  static const _silent = Duration(seconds: 3);

  final Stream<Axes> Function() _accelerometer, _gyroscope;
  final DateTime Function() _now;
  final level = CameraLevel();

  StreamSubscription<Axes>? _acc, _gyro;
  Axes _turn = (x: 0, y: 0, z: 0);
  DateTime? _began;
  Future<void>? _loaded;

  CameraPose(this._now, this._accelerometer, this._gyroscope);

  /// With the sensors of this phone.
  CameraPose.device() : this(DateTime.now, DriveHints.deviceAccelerometer, DriveHints.deviceGyroscope);

  /// A phone without such sensors.
  CameraPose.blind(DateTime Function() now) : this(now, Stream.empty, Stream.empty);

  Duration get _t => _now().difference(_began!);

  Future<void> start() async {
    if (_began != null) return;
    _began = _now();
    level.clear();
    _turn = (x: 0, y: 0, z: 0);
    await (_loaded ??= _load());
    if (_began == null || _acc != null) return;
    _gyro = _gyroscope().listen((g) => _turn = g, onError: (_) {});
    _acc = _accelerometer().listen((a) => level.sample(_t, a, _turn), onError: (_) {});
  }

  void stop() {
    if (_began == null) return;
    _began = null;
    unawaited(_acc?.cancel());
    unawaited(_gyro?.cancel());
    _acc = _gyro = null;
    _keep();
  }

  /// A new speed (m/s) and course of the GPS.
  void speed(double ms, double? heading) {
    if (_began != null) level.speed(_t, ms, heading);
  }

  /// What is known of a picture that lies like [rotation].
  AimState state(int rotation) {
    final began = _began;
    if (level.up == null) return began != null && _now().difference(began) > _silent ? AimState.blind : AimState.height;
    if (level.endAt(rotation) == null) return AimState.flat;
    if (level.found) return AimState.aligned;
    return level.tried > _enough ? AimState.failed : AimState.height;
  }

  Future<void> _load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key)?.split(' ').map(double.tryParse).nonNulls;
    if (raw == null || raw.length != 4 || !raw.every((v) => v.isFinite)) return;
    final [x, y, z, aside] = raw.toList();
    level.kept = (up: (x: x, y: y, z: z), aside: aside);
  }

  void _keep() {
    final found = level.keeps;
    if (found == null) return;
    level.kept = found;
    final (:up, :aside) = found;
    final text = [up.x, up.y, up.z, aside].map((v) => v.toStringAsFixed(4)).join(' ');
    unawaited(SharedPreferences.getInstance().then((p) => p.setString(_key, text)));
  }
}
