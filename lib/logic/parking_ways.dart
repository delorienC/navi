import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/navigation_engine.dart';
import '../services/parking.dart';
import '../texts_parking.dart';
import 'navi_controller.dart';
import 'parking_choice.dart';
import 'parking_finder.dart';
import 'parking_permit.dart';

/// A grey way on the map to a place to park.
class ParkingWay {
  final Parking place;

  /// About how far (m) one walks from there to the goal.
  final double walk;
  final RouteResult route;
  const ParkingWay(this.place, this.walk, this.route);

  /// Metres along [route] where the spaces beside the road begin.
  double get begins {
    final s = place.stretch;
    return s == null ? route.lineLength : math.max(0, route.lineLength - distanceMeters(s.$1, s.$2));
  }
}

/// On the drive, close to the goal: ways to the places to park all around, in
/// grey beside the blue route. Who turns into one is led along it, without a
/// tap; who turns back to the blue one or leaves both, too.
///
/// Without a destination it is a search ([roaming]): ways to the places around
/// the car, the likeliest one in blue. Who turns off gets the one turned into,
/// who drives past gets the next one, until the car is parked.
class ParkingWays extends ChangeNotifier {
  final NaviController _c;
  ParkingWays(this._c);

  /// So far (m) from a line the car is not on it, and has passed the turn to it.
  static const _beside = 12.0, _passed = 40.0;

  /// The ways are looked for anew at the earliest after so many metres.
  static const _again = 60.0;

  bool on = false;
  bool get searching => _looking > 0;
  int _looking = 0, _seq = 0;
  List<ParkingWay> ways = const [];

  /// The way driven, null while on the route to the goal.
  ParkingWay? followed;

  /// The route to the goal while a grey way is driven.
  RouteResult? get home => followed == null ? null : _home;
  RouteResult? _home;

  LatLng? _lookedAt;
  Object? _next; // what the car seems to have turned into
  bool _greeted = false, _told = false, _atGoal = false, _failed = false;
  final _driven = <LatLng>{}; // in the order they were passed

  /// Looking for a place to park without a destination.
  bool get roaming => _roaming;
  bool _roaming = false, _wasFree = false;

  /// So close (m) to a place one has seen whether it is taken.
  static const _seen = 120.0;

  /// Shows the ways or takes them away. The text to show if there are none.
  Future<String?> toggle() async {
    if (_roaming) {
      _endSearch();
      return null;
    }
    if (on) {
      final back = home;
      clear();
      if (back != null) _c.goOn(back);
      return null;
    }
    clear();
    _roaming = !_c.navigating;
    _wasFree = _c.free.active;
    on = true;
    final seq = _seq;
    final error = await _look();
    if (seq != _seq) return null;
    if (error != null) {
      clear();
      return error;
    }
    return null;
  }

  /// Without a permit one has not got.
  static bool mayPark(ParkingWay w) => ParkingPermit.instance.use(w.place) != ParkingUse.permit;

  /// The one whose card is open.
  ParkingWay? get asked => _asked;
  ParkingWay? _asked;
  set asked(ParkingWay? w) {
    _asked = w;
    notifyListeners();
  }

  /// The driver has said that [w] is in the zone of the own permit.
  Future<void> claim(ParkingWay w) async {
    await ParkingPermit.instance.set(w.place.rule!.zone, w.place.at);
    if (on && !_c.isDisposed) await _look();
  }

  void clear() {
    _seq++;
    _parked?.cancel();
    _parked = null;
    on = _roaming = _greeted = _told = _atGoal = _failed = false;
    ways = const [];
    followed = _home = _next = _lookedAt = _asked = null;
    _driven.clear();
    notifyListeners();
  }

  /// The car is at [NaviController.me], with [st] on the route now driven. True
  /// if nothing else has to look after leaving it or arriving.
  bool drive(NavState st, double? heading) {
    final engine = _c.engine, me = _c.me;
    if (!on || engine == null || me == null) return false;
    if (_roaming && followed == null) return false;
    _watchParked(me);
    if (!identical(engine.route, followed?.route)) {
      followed = null; // also after a detour or another new route
      _home = engine.route;
    }
    final way = followed, moving = _c.speed > 2;
    if (st.arrived && way == null) _atGoal = true;
    if (way != null) {
      _tellBeginning(way);
      final gone = way.place.kind == ParkingKind.street || _roaming && distanceMeters(me, way.place.at) > _again;
      if (st.arrived && moving && gone && !searching) {
        // Along all the spaces and still driving: none was free.
        _pass(way.place);
        _look(leave: true);
        return true;
      }
    }
    if (st.arrived && moving) _c.session.waitLonger();
    if (moving && heading != null && _turned(engine.route, me, heading)) return true;
    if (engine.needsReroute && (!_failed || _roaming && _far(me))) {
      if (_roaming && way != null && distanceMeters(me, way.place.at) < _seen) _pass(way.place);
      _look(leave: true);
      return true;
    }
    if (_roaming && !searching && way != null && _staleBack(way, me)) {
      _look(leave: true);
      return true;
    }
    if (!searching && _far(me) && ways.any((w) => w != way && _offset(w.route, me) > _passed)) _look();
    return false;
  }

