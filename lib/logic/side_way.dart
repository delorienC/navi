import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import 'side_roads.dart';

/// The route on from the junction where [side] leaves [old]: along the side
/// road and then the rest of the old route, without asking anybody.
RouteResult sideWayOf(SideRoad side, RouteResult old) {
  final way = side.way, back = side.back;
  // Where the way ends at the destination nothing of the old route is left.
  final restFrom = back ?? old.lineLength;
  // The way has a piece of the route at its end, only for the turn onto it.
  final join = back == null
      ? way.lineLength
      : projectOnLine(pointAlong(old.points, old.cumulative, back), way.points, way.cumulative).along;
  final share = way.lineLength <= 0 ? 0.0 : join / way.lineLength;
  final points = <LatLng>[
    for (var i = 0; i < way.points.length; i++)
      if (back == null || way.cumulative[i] <= join + 1) way.points[i],
    if (back != null)
      for (var i = 0; i < old.points.length; i++)
        if (old.cumulative[i] > back + 1) old.points[i],
  ];
  final own = [
    for (final s in way.steps)
      if (back == null || (s.maneuver.type != 'arrive' && s.alongRoute <= join + 1)) s,
  ];
  final rest = [
    for (final s in old.steps)
      if (back != null && s.alongRoute > back + 1) s,
  ];
  final restShare = old.lineLength <= 0 ? 0.0 : math.max(0.0, old.lineLength - restFrom) / old.lineLength;
  return RouteResult(
    points: points,
    cumulative: cumulativeDistances(points),
    steps: [
      for (final (i, s) in own.indexed)
        // The last one goes on to the first of the old route.
        i == own.length - 1 && rest.isNotEmpty
            ? _copy(s, s.alongRoute, distance: join - s.alongRoute + rest.first.alongRoute - restFrom)
            : s,
      for (final s in rest) _copy(s, join + s.alongRoute - restFrom),
    ],
    distance: way.distance * share + math.max(0, old.lineLength - restFrom),
    duration: way.duration * share + old.duration * restShare,
    mode: old.mode,
    offline: old.offline,
    wishes: old.wishes,
  );
}

RouteStep _copy(RouteStep s, double along, {double? distance}) => RouteStep(
  maneuver: s.maneuver,
  name: s.name,
  ref: s.ref,
  destinations: s.destinations,
  distance: distance ?? s.distance,
  duration: s.duration,
  alongRoute: along,
);

/// Notices that the car has turned into one of the side roads drawn ahead.
class SideWayTaken {
  /// The car counts as on the side road from this far along it (m), and as no
  /// longer on the route from this far beside it.
  static const _from = 12.0, _aside = 15.0;

  /// It must lie so much nearer to the side road than to the route (m).
  static const _nearer = 10.0;

  /// Course within so many degrees of the side road.
  static const _course = 35.0;

  /// So many fixes in a row.
  static const confirmations = 2;

  /// The junction lies at most so far behind or ahead of the car (m).
  static const around = 100.0;

  SideRoad? _last;
  int _count = 0;

  void reset() {
    _last = null;
    _count = 0;
  }

  /// The side road of [found] the car at [me] is on, once that is sure.
  SideRoad? feed(
    List<SideRoad> found,
    RouteResult route,
    double along,
    LatLng me,
    double? heading, {
    double accuracy = 10,
  }) {
    if (heading == null) return null; // standing: what was seen still holds
    SideRoad? best;
    var nearest = _aside + math.min(accuracy, 10) / 2;
    final off = projectOnLine(me, route.points, route.cumulative).offset;
    for (final s in found) {
      if ((s.along - along).abs() > around) continue;
      final points = s.way.points, at = projectOnLine(me, points, s.way.cumulative);
      if (at.along < _from || at.offset > nearest || off < _aside || off < at.offset + _nearer) continue;
      final i = math.min(at.segment, points.length - 2);
      if (angleBetween(heading, bearingDegrees(points[i], points[i + 1])) > _course) continue;
      best = s;
      nearest = at.offset;
    }
    _count = best == null ? 0 : (identical(best, _last) ? _count + 1 : 1);
    _last = best;
    return _count >= confirmations ? best : null;
  }
}
