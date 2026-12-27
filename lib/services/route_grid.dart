import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'geo_math.dart';

/// Which parts of a route lie near a place: looking at every point of a long
/// route for every report stops the screen for seconds.
class RouteGrid {
  final RouteResult route;
  final _cells = <int, List<int>>{}; // segments, in their order
  RouteGrid(this.route) {
    final pts = route.points;
    for (var i = 0; i + 1 < pts.length; i++) {
      final a = pts[i], b = pts[i + 1];
      final parts = (distanceMeters(a, b) / 300).ceil() + 1;
      int? last;
      for (var k = 0; k <= parts; k++) {
        final key = _key(
          _row(a.latitude + (b.latitude - a.latitude) * k / parts),
          _column(a.longitude + (b.longitude - a.longitude) * k / parts),
        );
        if (key == last) continue;
        last = key;
        final cell = _cells[key] ??= [];
        if (cell.isEmpty || cell.last != i) cell.add(i);
      }
    }
  }

  /// A cell is at least 550 m high and wide up to 60 degrees north.
  static int _row(double lat) => (lat * 200).floor();
  static int _column(double lon) => (lon * 100).floor();
  static int _key(int row, int column) => row * 100000 + column;

  /// As far as [project] sees for sure (m).
  static const reach = 250.0;

  /// Like [projectOnLine] on the route for a place at most [reach] from it;
  /// null if the route is farther away.
  LineProjection? project(LatLng p, {double? heading}) {
    LineProjection? best;
    final row = _row(p.latitude), column = _column(p.longitude);
    for (var y = row - 1; y <= row + 1; y++) {
      for (var x = column - 1; x <= column + 1; x++) {
        final segments = _cells[_key(y, x)];
        if (segments == null) continue;
        // Neighbours in the list are mostly neighbours on the route.
        for (var i = 0; i < segments.length;) {
          var j = i;
          while (j + 1 < segments.length && segments[j + 1] == segments[j] + 1) {
            j++;
          }
          final hit = projectOnLine(
            p,
            route.points,
            route.cumulative,
            fromSegment: segments[i],
            toSegment: segments[j],
            heading: heading,
          );
          if (best == null || hit.offset < best.offset || (hit.offset == best.offset && hit.along < best.along)) {
            best = hit;
          }
          i = j + 1;
        }
      }
    }
    return best;
  }
}
