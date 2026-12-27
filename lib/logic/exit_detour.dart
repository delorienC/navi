import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/exit_service.dart';
import '../services/geo_math.dart';
import '../services/overpass_service.dart';
import '../services/road_class.dart';
import '../services/routing_service.dart';
import 'detour.dart';

/// The exit must be this far ahead, so there is time to get into the lane.
const exitMinAhead = 300.0;

/// The exit may be this far ahead at most.
const exitMaxAhead = 15000.0;

/// How far along the ramp the route is made to pass, in metres.
const rampPointAt = 120.0;

/// The new route may be this many times as long as what was left of the old.
const maxDetourFactor = 3.0;

/// A junction must lie this close to the route to be on it, in metres.
const _onRoute = 25.0;

enum ExitStatus {
  /// A route over the next exit was found.
  found,

  /// There is no exit ahead (or the exit data could not be had).
  noExit,

  /// The exit is there, but no sensible route avoids the point.
  noRoute,

  /// The routing server could not be asked.
  failed,
}

class ExitDetour {
  final ExitStatus status;
  final RouteResult? route;
  final Junction? exit;

  /// Metres from the car to the exit along the old route.
  final double? exitDistance;

  const ExitDetour(this.status, {this.route, this.exit, this.exitDistance});
}

/// Is the point [metres] ahead on a motorway? Judged from the road number of
/// the route step, so it needs no request.
bool onMotorway(RouteResult route, double at) =>
    roadClassFromSteps(route.steps, at) == RoadClass.motorway;

/// Points along [route] from [from] to [to], at most [gap] metres apart.
List<LatLng> sampleRoute(
  RouteResult route,
  double from,
  double to, {
  double gap = 250,
}) {
  final end = to.clamp(0.0, route.cumulative.last);
  return [
    for (var m = from; m < end; m += gap)
      pointAlong(route.points, route.cumulative, m),
    pointAlong(route.points, route.cumulative, end),
  ];
}

/// A junction on the route with its place along it.
typedef OnRoute = ({Junction junction, double along});

/// The junctions that lie on [route] between [from] and [to] metres along it,
/// nearest first.
List<OnRoute> junctionsOnRoute(
  RouteResult route,
  List<Junction> all,
  double from,
  double to,
) {
  final out = <OnRoute>[];
  for (final j in all) {
    final p = projectOnLine(j.at, route.points, route.cumulative);
    if (p.offset > _onRoute || p.along < from || p.along > to) continue;
    if (j.hasExit && !_leavesForward(route, p, j)) continue;
    out.add((junction: j, along: p.along));
  }
  out.sort((a, b) => a.along.compareTo(b.along));
  return out;
}

/// An exit ramp of the other carriageway leaves against the driving direction.
bool _leavesForward(RouteResult route, LineProjection p, Junction j) {
  final ahead = route
      .points[p.segment + 1 < route.points.length ? p.segment + 1 : p.segment];
  final ramp = rampPoint(j.exitRamp, 60);
  return angleBetween(
        bearingDegrees(route.points[p.segment], ahead),
        bearingDegrees(j.at, ramp),
      ) <=
      80;
}

/// The point [metres] along a ramp (its end if it is shorter).
LatLng rampPoint(List<LatLng> ramp, double metres) =>
    pointAlong(ramp, cumulativeDistances(ramp), metres);

/// Does [route] pass within [detourClearance] of any of [points] after
/// [afterPoint] (and before [beforePoint])?
bool passesAnyBetween(
  RouteResult route,
  List<LatLng> points,
  LatLng afterPoint, {
  LatLng? beforePoint,
}) {
  final a = projectOnLine(afterPoint, route.points, route.cumulative);
  final b = beforePoint == null
      ? null
      : projectOnLine(beforePoint, route.points, route.cumulative);
  return points.any(
    (p) =>
        projectOnLine(
          p,
          route.points,
          route.cumulative,
          fromSegment: a.segment,
          toSegment: b?.segment,
        ).offset <
        detourClearance,
  );
}

/// Points on [route] from [from] to [to] metres along it, every [gap] metres;
/// the middle if the stretch is shorter than that.
List<LatLng> stretchPoints(RouteResult route, double from, double to, {double gap = 250}) {
  if (to <= from) {
    final mid = (from + to) / 2;
    return [pointAlong(route.points, route.cumulative, mid)];
  }
  return [
    for (var m = from; m <= to; m += gap) pointAlong(route.points, route.cumulative, m),
  ];
}

/// The point [metres] before the end of a ramp that ends at the motorway.
LatLng entryPoint(List<LatLng> ramp, {double metres = 100}) {
  final cum = cumulativeDistances(ramp);
  return pointAlong(ramp, cum, (cum.last - metres).clamp(0.0, cum.last));
}

/// A way round a jam or closure over the next exit: the route leaves the
/// motorway at the first junction at least [exitMinAhead] ahead (this may lie
/// behind the jam: whoever stands in it takes the next exit). Avoided is the
/// stretch of motorway between that exit (junction 1) and the next junction
/// (junction 2), so the route must not drive back on at the same junction. If
/// the part after the ramp does so, it is made to join the motorway on the
/// ramp of junction 2 (100 m before the merge).
Future<ExitDetour> findExitDetour({
  required RoutingService router,
  required ExitService exits,
  required RouteResult route,
  required double along,
  required LatLng me,
  required LatLng destination,
  double? heading,
}) async {
  final List<Junction> found;
  try {
    found = await exits.junctionsAlong(sampleRoute(route, along, along + exitMaxAhead));
  } on OverpassException {
    return const ExitDetour(ExitStatus.noExit);
  }
  final ahead = junctionsOnRoute(route, found, along + exitMinAhead, along + exitMaxAhead);
  final exit = ahead.where((e) => e.junction.hasExit).firstOrNull;
  if (exit == null) return const ExitDetour(ExitStatus.noExit);
  final ramp = rampPoint(exit.junction.exitRamp, rampPointAt);
  final limit = (route.cumulative.last - along) * maxDetourFactor;
  ExitDetour result(ExitStatus s, [RouteResult? r]) =>
      ExitDetour(s, route: r, exit: exit.junction, exitDistance: exit.along - along);

  final next2 = junctionsOnRoute(
    route,
    found,
    exit.along + 100,
    along + exitMaxAhead,
  ).firstOrNull;
  final end = next2 == null ? exit.along + 1500 : next2.along;
  final avoid = stretchPoints(route, exit.along + 150, end - 150);

  Future<RouteResult> ask(List<LatLng> via) async {
    try {
      return (await router.route(
        me,
        destination,
        mode: route.mode,
        alternatives: false,
        startBearing: heading,
        via: via,
        avoid: avoid,
      )).first;
    } on RoutingException catch (e) {
      if (heading == null || e.unreachable) rethrow;
      return (await router.route(
        me,
        destination,
        mode: route.mode,
        alternatives: false,
        via: via,
        avoid: avoid,
      )).first;
    }
  }

  try {
    var next = await ask([ramp]);
    if (passesAnyBetween(next, avoid, ramp)) {
      final entry = next2?.junction.entryRamp;
      if (entry == null || entry.length < 2) return result(ExitStatus.noRoute);
      final join = entryPoint(entry);
      next = await ask([ramp, join]);
      if (passesAnyBetween(next, avoid, ramp, beforePoint: join)) {
        return result(ExitStatus.noRoute);
      }
    }
    if (next.distance > limit) return result(ExitStatus.noRoute);
    return result(ExitStatus.found, next);
  } catch (_) { // the driver is told that it failed
    return result(ExitStatus.failed);
  }
}
