import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'format.dart';
import 'geo_math.dart';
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
  final bool arrived;

  const NavState({
    required this.nextStep,
    required this.stepAfter,
    required this.distanceToNext,
    required this.remainingDistance,
    required this.remainingDuration,
    required this.snappedPosition,
    required this.routeBearing,
    required this.offRoute,
    required this.arrived,
  });
}

/// Reine Navigationslogik ohne UI: verfolgt die Position auf der Route,
/// erkennt Abweichungen und entscheidet, wann angesagt wird.
class NavigationEngine {
  RouteResult route;
  final void Function(String text)? onAnnounce;

  double _along = 0;
  int _segment = 0;
  int _offRouteCount = 0;
  bool _arrived = false;
  final Map<int, Set<int>> _announced = {};
  bool _departAnnounced = false;

  NavigationEngine(this.route, {this.onAnnounce});

  /// Neue Route nach Neuberechnung übernehmen.
  void replaceRoute(RouteResult r) {
    route = r;
    _along = 0;
    _segment = 0;
    _offRouteCount = 0;
    _announced.clear();
    _departAnnounced = true; // nach Neuberechnung kein "Fahren Sie los"
  }

  bool get arrived => _arrived;

  /// Ansageschwellen in Metern (weit, nah, jetzt) je nach Fortbewegungsart.
  List<double> get _thresholds => switch (route.mode) {
        TravelMode.car => const [1500, 400, 60],
        TravelMode.bike => const [400, 120, 25],
        TravelMode.foot => const [200, 50, 12],
      };

  double get _offRouteLimit => switch (route.mode) {
        TravelMode.car => 45,
        TravelMode.bike => 35,
        TravelMode.foot => 30,
      };

  /// Verarbeitet eine neue GPS-Position.
  NavState update(LatLng position, {double accuracy = 10, double speed = 0}) {
    final pts = route.points;
    final cum = route.cumulative;

    // Zuerst in der Nähe des letzten Segments suchen (stabil bei Schleifen).
    var proj = projectOnLine(position, pts, cum,
        fromSegment: math.max(0, _segment - 5), toSegment: _segment + 400);
    if (proj.offset > 80) {
      final global = projectOnLine(position, pts, cum);
      if (global.offset + 20 < proj.offset) proj = global;
    }

    // Nicht zurückspringen (GPS-Rauschen), außer wirklich weit.
    if (proj.along >= _along - 30 || proj.offset < 15) {
      _along = math.max(proj.along, _along - 5);
      _segment = proj.segment;
    }

    final limit = _offRouteLimit + math.min(accuracy, 50);
    if (proj.offset > limit) {
      _offRouteCount++;
    } else {
      _offRouteCount = 0;
    }
    final offRoute = _offRouteCount >= 3;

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

    if (!_arrived && remaining < 20 && proj.offset < 60) {
      _arrived = true;
      onAnnounce?.call('Sie haben Ihr Ziel erreicht');
    }

    if (!_arrived && !offRoute) _announce(nextIdx, next, after, distToNext, speed);

    return NavState(
      nextStep: next,
      stepAfter: after,
      distanceToNext: distToNext,
      remainingDistance: remaining,
      remainingDuration: remainingDuration,
      snappedPosition: proj.offset <= limit ? proj.point : position,
      routeBearing: bearing,
      offRoute: offRoute,
      arrived: _arrived,
    );
  }

  /// Muss neu berechnet werden?
  bool get needsReroute => _offRouteCount >= 3 && !_arrived;

  void resetOffRoute() => _offRouteCount = 0;

  void _announce(int idx, RouteStep? next, RouteStep? after, double dist, double speed) {
    if (next == null) return;
    final mode = route.mode;
    if (!_departAnnounced) {
      _departAnnounced = true;
      final first = route.steps.isNotEmpty ? route.steps.first : null;
      final start = first != null ? instructionFor(first, mode: mode) : 'Route gestartet';
      final then = '${spokenDistance(dist)} ${_lower(instructionFor(next, mode: mode))}';
      onAnnounce?.call('$start. Dann nach $then');
      _announced.putIfAbsent(idx, () => {}).add(0);
      return;
    }
    final th = _thresholds;
    // Bei hoher Geschwindigkeit früher ansagen (ca. 6 s Vorlauf für "jetzt").
    final nowLimit = math.max(th[2], speed * 6);
    final done = _announced.putIfAbsent(idx, () => {});
    final isArrive = next.maneuver.type == 'arrive';
    final text = isArrive ? 'erreichen Sie Ihr Ziel' : instructionFor(next, mode: mode);

    if (dist <= nowLimit) {
      if (done.add(2)) {
        done.addAll({0, 1});
        if (isArrive) return; // "Ziel erreicht" kommt separat
        var t = text;
        if (after != null && (after.alongRoute - next.alongRoute) < 150 && after.maneuver.type != 'arrive') {
          t += ', danach ${_lower(instructionFor(after, mode: mode))}';
        }
        onAnnounce?.call(t);
      }
    } else if (dist <= th[1]) {
      if (done.add(1)) {
        done.add(0);
        onAnnounce?.call('In ${spokenDistance(dist)} ${_lower(text)}');
      }
    } else if (dist <= th[0] && dist > th[1] * 1.5) {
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
