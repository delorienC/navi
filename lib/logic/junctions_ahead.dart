import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/speed_way.dart';
import 'game/sign_kind.dart';
import 'way_ahead.dart';

/// The place where a sign about right of way belongs: just before the junction
/// it speaks of, not where the driver happened to say it.
class JunctionsAhead {
  /// How far ahead (m) the junction of a sign may lie. "Vorfahrt" stands up to
  /// 250 m before it, the others stand at the junction itself.
  static const reach = {SignKind.priority: 250.0, SignKind.priorityRoad: 100.0, SignKind.giveWay: 100.0};

  /// Said at the junction or just past it still means that one (m). The
  /// priority road is often signed behind the junction.
  static const _past = 15.0, _pastPriorityRoad = 30.0;

  /// The sign stands this far before the middle of the junction (m).
  static const before = 12.0;

  /// A road leaves the way if it is this far beside it after [_arm] metres.
  static const _leaves = 8.0, _arm = 20.0;

  /// Where a sign of [kind] said at [at] belongs; null if it is none of these
  /// or no junction is known near it: then it stays where it was said.
  static ({LatLng at, double? bearing})? place(SignKind kind, LatLng at, WayAhead way, Iterable<SpeedWay> ways) {
    final far = reach[kind];
    final said = far == null ? null : way.along(at, null);
    if (far == null || said == null) return null;
    final past = kind == SignKind.priorityRoad ? _pastPriorityRoad : _past;
    double? best;
    for (final m in _along(at, said - past, said + far, way, ways)) {
      if (best == null || (m - said).abs() < (best - said).abs()) best = m;
    }
    if (best == null) return null;
    final m = math.max(0.0, best - before);
    final to = way.pointAt(m), from = way.pointAt(math.max(0, m - 10));
    return (at: to, bearing: distanceMeters(from, to) < 1 ? null : bearingDegrees(from, to));
  }

  /// Metres from [at] on the way to the next junction behind it, null if none is known
  /// within [_next].
  static double? after(LatLng at, WayAhead way, Iterable<SpeedWay> ways) {
    final here = way.along(at, null);
    if (here == null) return null;
    final all = _along(at, here, here + _next, way, ways);
    return all.isEmpty ? null : all.reduce(math.min) - here;
  }

  static const _next = 250.0;

  /// The junctions from metre [from] to metre [to] of the way, all near [at].
  static List<double> _along(LatLng at, double from, double to, WayAhead way, Iterable<SpeedWay> ways) => [
    for (final w in ways)
      if (w.open)
        for (var i = 0; i < w.points.length; i++)
          if (distanceMeters(w.points[i], at) <= to - from + 5)
            if (way.along(w.points[i], null, within: 3) case final m? when m >= from && m <= to)
              if (_armLeaves(w, i, 1, way) || _armLeaves(w, i, -1, way)) m,
  ];

  /// True if the road, followed from its point [i] in direction [step], runs
  /// away from the way: a road that joins, not the next piece of the same one.
  static bool _armLeaves(SpeedWay w, int i, int step, WayAhead way) {
    final end = step > 0 ? w.cumulative.last : 0.0;
    if ((end - w.cumulative[i]).abs() < _arm / 2) return false;
    final m = step > 0 ? math.min(end, w.cumulative[i] + _arm) : math.max(end, w.cumulative[i] - _arm);
    return way.along(pointAlong(w.points, w.cumulative, m), null, within: _leaves) == null;
  }
}
