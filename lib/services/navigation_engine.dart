import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'announce_lead.dart';
import 'format.dart';
import 'geo_math.dart';
import '../texts.dart';
import 'instructions.dart';

/// Momentaufnahme der laufenden Navigation.
class NavState {
  final RouteStep? nextStep;
  final RouteStep? stepAfter;
  final double distanceToNext;
  final double remainingDistance;
  final double remainingDuration;
  final LatLng snappedPosition;
  final double routeBearing;
  final bool offRoute;

  /// The car is not on the route or drives away from it, even if that is not
  /// yet believed ([offRoute]): the arrow shows where it really goes.
  final bool beside;
  final bool arrived;

  /// The next / the following step is a U-turn that is not shown for now (the
  /// first two kilometres after turning off): the screens say to drive on.
  final bool quietNext;
  final bool quietAfter;

  /// In m/s: the faster, the earlier the manoeuvre after the next is shown.
  final double speed;

  const NavState({
    required this.nextStep,
    required this.stepAfter,
    required this.distanceToNext,
    required this.remainingDistance,
    required this.remainingDuration,
    required this.snappedPosition,
    required this.routeBearing,
    required this.offRoute,
    this.beside = false,
    required this.arrived,
    this.quietNext = false,
    this.quietAfter = false,
    this.speed = 0,
  });
}

/// Reine Navigationslogik ohne UI: verfolgt die Position auf der Route,
/// erkennt Abweichungen und entscheidet, wann angesagt wird.
class NavigationEngine {
  /// Fixes in a row needed before a deviation or a jump is believed.
  static const _confirmations = 3;

  /// Faster detection: faster than this (m/s), heading more than this far
  /// (degrees) from the road and further than this share of the usual
  /// distance from it. Two fixes then count as leaving the road.
  static const _divergeSpeed = 3.0;
  static const _divergeAngle = 50.0;
  static const _divergeShare = 0.5;

  /// Driving away counts for the arrow from this distance (m): on the line
  /// itself a different course is an error of the GPS.
  static const _besideFrom = 8.0;

  RouteResult route;
  final void Function(String text)? onAnnounce;

  /// Said on arriving instead of the usual words; the end is not announced then.
  String? arrivalText;

  double _along = 0;
  int _segment = 0;
  int _offRouteCount = 0;
  int _jumpCount = 0;
  DateTime? _lastTime;
  double _lastSpeed = 0;
  bool _arrived = false;
  final Map<int, Set<int>> _announced = {};
  bool _departAnnounced = false;

  NavigationEngine(this.route, {this.onAnnounce});

  /// Metres along [r] of the car at [me], if it is on the first stretch of it:
  /// it drives on while a route is worked out. Null if it is not.
  static LineProjection? placeOn(RouteResult r, LatLng me, {double accuracy = 10, double? heading}) {
    const first = 3000.0;
    if (r.points.length < 2) return null;
    var to = 0;
    while (to < r.points.length - 2 && r.cumulative[to + 1] < first) {
      to++;
    }
    final at = projectOnLine(me, r.points, r.cumulative, fromSegment: 0, toSegment: to, heading: heading);
    return at.offset <= 25 + math.min(accuracy, 50) ? at : null;
  }

  /// Neue Route nach Neuberechnung übernehmen. [at]: where the car is on it.
  void replaceRoute(RouteResult r, {LineProjection? at}) {
    route = r;
    arrivalText = null;
    _arrived = false; // on to a car park
    _along = at?.along ?? 0;
    _segment = at?.segment ?? 0;
    _offRouteCount = 0;
    _jumpCount = 0;
    _announced.clear();
    _stillSince = null;
    _departAnnounced = true; // nach Neuberechnung kein "Fahren Sie los"
    _quietUTurn = true;
  }

  /// After turning off the old route nothing says "wenden" for the first two
  /// kilometres of the new one (the driver turned off on purpose).
  bool _quietUTurn = false;
  static const _quietFor = 2000.0;

  bool _isQuiet(RouteStep? s) =>
      _quietUTurn && s != null && s.maneuver.modifier == 'uturn' && s.alongRoute < _quietFor;

  bool get arrived => _arrived;

  double get _offRouteLimit => switch (route.mode) {
        TravelMode.car || TravelMode.motorbike => 45,
        TravelMode.bike => 35,
        TravelMode.foot => 30,
      };

