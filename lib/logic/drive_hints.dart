import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../services/geo_math.dart';
import 'drive_motion.dart';

/// A reading of a motion sensor: three axes in the phone's frame.
typedef Axes = ({double x, double y, double z});

/// Feeds the phone's motion sensors into [DriveMotion] while navigating and
/// tells the screen when a drive hint appears or goes. A phone without these
/// sensors simply shows no hints.
class DriveHints extends ChangeNotifier {
  final Stream<Axes> Function() _accelerometer;
  final Stream<Axes> Function() _gyroscope;
  final Stopwatch _clock;

  /// Called once when the brake hint appears, e.g. for the voice.
  void Function()? onBrake;

  DriveMotion _motion = DriveMotion();
  StreamSubscription<Axes>? _acc, _gyro;
  Axes _turn = (x: 0, y: 0, z: 0);
  Timer? _tick;

  DriveHints({
    Stream<Axes> Function()? accelerometer,
    Stream<Axes> Function()? gyroscope,
    Stopwatch? clock,
  })  : _accelerometer = accelerometer ?? _deviceAccelerometer,
        _gyroscope = gyroscope ?? _deviceGyroscope,
        _clock = clock ?? Stopwatch();

  static Stream<Axes> _deviceAccelerometer() =>
      accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
          .map((e) => (x: e.x, y: e.y, z: e.z));

  static Stream<Axes> _deviceGyroscope() =>
      gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval)
          .map((e) => (x: e.x, y: e.y, z: e.z));

  bool get running => _acc != null;
  bool get curveHint => running && _motion.curveHint;
  bool get brakeHint => running && _motion.brakeHint;

  void start() {
    if (running) return;
    _motion = DriveMotion();
    _clock
      ..reset()
      ..start();
    _gyro = _gyroscope().listen((g) => _turn = g, onError: (_) {}); // without a gyroscope no turn rate is used
    _acc = _accelerometer().listen(_onAccel, onError: (_) => stop()); // without the accelerometer there are no hints
    // The brake hint ends by time, also when no sample comes.
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) => _onAccel(null));
  }

  /// The speed from GPS in m/s.
  void speed(double ms) {
    if (running) _motion.speed(_clock.elapsed, ms);
  }

  LatLng? _lastPos;

  /// A new position. The course between positions at least [_courseStep]
  /// apart gives the turn rate, also without a gyroscope.
  void position(LatLng pos) {
    if (!running) return;
    final last = _lastPos;
    if (last != null && distanceMeters(last, pos) < _courseStep) return;
    _lastPos = pos;
    if (last == null) return;
    _motion.course(_clock.elapsed, bearingDegrees(last, pos));
    _report();
  }

  static const _courseStep = 5.0;

  Axes? _lastAccel;

  /// What the screen showed last; the speed alone can switch a hint on.
  (bool, bool) _shown = (false, false);

  void _onAccel(Axes? a) {
    final acc = a ?? _lastAccel;
    if (acc == null) return;
    _lastAccel = acc;
    _motion.sample(_clock.elapsed,
        ax: acc.x, ay: acc.y, az: acc.z, gx: _turn.x, gy: _turn.y, gz: _turn.z);
    _report();
  }

  void _report() {
    final now = (curveHint, brakeHint);
    if (now == _shown) return;
    if (!_shown.$2 && now.$2) onBrake?.call();
    _shown = now;
    notifyListeners();
  }

  void stop() {
    final had = curveHint || brakeHint;
    _acc?.cancel();
    _gyro?.cancel();
    _tick?.cancel();
    _acc = _gyro = null;
    _tick = null;
    _lastAccel = null;
    _lastPos = null;
    _shown = (false, false);
    _clock.stop();
    if (had) notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
