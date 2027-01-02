import 'dart:math' as math;

import 'axes_math.dart';
import 'drive_hints.dart' show Axes;
import 'forward_finder.dart';

/// Compares what the phone felt with the speed of the GPS over [_span], so that it does
/// not matter when exactly a fix comes; and for some delays, as the GPS tells late.
class ForwardSearch {
  static const _span = Duration(milliseconds: 2700), _longest = Duration(milliseconds: 4500);
  static const _step = Duration(milliseconds: 500), _every = Duration(milliseconds: 90);

  /// So many delays are tried: up to 2 seconds.
  static const _delays = 5;

  /// A curve pushes the phone aside: such stretches do not count (m/s2).
  static const _straight = .4;

  static const _nothing = (x: 0.0, y: 0.0, z: 0.0);

  final _finders = [for (var i = 0; i < _delays; i++) ForwardFinder()];

  /// All that was felt and turned since the start, now and then.
  final _felt = <({Duration at, Axes sum, double turned})>[];
  Axes _sum = _nothing;
  double _turned = 0;
  bool _feelsTurns = false;

  /// The fixes: the speed and the way the course has turned, growing to the right.
  final _fixes = <({Duration at, double speed, double? course})>[];

  /// How many stretches of speeding up or braking were looked at.
  int tried = 0;

  /// [felt] (m/s2) and [spin] (rad/s, to the left) for [dt] seconds until [t].
  void sample(Duration t, Axes felt, double spin, double dt) {
    _sum = _sum + felt * dt;
    _turned += spin * dt;
    if (spin != 0) _feelsTurns = true;
    if (_felt.isNotEmpty && t - _felt.last.at < _every) return;
    _felt.add((at: t, sum: _sum, turned: _turned));
    while (t - _felt.first.at > _longest + _step * _delays) {
      _felt.removeAt(0);
    }
  }

  /// A fix with the speed (m/s) and the course (degrees).
  void fix(Duration t, double speed, double? course) {
    _fixes.add((at: t, speed: speed, course: course));
    while (t - _fixes.first.at > _longest) {
      _fixes.removeAt(0);
    }
    final from = _fixes.where((f) => t - f.at >= _span).lastOrNull;
    if (from == null) return;
    final seconds = (t - from.at).inMicroseconds / 1e6, faster = (speed - from.speed) / seconds;
    if (speed < .5 && from.speed < .5) return; // standing tells nothing
    final a = from.course, b = course;
    final bend = a == null || b == null ? 0.0 : ((b - a + 540) % 360 - 180) * math.pi / 180;
    final begin = _at(from.at - _step * (_delays - 1)) ?? _at(from.at), end = _at(t);
    if (begin == null || end == null) return;
    final pushed = math.max(bend.abs(), (end.turned - begin.turned).abs()) / seconds * math.max(speed, from.speed);
    if (pushed > _straight) return;
    for (var i = 0; i < _delays; i++) {
      final first = _at(from.at - _step * i), last = _at(t - _step * i);
      if (first == null || last == null) continue;
      // The course grows to the right.
      final left = (_feelsTurns ? last.turned - first.turned : -bend) / seconds * (speed + from.speed) / 2;
      _finders[i].add(faster, (last.sum - first.sum) * (1 / seconds), left);
    }
    if (faster.abs() > .5) tried++;
  }

  /// What was felt until [t], null if that is not known any more.
  ({Axes sum, double turned})? _at(Duration t) {
    for (var i = _felt.length - 1; i > 0; i--) {
      final a = _felt[i - 1], b = _felt[i];
      if (a.at > t) continue;
      final part = ((t - a.at).inMicroseconds / (b.at - a.at).inMicroseconds).clamp(0.0, 1.0);
      return (sum: a.sum + (b.sum - a.sum) * part, turned: a.turned + (b.turned - a.turned) * part);
    }
    return null;
  }

  /// The answer with the delay that fits best.
  ({Axes ahead, double error, double rest, double bent})? get found {
    final all = _finders.map((f) => f.found).nonNulls.toList()..sort((a, b) => a.rest.compareTo(b.rest));
    return all.firstOrNull;
  }

  /// The phone sits another way now.
  void clear() {
    _felt.clear();
    _fixes.clear();
    _sum = _nothing;
    _turned = 0;
    for (final f in _finders) {
      f.clear();
    }
  }
}
