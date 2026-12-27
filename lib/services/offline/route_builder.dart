import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../models.dart';
import '../geo_math.dart';
import 'graph.dart';
import 'maneuvers.dart';
import 'search.dart';

/// A route as OSRM would answer it, from the edges of [path]. [to] is the place
/// asked for (it may lie beside the road).
RouteResult buildRoute(Graph g, List<int> path, LatLng to) {
  final points = <LatLng>[], times = <double>[], starts = <int>[];
  var time = 0.0;
  for (var k = 0; k < path.length; k++) {
    final e = path[k], road = g.road(e);
    if (k > 0) time += turnCost(g, path[k - 1], e);
    starts.add(math.max(0, points.length - 1));
    final indices = g.points(e).toList();
    var gone = 0.0;
    for (var j = 0; j < indices.length; j++) {
      final i = indices[j];
      if (j > 0) {
        final h = indices[j - 1];
        gone += g.metres(road.lat[h], road.lon[h], road.lat[i], road.lon[i]);
      }
      if (j == 0 && points.isNotEmpty) continue;
      points.add(LatLng(road.lat[i] / 1e5, road.lon[i] / 1e5));
      times.add(time + gone / g.pace(e));
    }
    time += g.time(e);
  }
  final cumulative = cumulativeDistances(points);

  final marks = <(int, Maneuver, int)>[
    (0, Maneuver(type: 'depart', location: points.first), 0),
    for (final t in maneuvers(g, path))
      (
        starts[t.at],
        Maneuver(
          type: t.type,
          modifier: t.modifier,
          exit: t.exit,
          exitAngle: t.exitAngle,
          location: points[starts[t.at]],
        ),
        t.on,
      ),
    (points.length - 1, Maneuver(type: 'arrive', modifier: _sideOf(points, to), location: points.last), -1),
  ];
  final steps = <RouteStep>[];
  for (var i = 0; i < marks.length; i++) {
    final (p, maneuver, on) = marks[i];
    final next = i + 1 < marks.length ? marks[i + 1].$1 : p;
    var name = '', ref = '';
    if (on >= 0) {
      // A nameless ramp is called after the road it leads to.
      var k = on;
      while (k + 1 < path.length && g.road(path[k]).type.kind.isLink && _nameless(g, path[k])) {
        k++;
      }
      name = g.road(path[k]).name;
      ref = g.road(path[k]).ref.replaceAll(';', ' / ');
    }
    steps.add(
      RouteStep(
        maneuver: maneuver,
        name: name,
        ref: ref.isEmpty ? null : ref,
        distance: cumulative[next] - cumulative[p],
        duration: times[next] - times[p],
        alongRoute: cumulative[p],
      ),
    );
  }
  return RouteResult(
    points: points,
    steps: steps,
    distance: cumulative.last,
    duration: time,
    mode: TravelMode.car,
    cumulative: cumulative,
    offline: true,
  );
}

bool _nameless(Graph g, int edge) => g.road(edge).name.isEmpty && g.road(edge).ref.isEmpty;

/// On which side of the end of the road the destination lies, or null.
String? _sideOf(List<LatLng> points, LatLng to) {
  if (points.length < 2 || distanceMeters(points.last, to) < 8) return null;
  final road = bearingDegrees(points[points.length - 2], points.last);
  final angle = (bearingDegrees(points.last, to) - road + 540) % 360 - 180;
  if (angle.abs() < 30 || angle.abs() > 150) return null;
  return angle > 0 ? 'right' : 'left';
}
