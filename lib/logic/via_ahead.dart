import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';

/// After turning off the old route the fastest way often leads back (OSRM
/// turns round at the first chance). A stop a little way ahead in the driving
/// direction makes the server carry on first. Two such stops are
/// tried per time off the route: straight ahead, then a little turned
/// towards the goal. Far from the goal three more follow, [farAhead] away: in
/// the country the next road that leads on is often farther than a kilometre.
///
/// Measured on real answers (routing.openstreetmap.de, Frankfurt to
/// Darmstadt, leaving the route twice and three more places): with the stop
/// 1000 m ahead the detour was +400 and +1900 m; the other way (stop turned
/// towards the goal) it was shorter than the turn-round route.
class ViaAhead {
  /// How far ahead the stop lies; nearer than [minGoal] to the goal there is
  /// no point in it.
  static const ahead = 1000.0;
  static const nearAhead = 700.0;
  static const minGoal = 1400.0;

  /// The stops farther ahead, from [minFarGoal] to the goal on.
  static const farAhead = 1500.0;
  static const minFarGoal = 4000.0;
  static const _farTurn = 60.0;

  /// The most degrees the second stop is turned towards the goal.
  static const _turnMax = 45.0;

  /// The detour a route with a stop may add to the first answer, in metres:
  /// out and back along the stop once plus some room.
  static const maxExtra = 3000.0;

  /// The stops to try, in order: none if the goal is too near or the
  /// direction unknown.
  static List<LatLng> candidates(LatLng from, LatLng goal, double? heading) {
    if (heading == null) return const [];
    final toGoal = distanceMeters(from, goal);
    if (toGoal < minGoal) return const [];
    final d = toGoal < 2500 ? nearAhead : ahead;
    final diff = (bearingDegrees(from, goal) - heading + 540) % 360 - 180;
    final turn = diff.clamp(-_turnMax, _turnMax).toDouble();
    return [
      _move(from, heading, d),
      if (turn.abs() >= 10) _move(from, heading + turn, d),
      if (toGoal >= minFarGoal) ...[
        _move(from, heading, farAhead),
        _move(from, heading + (diff < 0 ? -_farTurn : _farTurn), farAhead),
        _move(from, heading + (diff < 0 ? _farTurn : -_farTurn), farAhead),
      ],
    ];
  }

  /// True if [r] (made with the stop [via]) is a way on: not much longer than
  /// [first], and it does not turn round at or before the stop.
  static bool fits(RouteResult r, RouteResult first, LatLng via) {
    if (r.distance > first.distance + maxExtra) return false;
    final on = projectOnLine(via, r.points, r.cumulative);
    if (on.offset > 150) return false;
    const look = 150.0;
    final before = pointAlong(r.points, r.cumulative, math.max(0, on.along - look));
    final at = pointAlong(r.points, r.cumulative, on.along);
    final after = pointAlong(r.points, r.cumulative, math.min(r.lineLength, on.along + look));
    if (distanceMeters(before, at) < 20 || distanceMeters(at, after) < 20) return true;
    return angleBetween(bearingDegrees(before, at), bearingDegrees(at, after)) < 150;
  }

  static LatLng _move(LatLng p, double bearing, double metres) {
    final b = bearing * math.pi / 180;
    final dLat = metres * math.cos(b) / 111195.0;
    final dLon = metres * math.sin(b) / (111195.0 * math.cos(p.latitude * math.pi / 180));
    return LatLng(p.latitude + dLat, p.longitude + dLon);
  }
}
