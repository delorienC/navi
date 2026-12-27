import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'geo_math.dart';
import 'osm_points.dart';
import 'route_boxes.dart';

/// Lights this close (m) behind the first of a junction belong to it: the stop
/// line, the crossings and the lights of the other direction. Compared with the
/// stop lines of six drives in Hesse: at most one light more or less.
const junctionLength = 45.0;

/// Lights farther (m) from the line than this stand at another road.
const _beside = 4.0;

/// How often one passes lights that are [along] the way (m).
int junctionsAt(List<double> along) {
  var count = 0, first = double.negativeInfinity;
  for (final m in along..sort()) {
    if (m - first < junctionLength) continue;
    first = m;
    count++;
  }
  return count;
}

/// The traffic lights on [r] out of [lights]: lat, lon, lat, lon … in 1e-5 degrees.
int lightsOnRoute(RouteResult r, List<int> lights) {
  const cell = 100;
  final beside = <int>{};
  for (var i = 0; i + 1 < r.points.length; i++) {
    final a = r.points[i], b = r.points[i + 1];
    final steps = (r.cumulative[i + 1] - r.cumulative[i]) ~/ 50 + 1;
    for (var k = 0; k <= steps; k++) {
      final y = ((a.latitude + (b.latitude - a.latitude) * k / steps) * 1e5).round() ~/ cell;
      final x = ((a.longitude + (b.longitude - a.longitude) * k / steps) * 1e5).round() ~/ cell;
      beside.add(y * 1000000 + x);
    }
  }
  bool close(int y, int x) {
    for (var i = -1; i <= 1; i++) {
      for (var j = -1; j <= 1; j++) {
        if (beside.contains((y + i) * 1000000 + x + j)) return true;
      }
    }
    return false;
  }

  final line = RouteBoxes(r), along = <double>[];
  for (var i = 0; i + 1 < lights.length; i += 2) {
    if (!close(lights[i] ~/ cell, lights[i + 1] ~/ cell)) continue;
    final on = line.project(LatLng(lights[i] / 1e5, lights[i + 1] / 1e5));
    if (on.offset < _beside) along.add(on.along);
  }
  return junctionsAt(along);
}

/// The same for a route the server made; null if the places of the lights are
/// not known.
int? lightsAlong(RouteResult r, OsmPoints points) {
  if (!points.ready) return null;
  const part = 2000.0, room = 0.0004;
  final along = <double>[];
  var from = 0;
  while (from < r.points.length - 1) {
    var to = from + 1;
    while (to < r.points.length - 1 && r.cumulative[to] - r.cumulative[from] < part) {
      to++;
    }
    final lat = [for (var i = from; i <= to; i++) r.points[i].latitude]..sort();
    final lon = [for (var i = from; i <= to; i++) r.points[i].longitude]..sort();
    for (final p in points.around(
      south: lat.first - room,
      north: lat.last + room,
      west: lon.first - room,
      east: lon.last + room,
    )) {
      if (p.kind != OsmPointKind.light) continue;
      final on = projectOnLine(p.at, r.points, r.cumulative, fromSegment: from, toSegment: to - 1);
      if (on.offset < _beside) along.add(on.along);
    }
    from = to;
  }
  return junctionsAt(along);
}