  /// Verarbeitet eine neue GPS-Position.
  ///
  /// [heading] is the driving direction if known, [time] the time of the fix.
  NavState update(LatLng position,
      {double accuracy = 10, double speed = 0, double? heading, DateTime? time}) {
    final pts = route.points;
    final cum = route.cumulative;
    final limit = _offRouteLimit + math.min(accuracy, 50);

    final proj = _locate(position, limit, _reach(accuracy, speed, time), heading);

    // Nicht zurückspringen (GPS-Rauschen), sondern langsam korrigieren.
    // Far behind the last position means driving back the way we came.
    // Heading clearly away from the road at a distance: believed sooner.
    final diverging = heading != null &&
        speed > _divergeSpeed &&
        proj.segment + 1 < pts.length &&
        angleBetween(heading, bearingDegrees(pts[proj.segment], pts[proj.segment + 1])) > _divergeAngle;
    final onRoute =
        proj.offset <= (diverging ? limit * _divergeShare : limit) && proj.along >= _along - 50;
    if (onRoute) {
      _along = math.max(proj.along, _along - 5);
      _segment = proj.segment;
    }

    _offRouteCount = onRoute ? 0 : _offRouteCount + (diverging ? _confirmations - 1 : 1);
    final offRoute = _offRouteCount >= _confirmations;

    final total = route.lineLength;
    final remaining = math.max(0.0, total - _along);
    final remainingDuration = total <= 0 ? 0.0 : route.duration * (remaining / total);

    // Nächstes Manöver: erster Schritt (nach dem Start) vor uns.
    int nextIdx = route.steps.length - 1;
    for (var i = 1; i < route.steps.length; i++) {
      if (route.steps[i].alongRoute > _along + 5) {
        nextIdx = i;
        break;
      }
    }
    final next = route.steps.isEmpty ? null : route.steps[nextIdx];
    final after = nextIdx + 1 < route.steps.length ? route.steps[nextIdx + 1] : null;
    final distToNext = next == null ? remaining : math.max(0.0, next.alongRoute - _along);

    final ahead = pointAlong(pts, cum, math.min(total, _along + 15));
    final here = pointAlong(pts, cum, _along);
    final bearing = bearingDegrees(here, ahead);

    if (!_arrived && (_reachedEnd(remaining, proj.offset) || _stoppedNearGoal(position, remaining, speed, time))) {
      _arrived = true;
      final text = arrivalText ?? Texts.arrivedAnnouncement;
      if (text.isNotEmpty) onAnnounce?.call(text);
    }

    if (!_arrived && !offRoute) _announce(nextIdx, next, after, distToNext, speed);

    return NavState(
      nextStep: next,
      stepAfter: after,
      distanceToNext: distToNext,
      remainingDistance: remaining,
      remainingDuration: remainingDuration,
      snappedPosition: onRoute ? proj.point : position,
      routeBearing: bearing,
      offRoute: offRoute,
      beside: !onRoute || (diverging && proj.offset > _besideFrom),
      arrived: _arrived,
      quietNext: _isQuiet(next),
      quietAfter: _isQuiet(after),
      speed: speed,
    );
  }

  /// Within this distance of the goal, standing still counts as arrived.
  static const stopRadius = 100.0;

  /// Slower than this (m/s) is standing still.
  static const stillSpeed = 1.5;

  /// How long the vehicle has to stand still near the goal.
  static const stillFor = Duration(seconds: 10);

  DateTime? _stillSince;

  bool _reachedEnd(double remaining, double offset) => remaining < 20 && offset < 60;

  /// Parked beside the goal instead of on its point: standing still within
  /// [stopRadius] of it for [stillFor] without a break counts as arrived. Only
  /// on the last stretch, so a start next to the goal does not end the drive.
  bool _stoppedNearGoal(LatLng position, double remaining, double speed, DateTime? time) {
    final now = time ?? DateTime.now();
    final near = remaining < 250 && distanceMeters(position, route.points.last) <= stopRadius;
    if (!near || speed >= stillSpeed) {
      _stillSince = null;
      return false;
    }
    final since = _stillSince ??= now;
    return now.difference(since) >= stillFor;
  }

