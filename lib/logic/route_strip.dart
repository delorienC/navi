import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/offline/graph.dart';

/// Tells fast where a point lies along a route: the route's pieces are sorted
/// into squares of the map. Places are given in 1e-5 degrees.
class RouteStrip {
  /// Side of a square; also the farthest that can be asked for (1e-5 degrees).
  static const _side = 100;

  final double _lonMetres;
  final _y = <double>[], _x = <double>[], _at = <double>[];
  final _squares = <int, List<int>>{};

  /// The part of [route] from [start] metres on.
  RouteStrip(List<LatLng> route, List<double> cumulative, double start, this._lonMetres) {
    for (var i = 0; i < route.length; i++) {
      if (i + 1 < route.length && cumulative[i + 1] < start) continue;
      _y.add(route[i].latitude * 1e5);
      _x.add(route[i].longitude * 1e5);
      _at.add(cumulative[i]);
      final n = _y.length - 1;
      if (n == 0) continue;
      final steps = math.max((_y[n] - _y[n - 1]).abs(), (_x[n] - _x[n - 1]).abs()) ~/ _side + 1;
      for (var s = 0; s <= steps; s++) {
        final key = _square(_y[n - 1] + (_y[n] - _y[n - 1]) * s / steps, _x[n - 1] + (_x[n] - _x[n - 1]) * s / steps);
        final list = _squares[key] ??= [];
        if (list.isEmpty || list.last != n) list.add(n);
      }
    }
  }

  static int _square(double y, double x) => (y / _side).floor() * 1000000 + (x / _side).floor();

  /// The metres along the route next to the place, null if it is farther away
  /// than [within] metres (at most 70). [fits]: whether a place on the route can be
  /// meant; where the route crosses itself the nearest one may be the wrong one.
  double? along(int lat, int lon, {required double within, bool Function(double metres)? fits}) {
    var best = within * within;
    double? found;
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        for (final n in _squares[_square(lat + dy * _side * 1.0, lon + dx * _side * 1.0)] ?? const <int>[]) {
          final (d2, t) = _toSegment(_y[n - 1], _x[n - 1], _y[n], _x[n], lat * 1.0, lon * 1.0, _lonMetres);
          if (d2 > best) continue;
          final at = _at[n - 1] + (_at[n] - _at[n - 1]) * t;
          if (fits != null && !fits(at)) continue;
          best = d2;
          found = at;
        }
      }
    }
    return found;
  }

  /// Squared distance (m) of a place from a line, and where on it (0 to 1).
  static (double, double) _toSegment(double ay, double ax, double by, double bx, double y, double x, double lonMetres) {
    final py = (ay - y) * unitMetres, px = (ax - x) * lonMetres;
    final dy = (by - ay) * unitMetres, dx = (bx - ax) * lonMetres;
    final len2 = dy * dy + dx * dx;
    final t = len2 == 0 ? 0.0 : (-(py * dy + px * dx) / len2).clamp(0.0, 1.0);
    final qy = py + t * dy, qx = px + t * dx;
    return (qy * qy + qx * qx, t);
  }

  /// How far (m) the place lies from [edge], and the direction of the edge there.
  static (double, double) beside(Graph g, int edge, int lat, int lon) {
    final r = g.road(edge);
    var best = double.infinity, course = 0.0;
    int? before;
    for (final i in g.points(edge)) {
      final h = before;
      before = i;
      if (h == null) continue;
      final (d2, _) = _toSegment(
        r.lat[h] * 1.0,
        r.lon[h] * 1.0,
        r.lat[i] * 1.0,
        r.lon[i] * 1.0,
        lat * 1.0,
        lon * 1.0,
        g.lonMetres,
      );
      if (d2 >= best) continue;
      best = d2;
      course = math.atan2((r.lon[i] - r.lon[h]) * g.lonMetres, (r.lat[i] - r.lat[h]) * unitMetres) * 180 / math.pi;
    }
    return (math.sqrt(best), course % 360);
  }
}
