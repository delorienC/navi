import 'dart:math' as math;

/// Drive hints from the phone's motion sensors (a toy, values are estimates):
/// [curveHint] when a curve is taken with strong sideways force, [brakeHint]
/// after full braking from speed, like the emergency stop signal of UN R48.
///
/// The phone may sit at any angle: gravity is learned from the accelerometer,
/// the turn rate is the gyroscope around gravity, the sideways force is speed
/// times turn rate, and the force along the road is what is left of the
/// horizontal acceleration.
class DriveMotion {
  static const _g = 9.81;
  static const curveOn = 0.4 * _g;
  static const curveOff = 0.3 * _g;
  static const brakeOn = 6.0; // m/s2
  static const brakeMinSpeed = 50 / 3.6; // m/s
  static const brakeHold = Duration(milliseconds: 300);
  static const brakeShow = Duration(seconds: 6);
  static const brakePause = Duration(seconds: 10);
  static const curveHold = Duration(milliseconds: 500);
  static const curveRelease = Duration(seconds: 1);
  static const _curveMinSpeed = 20 / 3.6;

  /// Time constant of the gravity filter.
  static const _tau = 2.0;

  double _gx = 0, _gy = 0, _gz = 0;
  Duration? _last;

  double _speed = 0;
  final _speeds = <(Duration, double)>[];

  Duration? _curveSince, _calmSince;
  bool _curve = false;

  // Turn rate from the gyroscope and from the course of the positions; the
  // course also works without a gyroscope and in the simulation.
  double _gyroYaw = 0;
  Duration? _gyroAt;
  double _courseYaw = 0;
  Duration? _courseAt;
  final _courses = <(Duration, double)>[];

  Duration? _brakeSince;
  double _brakeStartSpeed = 0;
  bool _brakeStrong = false; // the force was long enough, waiting for the speed
  Duration? _brakeUntil;
  Duration _now = Duration.zero;

  bool get curveHint => _curve;
  bool get brakeHint => _brakeUntil != null && _now < _brakeUntil!;

  /// The speed from GPS in m/s, at time [t] since the start.
  void speed(Duration t, double ms) {
    _speed = ms;
    _speeds.add((t, ms));
    _speeds.removeWhere((e) => t - e.$1 > const Duration(seconds: 4));
    _confirmBrake(t);
  }

  /// One sensor sample: acceleration with gravity (m/s2) and turn rate (rad/s)
  /// in the phone's axes. Returns true if a hint changed.
  bool sample(Duration t,
      {required double ax,
      required double ay,
      required double az,
      required double gx,
      required double gy,
      required double gz}) {
    final before = (_curve, brakeHint);
    _now = t;
    final last = _last;
    _last = t;
    if (last == null) {
      _gx = ax;
      _gy = ay;
      _gz = az;
      return false;
    }
    final dt = (t - last).inMicroseconds / 1e6;
    // Learn gravity only while the phone feels about 1 g, so that braking
    // and curves do not bend it.
    final felt = math.sqrt(ax * ax + ay * ay + az * az);
    final calm = (felt - _g).abs() < 0.5;
    final k = dt <= 0 || !calm ? 0.0 : math.min(1.0, dt / _tau);
    _gx += (ax - _gx) * k;
    _gy += (ay - _gy) * k;
    _gz += (az - _gz) * k;
    final gn = math.sqrt(_gx * _gx + _gy * _gy + _gz * _gz);
    if (gn < 1) return false;
    final (ux, uy, uz) = (_gx / gn, _gy / gn, _gz / gn);

    // Linear acceleration and its horizontal part.
    final lx = ax - _gx, ly = ay - _gy, lz = az - _gz;
    final up = lx * ux + ly * uy + lz * uz;
    final hx = lx - up * ux, hy = ly - up * uy, hz = lz - up * uz;
    final horizontal = math.sqrt(hx * hx + hy * hy + hz * hz);

    _gyroYaw = gx * ux + gy * uy + gz * uz;
    _gyroAt = t;
    final sideways = _sideways(t);
    final along = math.sqrt(math.max(0, horizontal * horizontal - sideways * sideways));

    _updateCurve(t, sideways);
    _updateBrake(t, along);
    return before != (_curve, brakeHint);
  }

  /// The direction of travel in degrees, from consecutive positions, at time
  /// [t]. The turn rate over about one second gives the sideways force where
  /// the gyroscope does not. Returns true if the curve hint changed.
  bool course(Duration t, double degrees) {
    final before = _curve;
    _now = t;
    _courses.add((t, degrees));
    _courses.removeWhere((e) => t - e.$1 > const Duration(milliseconds: 2500));
    final older = _courses.lastWhere((e) => t - e.$1 >= const Duration(milliseconds: 900),
        orElse: () => (t, degrees));
    final dt = (t - older.$1).inMicroseconds / 1e6;
    final turn = ((degrees - older.$2 + 540) % 360) - 180;
    _courseYaw = dt <= 0 ? 0 : turn * math.pi / 180 / dt;
    _courseAt = t;
    _updateCurve(t, _sideways(t));
    return before != _curve;
  }

  /// Speed times the stronger fresh turn rate.
  double _sideways(Duration t) {
    bool fresh(Duration? at, Duration age) => at != null && t - at <= age;
    final gyro = fresh(_gyroAt, const Duration(milliseconds: 500)) ? _gyroYaw.abs() : 0.0;
    final course = fresh(_courseAt, const Duration(milliseconds: 1500)) ? _courseYaw.abs() : 0.0;
    return _speed * math.max(gyro, course);
  }

  void _updateCurve(Duration t, double sideways) {
    if (_speed < _curveMinSpeed) {
      _curve = false;
      _curveSince = _calmSince = null;
      return;
    }
    if (sideways >= curveOn) {
      _calmSince = null;
      _curveSince ??= t;
      if (t - _curveSince! >= curveHold) _curve = true;
    } else {
      _curveSince = null;
      if (_curve && sideways < curveOff) {
        _calmSince ??= t;
        if (t - _calmSince! >= curveRelease) {
          _curve = false;
          _calmSince = null;
        }
      } else {
        _calmSince = null;
      }
    }
  }

  void _updateBrake(Duration t, double along) {
    if (along >= brakeOn) {
      if (_brakeSince == null) {
        _brakeSince = t;
        _brakeStartSpeed = _speed;
      }
      if (t - _brakeSince! >= brakeHold && _brakeStartSpeed >= brakeMinSpeed) {
        _brakeStrong = true;
        _confirmBrake(t);
      }
    } else {
      _brakeSince = null;
    }
  }

  /// The force alone could be speeding up: the speed must have dropped too.
  void _confirmBrake(Duration t) {
    if (!_brakeStrong) return;
    final start = _brakeStartSpeed;
    if (_speed <= start - 2.0) {
      final until = _brakeUntil;
      final pausing = until != null && t >= until && t < until + brakePause;
      if (!pausing) _brakeUntil = t + brakeShow;
      _brakeStrong = false;
    } else if (_brakeSince == null && _speeds.isNotEmpty && _speed >= start) {
      _brakeStrong = false; // it was not braking
    }
  }
}
