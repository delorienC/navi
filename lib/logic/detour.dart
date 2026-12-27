import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import 'road_report.dart';
import '../services/routing_service.dart';

/// How far a route may pass a closure or a jam and still count as avoiding it.
const detourClearance = 50.0;

/// How far ahead on the route a closure or a jam is put, in metres.
const reportAhead = 250.0;

/// Does [route] pass within [clearance] metres of [point]?
bool passesNear(RouteResult route, LatLng point, {double clearance = detourClearance}) =>
    projectOnLine(point, route.points, route.cumulative).offset < clearance;

/// The first of [routes] that keeps [clearance] metres from every point in
/// [avoid]; null if there is none.
RouteResult? firstAvoiding(List<RouteResult> routes, List<LatLng> avoid,
    {double clearance = detourClearance}) {
  for (final r in routes) {
    if (avoid.every((p) => !passesNear(r, p, clearance: clearance))) return r;
  }
  return null;
}

/// The point [metres] ahead of [along] on [route], or null when the end of the
/// route is closer than that (nothing to avoid before the destination).
LatLng? pointAhead(RouteResult route, double along, {double metres = reportAhead}) {
  final at = along + metres;
  if (route.cumulative.isEmpty || at >= route.cumulative.last - 50) return null;
  return pointAlong(route.points, route.cumulative, at);
}

enum DetourStatus {
  /// A route that avoids the points was found.
  found,

  /// The server answered, but every route passes the points.
  none,

  /// The server could not be asked.
  failed,
}

class DetourResult {
  final DetourStatus status;
  final RouteResult? route;

  /// All routes of the answer, in case the caller wants to show them.
  final List<RouteResult> routes;

  const DetourResult(this.status, {this.route, this.routes = const []});
}

/// Asks the (free) routing server for alternatives and takes the first that
/// avoids [avoid]. The server cannot close a road itself, so this is the only
/// way: if all alternatives pass the point, it says so honestly.
Future<DetourResult> findDetour(
  RoutingService router, {
  required LatLng from,
  required LatLng to,
  required TravelMode mode,
  required List<LatLng> avoid,
  double? heading,
}) async {
  List<RouteResult> routes;
  try {
    try {
      routes = await router.route(from, to,
          mode: mode, alternatives: true, startBearing: heading, avoid: avoid);
    } on RoutingException catch (e) {
      if (heading == null || e.unreachable) rethrow;
      routes = await router.route(from, to, mode: mode, alternatives: true, avoid: avoid);
    }
  } catch (_) { // the driver is told that no detour was found
    return const DetourResult(DetourStatus.failed);
  }
  final route = firstAvoiding(routes, avoid);
  if (route == null) return DetourResult(DetourStatus.none, routes: routes);
  return DetourResult(DetourStatus.found, route: route, routes: routes);
}

/// The part of [route] from [from] to [to] metres along it, for drawing.
List<LatLng> routeSlice(RouteResult route, double from, double to) {
  final cum = route.cumulative;
  if (cum.length < 2 || to <= from) return const [];
  final a = from.clamp(0.0, cum.last), b = to.clamp(0.0, cum.last);
  return [
    pointAlong(route.points, cum, a),
    for (var i = 0; i < route.points.length; i++)
      if (cum[i] > a && cum[i] < b) route.points[i],
    pointAlong(route.points, cum, b),
  ];
}

/// The line to draw for roadworks: on [route] the 150 m before the mark while
/// they go on, the stretch from the mark to the end once ended. Off the
/// route nothing: a straight line would cut across the map, the sign at the
/// mark is enough.
List<LatLng> roadworksLine(RoadReport w, RouteResult? route) {
  if (w.ahead) return const []; // announced, not reached: no stretch yet
  final end = w.end;
  if (route != null) {
    final a = projectOnLine(w.position, route.points, route.cumulative);
    if (end == null) {
      return a.offset > detourClearance ? const [] : routeSlice(route, a.along - 150, a.along);
    }
    final b = projectOnLine(end, route.points, route.cumulative);
    if (a.offset <= detourClearance && b.offset <= detourClearance && b.along > a.along) {
      return routeSlice(route, a.along, b.along);
    }
  }
  return const [];
}
