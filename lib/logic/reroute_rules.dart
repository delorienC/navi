import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../route_wish.dart';
import '../services/geo_math.dart';
import 'detour.dart';
import 'driven_way.dart';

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

  /// What the driver showed on this drive (see [DrivenWay]).
  final DrivenWay? driven;

  /// What the driver chose for this drive.
  final RouteWish wish;

  /// The scenic route from before, if [old] is only the fastest that a server
  /// gave when the phone had none: the way still leads back to that one.
  final RouteResult? chosen;

  /// More of a route than this (m) back along the way driven is too much.
  static const mostBack = 400.0;

  const RerouteRules({
    required this.old,
    required this.leaveAlong,
    required this.heading,
    this.driven,
    this.wish = RouteWish.fastest,
    this.chosen,
  });

  /// What is left, from [me] on, of the scenic route the driver chose.
  List<LatLng> restOfChosen(LatLng me) {
    if (!wish.isNice) return const [];
    final c = chosen;
    if (c == null) return routeSlice(old, leaveAlong, old.lineLength);
    return routeSlice(c, projectOnLine(me, c.points, c.cumulative).along, c.lineLength);
  }

  /// True if [r] is fine to follow.
  bool accepts(RouteResult r) => !_turnsRound(r) && !_leadsBack(r) && (driven?.backOn(r) ?? 0) <= mostBack;

  /// True if [r] leads to a stretch the driver left on purpose: another way is
  /// better, if there is one.
  bool leadsToLeft(RouteResult r) => (driven?.leftOn(r) ?? 0) > mostBack;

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