  /// On the way back to a place that was taken, for want of another: there may
  /// be one near by now.
  bool _staleBack(ParkingWay way, LatLng me) =>
      _driven.contains(way.place.at) &&
      distanceMeters(way.place.at, me) > _seen &&
      distanceMeters(_lookedAt!, me) > 3 * _again;

  /// Was taken; the last one passed is the last in [_driven].
  void _pass(Parking p) => _driven
    ..remove(p.at)
    ..add(p.at);

  bool _far(LatLng me) => _lookedAt == null || distanceMeters(_lookedAt!, me) > _again;

  static double _offset(RouteResult r, LatLng me, [double? heading]) =>
      projectOnLine(me, r.points, r.cumulative, heading: heading).offset;

  /// Goes on along the line the car has turned into, if it is another one. Two
  /// positions must say so.
  bool _turned(RouteResult now, LatLng me, double heading) {
    final near = _beside + math.min(_c.accuracy / 2, 10);
    if (_offset(now, me, heading) <= near) {
      _next = null;
      return false;
    }
    Object? best;
    var least = near;
    void look(Object which, RouteResult r) {
      final off = identical(r, now) ? double.infinity : _offset(r, me, heading);
      if (off < least) (best, least) = (which, off);
    }

    final back = home;
    if (back != null && !_atGoal) look(back, back);
    for (final w in ways) {
      look(w, w.route);
    }
    final sure = best != null && identical(best, _next);
    _next = best;
    if (!sure) return false;
    _next = null;
    final to = best;
    to is ParkingWay ? _follow(to) : _c.goOn(back!);
    if (to is! ParkingWay) followed = null;
    notifyListeners();
    return true;
  }

  /// Where the car most probably goes: soonest there the way it is heading.
  ParkingWay get likeliest => ways.reduce((a, b) {
    if (mayPark(a) != mayPark(b)) return mayPark(a) ? a : b;
    return b.route.duration < a.route.duration ? b : a;
  });

  void _begin(ParkingWay w) {
    followed = w;
    _greeted = true;
    _c.plan
      ..routes = [w.route]
      ..selected = 0;
    _c.startNavigation();
    _c.engine?.arrivalText = _arrival(w);
    _c.say(ParkingTexts.onWaySpoken);
  }

  /// The search is over, the drive goes on as before it.
  void _endSearch() {
    final free = _wasFree;
    clear();
    _c.noteCenter.endDrive();
    _c.session.end();
    _c.sideRoads.clear();
    _c.reporter.resetTraffic();
    _c.plan.reset();
    _c.free.resume(free);
    _c.gps
      ..stopWatching()
      ..subscribe();
    notifyListeners();
  }

  /// Standing so long this close (m) to one of the places the car is parked; no
  /// traffic light takes that long.
  static const parkedAfter = Duration(seconds: 60), _besides = 30.0;
  Timer? _parked;

  void _watchParked(LatLng me) {
    final stands = _roaming && _c.speed < 1 && ways.any((w) => _placeOff(w.place, me) < _besides);
    if (!stands) {
      _parked?.cancel();
      _parked = null;
    } else {
      _parked ??= Timer(parkedAfter, () => _roaming && !_c.isDisposed ? _c.stopNavigation() : null);
    }
  }

  static double _placeOff(Parking p, LatLng me) {
    final s = p.stretch;
    return s == null ? distanceMeters(p.at, me) : [p.at, s.$1, s.$2].map((e) => distanceMeters(e, me)).reduce(math.min);
  }

  /// Whether the search is offered on a drive without a destination: not on
  /// fast roads.
  bool get offered => roaming || _c.mode.motor && _c.me != null && _slow;
  bool _slow = true;
  void offer(double speed) => _slow = speed * 3.6 < (_slow ? 60 : 50);

