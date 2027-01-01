import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/sign_reader/seen_sign.dart';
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
    if (sign.what?.kmh == null) return false;
    if (turnedAway(sign)) return true;
    if (sign.aside < 0) return false; // exits are on the right
    return ways.any((w) => w.kind.endsWith('_link') && _exitAt(w, at, heading) && !_takes(route, w));
  }

  static List<LatLng> _line(SpeedWay w) => w.direction == WayDirection.backward ? w.points.reversed.toList() : w.points;

  /// True if the slip road [w] begins at the road near [at].
  static bool _exitAt(SpeedWay w, LatLng at, double heading) {
    if (w.points.length < 2) return false;
    final line = _line(w), away = distanceMeters(at, line.first);
    if (away > _before + _beside) return false;
    final (:ahead, :aside) = _seen(at, heading, line.first);
    if (ahead < -_before || ahead > _behind || aside.abs() > _beside) return false;
    return angleBetween(heading, bearingDegrees(line.first, line[1])) < _leaves;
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