  /// How far ahead on the route the next fix can plausibly be, in metres.
  double _reach(double accuracy, double speed, DateTime? time) {
    final last = _lastTime;
    final seconds =
        time == null || last == null ? 1.0 : math.max(1.0, time.difference(last).inMilliseconds / 1000);
    final fastest = math.max(speed, _lastSpeed);
    _lastTime = time;
    _lastSpeed = speed;
    return 60 + math.min(accuracy, 50) + fastest * seconds * 1.5;
  }

  /// Finds the position on the route. Only the stretch within [reach] counts
  /// at once. A match further away (e.g. the opposite lane of the way back) is
  /// accepted only after [_confirmations] fixes in a row that fit nowhere near.
  LineProjection _locate(LatLng position, double limit, double reach, double? heading) {
    final pts = route.points;
    final cum = route.cumulative;
    var from = _segment, to = _segment;
    while (from > 0 && cum[from] > _along - 50) {
      from--;
    }
    while (to < pts.length - 2 && cum[to + 1] < _along + reach) {
      to++;
    }
    final near = projectOnLine(position, pts, cum,
        fromSegment: from, toSegment: to, heading: heading);
    if (near.offset <= limit) {
      _jumpCount = 0;
      return near;
    }
    final far = projectOnLine(position, pts, cum, heading: heading);
    _jumpCount = far.offset <= limit ? _jumpCount + 1 : 0;
    if (_jumpCount >= _confirmations) {
      _jumpCount = 0;
      _along = far.along;
      return far;
    }
    return projectOnLine(position, pts, cum, fromSegment: from, toSegment: to);
  }

  /// Muss neu berechnet werden?
  bool get needsReroute => _offRouteCount >= _confirmations && !_arrived;

  void _announce(int idx, RouteStep? next, RouteStep? after, double dist, double speed) {
    if (next == null || _isQuiet(next)) return;
    if (arrivalText != null && next.maneuver.type == 'arrive') return;
    final mode = route.mode;
    final lead = announceLead(mode, speed, next.maneuver);
    if (!_departAnnounced) {
      _departAnnounced = true;
      final first = route.steps.isNotEmpty ? route.steps.first : null;
      final start = first != null ? instructionFor(first, mode: mode) : 'Route gestartet';
      final then = '${spokenDistance(dist)} ${_lower(instructionFor(next, mode: mode))}';
      onAnnounce?.call('$start. Dann nach $then');
      // Far away it is said once more in time.
      if (dist <= lead.early * 1.5) _announced.putIfAbsent(idx, () => {}).add(0);
      return;
    }
    final done = _announced.putIfAbsent(idx, () => {});
    final isArrive = next.maneuver.type == 'arrive';
    final text = isArrive ? 'erreichen Sie Ihr Ziel' : instructionFor(next, mode: mode);

    if (dist <= lead.now) {
      if (done.add(2)) {
        done.addAll({0, 1});
        if (isArrive) return; // "Ziel erreicht" kommt separat
        var t = text;
        if (after != null &&
            (after.alongRoute - next.alongRoute) < math.max(150, speed * 6) &&
            after.maneuver.type != 'arrive' &&
            !_isQuiet(after)) {
          t += ', danach ${_lower(instructionFor(after, mode: mode))}';
        }
        onAnnounce?.call(t);
      }
    } else if (dist <= lead.again) {
      if (done.add(1)) {
        done.add(0);
        onAnnounce?.call('In ${spokenDistance(dist)} ${_lower(text)}');
      }
    } else if (dist <= lead.early && dist > lead.again * 1.5) {
      if (done.add(0)) onAnnounce?.call('In ${spokenDistance(dist)} ${_lower(text)}');
    }
  }

  static String _lower(String s) {
    // "Rechts abbiegen" -> "rechts abbiegen", Eigennamen am Satzanfang bleiben.
    if (s.startsWith('Im ') || s.startsWith('Am ') || s.startsWith('An ') || s.startsWith('In ')) {
      return s[0].toLowerCase() + s.substring(1);
    }
    final first = s.split(' ').first;
    const lowerable = {
      'Rechts', 'Links', 'Leicht', 'Scharf', 'Geradeaus', 'Wenden', 'Weiter', 'Nach',
      'Einfädeln', 'Fahren', 'Gehen',
    };
    if (lowerable.contains(first)) return s[0].toLowerCase() + s.substring(1);
    return s;
  }
}
