part of 'speed_watch.dart';

/// What the limits had loaded when a route or drive ended.
typedef KeptLimits = ({RouteSpeedLimits limits, SpeedLimit osm, LatLng at, DateTime when});

/// The step from one route to the next (or to the free drive), and the help
/// of the route in telling the road from the exit beside it.
extension SpeedWatchHandover on SpeedWatch {
  /// Only a drive that goes on at once takes over what the last one knew.
  static const keepFor = Duration(seconds: 10);

  /// The car is on the route while it is this close (m) and drives its way.
  static const onRouteWithin = 12.0;
  static const onRouteGap = 45.0;

  /// On the route another road counts when it is this much closer to it (m).
  static const routeMargin = 2.0;

  void _keepLimits() {
    final limits = _limits, at = _pos;
    if (limits != null && at != null) _kept = (limits: limits, osm: _osm, at: at, when: _now());
  }

  /// A new route or the free drive: the known roads and the limit in force
  /// stay until the new ones are loaded.
  void _takeOver(RouteSpeedLimits limits) {
    final kept = _kept;
    _kept = null;
    if (kept == null || _now().difference(kept.when) > keepFor) return;
    limits.takeOver(kept.limits, kept.at);
    _osm = kept.osm;
  }

  void _feedExit(RouteSpeedLimits limits, LatLng pos, double? heading) =>
      exitPlan.feed(pos, _speedMs, heading, slipRoad: limits.onSlipRoad, wayId: limits.wayIdAt(pos, heading));

  /// The limit just set is only for the exit the car is on: later drives past
  /// the exit do not get it.
  void markExit() => _trail?.exit = true;

  /// The limit of the road under the car. On the route the place on it counts,
  /// not the GPS point beside it: the route knows whether the exit is taken.
  SpeedLimit _read(RouteSpeedLimits limits, LatLng pos, double? heading, double along) {
    final r = _route;
    if (r != null && !_free && !_leftRoute && heading != null && r.points.length > 1) {
      final at = pointAlong(r.points, r.cumulative, along);
      final next = pointAlong(r.points, r.cumulative, along + 10);
      if (distanceMeters(at, pos) <= onRouteWithin && distanceMeters(at, next) > 1) {
        final course = bearingDegrees(at, next);
        if (angleBetween(course, heading) <= onRouteGap) return limits.update(at, course, margin: routeMargin);
      }
    }
    return limits.update(pos, heading);
  }
}
