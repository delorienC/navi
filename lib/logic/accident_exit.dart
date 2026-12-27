import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/exit_service.dart';
import '../services/overpass_service.dart';
import '../services/routing_service.dart';
import 'exit_detour.dart';

/// The exit must lie at least this far before the start of the jam (m).
const accidentExitMargin = 400.0;

/// At most this many exits are tried (the last before the jam, then one
/// before it), so few requests are made.
const accidentExitTries = 2;

/// How far behind the end of the jam a junction to get back on is looked for.
const accidentRejoinReach = 4000.0;

/// A way round a jam over an exit BEFORE it: the last exit that leaves the
/// motorway before [jamStart] (not the next one, the jam may be far away), and
/// back on the motorway at the first junction behind [jamEnd]. The new route
/// must keep clear of all [avoid] points; else the exit before that is tried.
/// [ExitStatus.failed] means the network failed, so the caller may try again.
Future<ExitDetour> findExitBeforeJam({
  required RoutingService router,
  required ExitService exits,
  required RouteResult route,
  required double along,
  required LatLng me,
  required LatLng destination,
  required double jamStart,
  required double jamEnd,
  required List<LatLng> avoid,
  double? heading,
}) async {
  final from = (jamStart - exitMaxAhead).clamp(along + exitMinAhead, double.infinity);
  final to = jamStart - accidentExitMargin;
  if (to <= from) return const ExitDetour(ExitStatus.noExit);
  final List<OnRoute> before;
  OnRoute? rejoin;
  try {
    final found = await exits.junctionsAlong(sampleRoute(route, from, to));
    before = junctionsOnRoute(route, found, from, to).where((e) => e.junction.hasExit).toList();
    if (before.isEmpty) return const ExitDetour(ExitStatus.noExit);
    final end = jamEnd + accidentRejoinReach;
    final back = await exits.junctionsAlong(sampleRoute(route, jamEnd + 100, end));
    rejoin = junctionsOnRoute(
      route,
      back,
      jamEnd + 100,
      end,
    ).where((e) => e.junction.entryRamp.length >= 2).firstOrNull;
  } on OverpassException {
    return const ExitDetour(ExitStatus.failed);
  }

  final join = rejoin == null ? null : entryPoint(rejoin.junction.entryRamp);
  final limit = (route.cumulative.last - along) * maxDetourFactor;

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
      return (await router.route(me, destination, mode: route.mode, alternatives: false, via: via, avoid: avoid)).first;
    }
  }

  for (final exit in before.reversed.take(accidentExitTries)) {
    ExitDetour found(RouteResult r) =>
        ExitDetour(ExitStatus.found, route: r, exit: exit.junction, exitDistance: exit.along - along);
    final ramp = rampPoint(exit.junction.exitRamp, rampPointAt);
    try {
      var next = await ask([ramp]);
      if (passesAnyBetween(next, avoid, ramp)) {
        if (join == null) continue;
        next = await ask([ramp, join]);
        if (passesAnyBetween(next, avoid, ramp, beforePoint: join)) continue;
      }
      if (next.distance <= limit) return found(next);
    } on RoutingException catch (e) {
      if (e.unreachable) return const ExitDetour(ExitStatus.failed);
    } catch (_) {
      // no answer counts as no way out
      return const ExitDetour(ExitStatus.failed);
    }
  }
  return const ExitDetour(ExitStatus.noRoute);
}
