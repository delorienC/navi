import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'drive_actions.dart';
import 'game/sign_kind.dart';
import 'navi_controller.dart';
import 'speed_watch.dart';

/// What an input asks about places around the car; nothing here changes what was entered.
extension DrivePlaces on DriveActions {
  /// Where a sign about right of way said at [at] belongs: at its junction.
  ({LatLng at, double? bearing})? junctionFor(SignKind kind, LatLng at) =>
      car.way.junctionFor(kind, at, car.limits.routeLimits?.ways ?? const []);

  /// "Ampel gibt es nicht": hides the one of the map; how to show it again.
  Future<void Function()?> hideProvided(SignKind kind) => car.way.hideProvided(kind);

  /// The direction driven at [at], a place behind the car.
  double? bearingAt(LatLng at) => car.limits.bearingBack(at);

  /// The own limit in force and where it began, for "minus" after it.
  int? get limitKmh => car.limits.own.setLimit?.kmh;
  LatLng? get limitStart => car.limits.ownStart;

  /// The place [meters] before [from], which the car has passed.
  LatLng? placeBefore(LatLng from, int meters) => car.limits.placeBefore(from, meters.toDouble());

  /// How long ago (m) the car passed [p] and in which direction.
  ({double metres, double? bearing})? passed(LatLng p) => car.limits.passed(p);

  /// True while a route leads the car.
  bool get hasRoute => car.engine != null;

  /// "Ampel voraus" without metres: the next junction of the route, else 100 m.
  int defaultAhead() {
    final j = car.ahead.junctionHint;
    return j == null ? 100 : j.distance.round().clamp(30, 5000);
  }

  /// The place [meters] ahead on the route, counted from where the driver
  /// spoke; null without a route or if it ends before.
  ({LatLng at, double? bearing})? routePointAhead(int meters, {DateTime? spokenAt}) {
    final route = car.engine?.route;
    if (route == null) return null;
    final target = math.max(car.along - car.limits.drivenSince(spokenAt) + meters, car.along + 5);
    if (target > route.lineLength - 10) return null;
    LatLng at(double m) => pointAlong(route.points, route.cumulative, m);
    return (at: at(target), bearing: bearingDegrees(at(target - 8), at(target + 8)));
  }
}