  /// Beside the road it is said where the spaces begin, not where they end.
  static String _arrival(ParkingWay w) =>
      w.place.kind == ParkingKind.street ? '' : ParkingTexts.reachedSpoken(w.place.kind);

  /// Chosen on the map while searching: this one, whatever is likely.
  void choose(ParkingWay w) {
    _follow(w);
    notifyListeners();
  }

  void _follow(ParkingWay w) {
    if (!_greeted) _c.say(ParkingTexts.onWaySpoken);
    _greeted = true;
    _told = false;
    followed = w;
    _c.goOn(w.route);
    _c.engine?.arrivalText = _arrival(w);
    _look();
  }

  void _tellBeginning(ParkingWay w) {
    if (_told || w.place.kind != ParkingKind.street || _c.along < w.begins - 20) return;
    _told = true;
    _c.say(ParkingTexts.streetSpoken(w.place, ParkingPermit.instance.use(w.place)));
  }

  /// Looks for the ways from here, and for the one to the goal. [leave]: the car
  /// has left all lines, it goes on along the new route to the goal; if it was
  /// there already, along the first way.
  Future<String?> _look({bool leave = false}) async {
    if (searching) return null;
    final me = _c.me, goal = _roaming ? me : _c.plan.parking.goal?.location, seq = _seq, driving = _c.engine?.route;
    if (me == null || goal == null) return ParkingTexts.noWays;
    _looking++;
    _lookedAt = me;
    notifyListeners();
    try {
      await ParkingPermit.instance.load();
      final bike = _c.mode == TravelMode.motorbike;
      final heading = _c.speed > 1.5 ? _c.heading : null;
      final near = await ParkingChoice.near(goal);
      List<ParkingOffer> choose(Iterable<LatLng> driven) => ParkingChoice.pick(
        _roaming && heading != null ? ParkingChoice.ahead(near, me, heading) : near,
        motorbike: bike,
        driven: driven.toSet(),
        most: _roaming ? 6 : 4,
      );
      var places = choose(_driven);
      // All were taken: perhaps the one passed longest ago is free by now.
      for (var i = 1; places.isEmpty && i <= _driven.length; i++) {
        places = choose(_driven.skip(i));
      }
      if (places.isEmpty && !leave) return ParkingTexts.none;
      final asked = <(ParkingOffer?, List<LatLng>)>[
        if (!_atGoal && !_roaming) (null, [goal]),
        for (final o in places)
          for (final t in _targets(o.place)) (o, t),
      ];
      final found = await _c.plan.waysTo(me, [for (final a in asked) a.$2], heading: heading);
      if (seq != _seq || _c.isDisposed || _c.engine == null && !_roaming) return null;
      final best = <Parking, ParkingWay>{};
      RouteResult? home;
      for (final (i, (offer, _)) in asked.indexed) {
        final r = found[i];
        if (r == null || r.points.length < 2) continue;
        if (offer == null) {
          home = r;
        } else if (r.duration < (best[offer.place]?.route.duration ?? double.infinity)) {
          best[offer.place] = ParkingWay(offer.place, offer.walk, r);
        }
      }
      if (best.isEmpty && !leave) return ParkingTexts.noWays;
      final kept = followed;
      ways = [
        if (kept != null && !leave) kept,
        for (final w in best.values)
          if (leave || kept == null || w.place != kept.place) w,
      ];
      if (kept != null && home != null) _home = home;
      if (_roaming && !_c.navigating) {
        _begin(likeliest);
        return null;
      }
      // Left meanwhile for another route: that one stays.
      if (leave && identical(_c.engine!.route, driving)) _goAnew(home);
      return null;
    } finally {
      _looking--;
      if (!_c.isDisposed) notifyListeners();
    }
  }

  void _goAnew(RouteResult? home) {
    if (home != null) {
      followed = null;
      _home = home;
      _c.goOn(home);
    } else if (ways.isNotEmpty) {
      _failed = false;
      _follow(_roaming ? likeliest : ways.firstWhere(mayPark, orElse: () => ways.first));
    } else {
      _failed = true; // the usual new route to the goal
    }
  }

  /// Both ways along a stretch, unless it is one-way.
  static List<List<LatLng>> _targets(Parking p) {
    final s = p.stretch;
    if (s == null || distanceMeters(s.$1, s.$2) < 5) {
      return [
        [p.at],
      ];
    }
    return [
      [s.$1, s.$2],
      if (!p.oneWay) [s.$2, s.$1],
    ];
  }
}
