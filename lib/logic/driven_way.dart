import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import 'detour.dart';

/// What the driver showed on this drive: the way driven, which nobody wants
/// to go back, and the stretches of routes left on purpose.
class DrivenWay {
  static const _step = 25.0, _gap = 500.0, keep = 40000.0;

  /// So much of a route after the place where it was left counts as refused.
  static const refusedAfter = 2000.0;
  static const _mostLeft = 8;

  final _way = <LatLng>[];
  final _left = <({List<LatLng> way, double at})>[];

  /// Metres of [_way], and all metres driven.
  double _metres = 0, _odometer = 0;

  /// A stretch left counts only after so many metres on another road: who
  /// just stops for fuel wants to go on along it.
  static const meant = 500.0;

  void add(LatLng p) {
    if (_way.isNotEmpty) {
      final d = distanceMeters(_way.last, p);
      if (d < _step) return;
      if (d > _gap) {
        _way.clear(); // a jump: what lies between is not known
        _metres = 0;
      } else {
        _metres += d;
        _odometer += d;
      }
    }
    _way.add(p);
    while (_metres > keep) {
      _metres -= distanceMeters(_way[0], _way[1]);
      _way.removeAt(0);
    }
  }

  /// [route] was left at [along] metres, [until] where the car comes back to it.
  void left(RouteResult route, double along, {double? until}) {
    final part = routeSlice(route, along + 30, math.min(along + refusedAfter, until ?? double.infinity));
    if (part.length < 2) return;
    _left.add((way: part, at: _odometer));
    if (_left.length > _mostLeft) _left.removeAt(0);
  }

  /// Back along the way driven, and on along the stretches left: not wanted.
  List<LatLng> get back => _way.length > 1 ? _way.reversed.toList() : const [];
  List<List<LatLng>> get refused => _meant.toList();

  Iterable<List<LatLng>> get _meant => [
    for (final l in _left)
      if (_odometer - l.at >= meant) l.way,
  ];

  void clear() {
    _way.clear();
    _left.clear();
    _metres = _odometer = 0;
  }

  /// Metres in the first 20 km of [r] that lead back along the way driven.
  double backOn(RouteResult r) => _way.length < 2 ? 0 : _along(r, [_way.reversed.toList()]);

  /// Metres in the first 20 km of [r] on stretches left on purpose.
  double leftOn(RouteResult r) => _along(r, _meant);

  static double _along(RouteResult r, Iterable<List<LatLng>> ways) {
    const every = 200.0, far = 20000.0;
    final lines = [for (final w in ways) (w, cumulativeDistances(w))];
    if (lines.isEmpty) return 0;
    var sum = 0.0;
    for (var at = every; at + 20 < r.lineLength && at <= far; at += every) {
      final p = pointAlong(r.points, r.cumulative, at);
      final course = bearingDegrees(p, pointAlong(r.points, r.cumulative, at + 20));
      for (final (way, along) in lines) {
        final on = projectOnLine(p, way, along);
        if (on.offset > 25) continue;
        final a = pointAlong(way, along, on.along - 15), b = pointAlong(way, along, on.along + 15);
        if (distanceMeters(a, b) < 5 || angleBetween(course, bearingDegrees(a, b)) > 60) continue;
        sum += every;
        break;
      }
    }
    return sum;
  }
}
