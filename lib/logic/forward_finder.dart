import 'dart:math' as math;

import 'axes_math.dart';
import 'drive_hints.dart' show Axes;

/// Finds in which direction the car drives, seen from the phone: when the car gets
/// faster the phone feels it from ahead, when it brakes from behind. What it felt is
/// compared with the speed of the GPS, stretch by stretch; the line through it is the
/// direction, and gravity is the part that does not change along.
class ForwardFinder {
  /// So much counts what came before, from one to the next.
  static const _keeps = .99;

  /// Less change of speed than this tells nothing ((m/s)^2), and so many stretches at least.
  static const _leastChange = 3.0, _leastCount = 6.0;

  /// The stretches lie over each other: three of them tell as much as one.
  static const _overlap = 3.0;

  /// The phone must feel about what the GPS tells (1): else it slid about or was held.
  static const _weakest = .5, _strongest = 1.5;

  static const _zero = (x: 0.0, y: 0.0, z: 0.0);

  double _n = 0, _v = 0, _vv = 0, _p = 0, _vp = 0;
  Axes _f = _zero, _vf = _zero;

  /// The sums of what was felt times its x, its y and its z.
  Axes _fx = _zero, _fy = _zero, _fz = _zero;

  /// One stretch: the car got [faster] (m/s2) and the phone [felt] (m/s2), of which the
  /// curve pushed it by [left] (m/s2).
  void add(double faster, Axes felt, [double left = 0]) {
    _n = _n * _keeps + 1;
    _v = _v * _keeps + faster;
    _vv = _vv * _keeps + faster * faster;
    _p = _p * _keeps + left;
    _vp = _vp * _keeps + faster * left;
    _f = _f * _keeps + felt;
    _vf = _vf * _keeps + felt * faster;
    _fx = _fx * _keeps + felt * felt.x;
    _fy = _fy * _keeps + felt * felt.y;
    _fz = _fz * _keeps + felt * felt.z;
  }

  void clear() {
    _n = _v = _vv = _p = _vp = 0;
    _f = _vf = _fx = _fy = _fz = _zero;
  }

  /// The direction of the car and how wrong it may be (radians); null while too little
  /// is known. [rest] is what the speed does not explain (m/s2): hills and a GPS that
  /// tells late push along the road, that does not bend the direction. Curves do, if the
  /// car speeds up in them: [ahead] is [bent] so far (radians) to the left of the road.
  ({Axes ahead, double error, double rest, double bent})? get found {
    if (_n < _leastCount) return null;
    final change = _vv - _v * _v / _n;
    if (change < _leastChange) return null;
    final ahead = (_vf - _f * (_v / _n)) * (1 / change), size = ahead.size;
    if (size < _weakest || size > _strongest) return null;
    final a = ahead.unit, mean = _f.dot(a);
    final all = _fx.x + _fy.y + _fz.z - _f.dot(_f) / _n;
    final along = a.x * _fx.dot(a) + a.y * _fy.dot(a) + a.z * _fz.dot(a) - mean * mean / _n;
    final aside = math.max(0.0, all - along) / 2, rest = math.max(0.0, all - size * size * change);
    return (
      ahead: ahead,
      error: math.sqrt(_overlap * aside / (_n - 2) / change) / size,
      rest: math.sqrt(rest / _n),
      bent: math.atan((_vp - _v * _p / _n) / change),
    );
  }
}
