import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/routing_service.dart';
import 'detour.dart';
import 'reroute_gate.dart';
import 'reroute_rules.dart';
import 'via_ahead.dart';

/// Asks for a new route after leaving the old one. Without a connection it
/// keeps quiet, waits longer after each failure (8, 16, 32 s) and the old
/// route stays.
class Rerouter {
  final RoutingService _router;
  final DateTime Function() _now;
  final _gate = RerouteGate();
  bool _busy = false;
  bool _extrasUsed = false;

  Rerouter(this._router, this._now);

  /// The last tries failed; the old route stays.
  bool get failed => _gate.failed;

  /// Back on the route, or a new route was set.
  void reset() {
    _gate.reset();
    _extrasUsed = false;
  }

  /// One try, if none is running and the wait is over. [started] is false when
  /// nothing was asked; [routes] is null when it failed. [onStart] runs before
  /// asking, [announce] once per time off the route.
  Future<({bool started, List<RouteResult>? routes})> attempt({
    required LatLng from,
    required LatLng to,
    required TravelMode mode,
    required double? heading,
    required void Function() onStart,
    required void Function() announce,
    List<LatLng> avoid = const [],
    RerouteRules? rules,
  }) async {
    if (_busy || !_gate.allowed(_now())) return (started: false, routes: null);
    _busy = true;
    _gate.begin(_now());
    onStart();
    if (_gate.takeAnnouncement()) announce();
    try {
      final routes = await _fetch(from, to, mode, heading, avoid, rules);
      _gate.reset();
      return (started: true, routes: routes);
    } catch (_) {
      _gate.fail();
      return (started: true, routes: null);
    } finally {
      _busy = false;
    }
  }

  /// With the driving direction first; if a server refuses that, once more without.
  /// With points to [avoid] (closure, jam) alternatives are asked for and the
  /// first that keeps clear of them comes first. With [rules] a route that
  /// turns round or leads straight back comes last; if there is none else,
  /// one or two more tries ask for a way with a stop ahead in the driving
  /// direction (see [ViaAhead]); if they find none either (a dead end) the
  /// first route is taken.
  Future<List<RouteResult>> _fetch(LatLng from, LatLng to, TravelMode mode, double? heading,
      List<LatLng> avoid, RerouteRules? rules) async {
    final alternatives = avoid.isNotEmpty || rules != null;
    Future<List<RouteResult>> ask({int range = 60, bool withHeading = true}) => range == 60
        ? _router.route(from, to,
            mode: mode, alternatives: alternatives, startBearing: withHeading ? heading : null)
        : _router.routeWithin(from, to,
            mode: mode, alternatives: alternatives, startBearing: heading, bearingRange: range);
    List<RouteResult> routes;
    try {
      routes = await ask();
    } on RoutingException catch (e) {
      if (heading == null || e.unreachable) rethrow;
      routes = await ask(withHeading: false);
    }
    routes = _clearFirst(routes, avoid);
    if (rules == null) return routes;
    var allowed = [for (final r in routes) if (rules.accepts(r)) r];
    if (allowed.isEmpty && !_extrasUsed) {
      _extrasUsed = true; // once per time off the route, not in a loop
      for (final via in ViaAhead.candidates(from, to, heading)) {
        try {
          final more = await _router.route(from, to,
              mode: mode, alternatives: false, startBearing: heading, via: [via]);
          final fine = [
            for (final r in more)
              if (rules.accepts(r) && ViaAhead.fits(r, routes.first, via)) r
          ];
          if (fine.isNotEmpty) {
            allowed = fine;
            routes = more;
            break;
          }
        } on RoutingException {
          break; // keep the first answer
        }
      }
    }
    return [...allowed, ...routes.where((r) => !allowed.contains(r))];
  }

  List<RouteResult> _clearFirst(List<RouteResult> routes, List<LatLng> avoid) {
    final clear = avoid.isEmpty ? null : firstAvoiding(routes, avoid);
    return clear == null ? routes : [clear, ...routes.where((r) => r != clear)];
  }
}
