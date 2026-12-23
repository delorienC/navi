import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';

/// The part of [route] between [from] and [to] metres, as a route of its own
/// (a saved return route used from the middle, or up to a place near it).
/// It starts with a "depart" step and ends with an "arrive" step.
RouteResult sliceRoute(RouteResult route, double from, double to) {
  final total = route.lineLength;
  final a = from.clamp(0.0, total).toDouble();
  final b = to.clamp(a, total).toDouble();
  final cum = route.cumulative;
  final pts = <LatLng>[pointAlong(route.points, cum, a)];
  for (var i = 0; i < route.points.length; i++) {
    if (cum[i] > a + 0.5 && cum[i] < b - 0.5) pts.add(route.points[i]);
  }
  pts.add(pointAlong(route.points, cum, b));
  final cumulative = cumulativeDistances(pts);
  final length = cumulative.last;

  // The step that covers the start gives the road name for the first stretch.
  RouteStep? covering;
  for (final s in route.steps) {
    if (s.alongRoute <= a + 5) covering = s;
  }
  final kept = [
    for (final s in route.steps)
      if (s.alongRoute > a + 5 &&
          s.alongRoute < b - 5 &&
          s.maneuver.type != 'depart' &&
          s.maneuver.type != 'arrive')
        s,
  ];

  final steps = <RouteStep>[
    RouteStep(
      maneuver: Maneuver(type: 'depart', location: pts.first),
      name: covering?.name ?? '',
      ref: covering?.ref,
      destinations: covering?.destinations,
      distance: 0,
      duration: 0,
    )..alongRoute = 0,
    for (final s in kept)
      RouteStep(
        maneuver: s.maneuver,
        name: s.name,
        ref: s.ref,
        destinations: s.destinations,
        distance: 0,
        duration: 0,
      )..alongRoute = s.alongRoute - a,
    RouteStep(
      maneuver: Maneuver(type: 'arrive', location: pts.last),
      name: '',
      distance: 0,
      duration: 0,
    )..alongRoute = length,
  ];
  final duration = total <= 0 ? 0.0 : route.duration * (length / total);
  // Distance and time of every step: up to the next one.
  final withLengths = <RouteStep>[];
  for (var i = 0; i < steps.length; i++) {
    final s = steps[i];
    final d = i + 1 < steps.length ? steps[i + 1].alongRoute - s.alongRoute : 0.0;
    withLengths.add(RouteStep(
      maneuver: s.maneuver,
      name: s.name,
      ref: s.ref,
      destinations: s.destinations,
      distance: d,
      duration: length <= 0 ? 0 : duration * d / length,
      alongRoute: s.alongRoute,
    ));
  }
  return RouteResult(
    points: pts,
    steps: withLengths,
    distance: length,
    duration: duration,
    mode: route.mode,
    cumulative: cumulative,
    stored: route.stored,
    offline: route.offline,
  );
}
