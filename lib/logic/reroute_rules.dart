import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';

/// What a new route after turning off the old one must not do in its first
/// two kilometres, as long as there is a sensible other one: turn round, or
/// lead straight back onto the stretch just left. Whoever turns off on
/// purpose (a nicer road, a shop) wants to go on in the new direction.
class RerouteRules {
  /// The stretch these rules look at, in metres from the start of the route.
  static const window = 2000.0;

  /// The first stretch of the new route is not "back": it still starts at the
  /// junction where the old route was left.
  static const _skip = 150.0;
  static const _near = 30.0;

  final RouteResult old;

  /// Metres along the old route where it was left.
  final double leaveAlong;

  /// The driving direction, if known.
  final double? heading;

  const RerouteRules({required this.old, required this.leaveAlong, required this.heading});

  /// True if [r] is fine to follow.
  bool accepts(RouteResult r) => !_turnsRound(r) && !_leadsBack(r);

  bool _turnsRound(RouteResult r) {
    for (final s in r.steps) {
      if (s.alongRoute > window) break;
      if (s.maneuver.modifier == 'uturn') return true;
    }
    final h = heading;
    if (h == null || r.points.length < 2) return false;
    final start = r.points.first;
    final ahead = pointAlong(r.points, r.cumulative, 80);
    return distanceMeters(start, ahead) > 20 && angleBetween(h, bearingDegrees(start, ahead)) > 120;
  }

  bool _leadsBack(RouteResult r) {
    for (var i = 0; i < r.points.length; i++) {
      final d = r.cumulative[i];
      if (d < _skip) continue;
      if (d > window) break;
      final LatLng p = r.points[i];
      final on = projectOnLine(p, old.points, old.cumulative);
      if (on.offset <= _near && on.along <= leaveAlong + _skip) return true;
    }
    return false;
  }
}
