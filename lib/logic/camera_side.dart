import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/sign_reader/seen_sign.dart';
import '../services/sign_reader/sign_plate.dart';
import '../services/speed_limit.dart';
import '../services/speed_way.dart';
import 'sign_sightings.dart';

/// Whether a sign the camera has read is for this car.
abstract final class CameraSide {
  /// Narrower than this for its height, a sign is turned away: it faces another road.
  static const _turned = .75;

  /// Farther beside the car (m) stands no sign of its own road.
  static const _aside = 12.0;

  /// The slip road begins so far (m) before the sign, or so far behind it.
  static const _before = 150.0, _behind = 30.0;

  /// Its signs may stand farther before it: then only the map can tell whose they are.
  static const _farBehind = 160.0;

  /// The slip road goes on with others that begin where it ends (m), so far (m).
  static const _joint = 3.0, _goesOn = 500.0;

  /// Another carriageway to the same side: its middle is at least so far (m) to the left
  /// of that of this road, and no farther than this beyond the sign.
  static const _carriageway = 6.0, _beyond = 8.0;

  /// A slip road leaves the road with less than this (degrees), and this close to it (m).
  static const _leaves = 50.0, _beside = 20.0;

  /// Signs about who goes first stand on the right of their road.
  static const _rightOfWay = {SeenSign.giveWay, SeenSign.stop, SeenSign.priority, SeenSign.priorityRoad};

  /// Left of the car by more than this (m) is the left side; less is the inaccuracy.
  static const _left = 1.0;

  /// Whether a sign that is no limit is for another road. Nobody drives past a "no entry"
  /// that is for them.
  static bool elsewhere(SignSighting sign) {
    final what = sign.what?.sign;
    if (what == null) return false;
    if (_arrow(sign)) return true;
    if (what == SeenSign.noEntry || sign.aside.abs() > _aside) return true;
    return sign.aside < -_left && _rightOfWay.contains(what);
  }

  /// It faces another road, or stands too far beside this one.
  static bool turnedAway(SignSighting sign) => sign.last.wide < _turned || sign.aside.abs() > _aside;

  /// Whether a limit may be only for those who turn off or take the exit. When in doubt
  /// it is: a wrong limit is worse than a question.
  ///
  /// [at], [heading]: where the sign stands and how the car drives there; [ways]: the
  /// roads around; [route]: the line of the route, null without one.
  static bool maybeForOthers(
    SignSighting sign, {
    required LatLng at,
    required double heading,
    required Iterable<SpeedWay> ways,
    List<LatLng>? route,
  }) {
    final kmh = sign.what?.kmh;
    if (kmh == null) return false;
    final exits = [
      for (final w in ways)
        if (w.isSlipRoad && w.points.length > 1 && !_takes(route, w)) w,
    ];
    if (_arrow(sign)) return exits.isNotEmpty || !ways.any((w) => w.isSlipRoad);
    if (turnedAway(sign)) return true;
    final own = _roadAt(ways, at, heading);
    final here = own == null ? SpeedLimit.unknown : _limitOf(own, heading);
    if (sign.aside < 0) {
      // Exits are on the right; on the left only another carriageway has signs.
      return here.kmh != kmh && own != null && _besideLeft(ways, own, at, heading, -sign.aside + _beyond);
    }
    return exits.any((w) {
      final ahead = _exitAhead(w, at, heading);
      if (ahead == null) return false;
      return ahead <= _behind || here.showable && here.kmh != kmh && _limitsAlong(w, ways).contains(kmh);
    });
  }

  /// An arrow below it: for those who turn off there.
  static bool _arrow(SignSighting sign) => const {PlateKind.left, PlateKind.right}.contains(sign.plate?.kind);

  static SpeedLimit _limitOf(SpeedWay w, double heading) {
    if (w.direction == WayDirection.both) {
      final along = angleBetween(heading, bearingDegrees(w.points.first, w.points.last)) <= 90;
      return along ? w.forward : w.backward;
    }
    return w.direction == WayDirection.backward ? w.backward : w.forward;
  }

