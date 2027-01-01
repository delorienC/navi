import 'dart:math' as math;

import 'axes_math.dart';
import 'drive_hints.dart' show Axes;

/// Finds in which direction the car drives, seen from the phone: when the car gets
/// faster the phone feels it from ahead, when it brakes from behind. What it felt is
/// compared second by second with the speed of the GPS; the line through it is the
/// direction, and gravity is the part that does not change along.
class ForwardFinder {
  /// So much counts what came before, from second to second.
  static const _keeps = .99;

  /// Less change of speed than this tells nothing ((m/s)^2), and so many seconds at least.
  static const _leastChange = 4.0, _leastCount = 8.0;

  /// The phone must feel about what the GPS tells (1): else it slid about or was held.
  static const _weakest = .5, _strongest = 1.5;

  static const _zero = (x: 0.0, y: 0.0, z: 0.0);

  double _n = 0, _v = 0, _vv = 0, _ff = 0;
  Axes _f = _zero, _vf = _zero;

  /// One second: the car got [faster] (m/s2) and the phone [felt] (m/s2).
  void add(double faster, Axes felt) {
    _n = _n * _keeps + 1;
    _v = _v * _keeps + faster;
    _vv = _vv * _keeps + faster * faster;
    _f = _f * _keeps + felt;
    _vf = _vf * _keeps + felt * faster;
    _ff = _ff * _keeps + felt.dot(felt);
  }

  void clear() {
    _n = _v = _vv = _ff = 0;
    _f = _vf = _zero;
  }

  /// The direction of the car and how wrong it may be (radians); null while too little
  /// is known.
  ({Axes ahead, double error})? get found {
    if (_n < _leastCount) return null;
    final change = _vv - _v * _v / _n;
    if (change < _leastChange) return null;
    final ahead = (_vf - _f * (_v / _n)) * (1 / change), size = ahead.size;
    if (size < _weakest || size > _strongest) return null;
    final noise = math.max(0.0, _ff - _f.dot(_f) / _n - size * size * change) / 2;
    return (ahead: ahead, error: math.sqrt(noise / (_n - 2) / change) / size);
  }
}
