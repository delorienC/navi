import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/exit_service.dart';
import '../services/geo_math.dart';
import '../services/routing_service.dart';
import 'accident_exit.dart';
import 'detour.dart';
import 'exit_detour.dart';

/// Points along a jam this far apart (m) are kept clear of by a detour.
const jamAvoidStep = 300.0;

/// The points of [route] a detour round a jam has to keep clear of.
List<LatLng> jamPoints(RouteResult route, double start, double jamEnd) {
  final end = jamEnd.clamp(0.0, route.cumulative.last);
  return [
    for (var m = start.clamp(0.0, end); m < end; m += jamAvoidStep)
      pointAlong(route.points, route.cumulative, m),
    pointAlong(route.points, route.cumulative, end),
  ];
}

/// A route that keeps clear of all [avoid] points of the jam between
/// [jamStart] and [jamEnd]: an alternative of the server, else one over an
/// exit before the jam.
Future<DetourResult> findJamDetour({
  required RoutingService router,
  required ExitService? exits,
  required RouteResult route,
  required double along,
  required LatLng me,
  required LatLng destination,
  required double jamStart,
  required double jamEnd,
  required List<LatLng> avoid,
  double? heading,
}) async {
  final result = await findDetour(router,
      from: me, to: destination, mode: route.mode, avoid: avoid, heading: heading);
  if (result.status != DetourStatus.none || exits == null || !onMotorway(route, jamStart)) return result;
  final via = await findExitBeforeJam(
      router: router,
      exits: exits,
      route: route,
      along: along,
      me: me,
      destination: destination,
      jamStart: jamStart,
      jamEnd: jamEnd,
      avoid: avoid,
      heading: heading);
  return switch (via.status) {
    ExitStatus.found => DetourResult(DetourStatus.found, route: via.route),
    ExitStatus.failed => const DetourResult(DetourStatus.failed),
    ExitStatus.noExit || ExitStatus.noRoute => result,
  };
}

/// Metres along [route] where [other] leaves it, looked for between [from]
/// and [to]. Both start on the same road, so the way is halved each time.
double leavesAt(RouteResult route, RouteResult other, double from, double to) {
  var low = from, high = to;
  while (high - low > 100) {
    final mid = (low + high) / 2;
    if (passesNear(other, pointAlong(route.points, route.cumulative, mid))) {
      low = mid;
    } else {
      high = mid;
    }
  }
  return low;
}
