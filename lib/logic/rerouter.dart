import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/routing_service.dart';
import 'reroute_gate.dart';

/// Asks for a new route after leaving the old one. Without a connection it
/// keeps quiet, waits longer after each failure (8, 16, 32 s) and the old
/// route stays.
class Rerouter {
  final RoutingService _router;
  final DateTime Function() _now;
  final _gate = RerouteGate();
  bool _busy = false;

  Rerouter(this._router, this._now);

  /// The last tries failed; the old route stays.
  bool get failed => _gate.failed;

  /// Back on the route, or a new route was set.
  void reset() => _gate.reset();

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
  }) async {
    if (_busy || !_gate.allowed(_now())) return (started: false, routes: null);
    _busy = true;
    _gate.begin(_now());
    onStart();
    if (_gate.takeAnnouncement()) announce();
    try {
      final routes = await _fetch(from, to, mode, heading);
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
  Future<List<RouteResult>> _fetch(LatLng from, LatLng to, TravelMode mode, double? heading) async {
    try {
      return await _router.route(from, to, mode: mode, alternatives: false, startBearing: heading);
    } on RoutingException catch (e) {
      if (heading == null || e.unreachable) rethrow;
      return _router.route(from, to, mode: mode, alternatives: false);
    }
  }
}