  /// How far ahead the slip road [w] begins at the road near [at], null if it does not.
  static double? _exitAhead(SpeedWay w, LatLng at, double heading) {
    final line = w.line;
    if (distanceMeters(at, line.first) > _farBehind + 2 * _beside) return null;
    final (:ahead, :aside) = _seen(at, heading, line.first);
    // A road may bend on the way to the exit.
    final most = ahead > _behind ? _beside + ahead / 10 : _beside;
    if (ahead < -_before || ahead > _farBehind || aside.abs() > most) return null;
    return angleBetween(heading, bearingDegrees(line.first, line[1])) < _leaves ? ahead : null;
  }

  /// The limits of the slip road [exit] and of those it leads to.
  static Set<int> _limitsAlong(SpeedWay exit, Iterable<SpeedWay> ways) {
    final found = <int>{}, seen = <int>{exit.id};
    var open = [(exit, 0.0)];
    while (open.isNotEmpty) {
      final next = <(SpeedWay, double)>[];
      for (final (w, driven) in open) {
        final limit = w.direction == WayDirection.backward ? w.backward : w.forward, end = w.line.last;
        if (limit.kmh case final kmh?) found.add(kmh);
        final far = driven + w.cumulative.last;
        if (far > _goesOn) continue;
        next.addAll([
          for (final n in ways)
            if (n.isSlipRoad && n.points.length > 1 && distanceMeters(n.line.first, end) <= _joint && seen.add(n.id))
              (n, far),
        ]);
      }
      open = next;
    }
    return found;
  }

  /// The place on [w] beside [at], where the road goes the way of [heading]; how far to
  /// the right of the car it is. Null if [w] is not there.
  static double? _rightOf(SpeedWay w, LatLng at, double heading) {
    if (w.points.length < 2) return null;
    double? find(double course) {
      final p = projectOnLine(at, w.points, w.cumulative, heading: course, maxHeadingGap: 30);
      if (!p.offset.isFinite) return null;
      final (:ahead, :aside) = _seen(at, heading, p.point);
      return ahead.abs() <= 10 ? aside : null;
    }

    return switch (w.direction) {
      WayDirection.forward => find(heading),
      WayDirection.backward => find((heading + 180) % 360),
      WayDirection.both => find(heading) ?? find((heading + 180) % 360),
    };
  }

  /// The road the car is on, not a slip road.
  static SpeedWay? _roadAt(Iterable<SpeedWay> ways, LatLng at, double heading) {
    SpeedWay? best;
    var least = SpeedWayIndex.maxOffset;
    for (final w in ways) {
      if (w.isSlipRoad || !w.open) continue;
      final off = _rightOf(w, at, heading)?.abs();
      if (off != null && off < least) (best, least) = (w, off);
    }
    return best;
  }

  /// Another carriageway to the same side, at most [far] metres to the left.
  static bool _besideLeft(Iterable<SpeedWay> ways, SpeedWay own, LatLng at, double heading, double far) {
    final mine = _rightOf(own, at, heading) ?? 0;
    return ways.any((w) {
      if (w.id == own.id || !w.open || w.direction == WayDirection.both) return false;
      final its = _rightOf(w, at, heading);
      return its != null && mine - its >= _carriageway && -its <= far;
    });
  }

  static ({double ahead, double aside}) _seen(LatLng from, double heading, LatLng to) {
    final far = distanceMeters(from, to);
    final way = (bearingDegrees(from, to) - heading) * math.pi / 180;
    return (ahead: far * math.cos(way), aside: far * math.sin(way));
  }

  /// The route goes along [w]: its signs are for this car.
  static bool _takes(List<LatLng>? route, SpeedWay w) {
    if (route == null || route.length < 2) return false;
    final far = pointAlong(
      w.points,
      w.cumulative,
      w.cumulative.last * (w.direction == WayDirection.backward ? .2 : .8),
    );
    return projectOnLine(far, route, cumulativeDistances(route)).offset < 12;
  }
}
