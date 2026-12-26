import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/navigation_engine.dart';
import '../services/parking.dart';
import '../services/street_parking.dart';
import '../texts_parking.dart';
import 'navi_controller.dart';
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
/// tap; who turns back to the blue one or leaves both, too (Dimitrios).
class ParkingWays extends ChangeNotifier {
  final NaviController _c;
  ParkingWays(this._c);

  static const most = 4;

  /// So far (m) from the goal one looks beside the road, and for car parks.
  static const _streetReach = 600.0, _reach = 1000.0;

  /// Closer together (m) it is the same car park; as far apart two stretches of
  /// one street are worth two ways.
  static const _beyond = 300.0; // so far (m) a place for a permit is shown in addition
  static const _same = 40.0, _apart = 150.0;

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
  final _driven = <LatLng>{};

  /// Shows the ways or takes them away. The text to show if there are none.
  Future<String?> toggle() async {
    if (on) {
      final back = home;
      clear();
      if (back != null) _c.goOn(back);
      return null;
    }
    clear();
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
    on = _greeted = _told = _atGoal = _failed = false;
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
    if (!identical(engine.route, followed?.route)) {
      followed = null; // also after a detour or another new route
      _home = engine.route;
    }
    final way = followed, moving = _c.speed > 2;
    if (st.arrived && way == null) _atGoal = true;
    if (way != null) {
      _tellBeginning(way);
      if (st.arrived && moving && way.place.kind == ParkingKind.street) {
        // Along all the spaces and still driving: none was free.
        _driven.add(way.place.at);
        _look(leave: true);
        return true;
      }
    }
    if (st.arrived && moving) _c.session.waitLonger();
    if (moving && heading != null && _turned(engine.route, me, heading)) return true;
    if (engine.needsReroute && !_failed) {
      _look(leave: true);
      return true;
    }
    if (!searching && _far(me) && ways.any((w) => w != way && _offset(w.route, me) > _passed)) _look();
    return false;
  }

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

  void _follow(ParkingWay w) {
    if (!_greeted) _c.say(ParkingTexts.onWaySpoken);
    _greeted = true;
    _told = false;
    followed = w;
    _c.goOn(w.route);
    // Beside the road it is said where the spaces begin, not where they end.
    _c.engine?.arrivalText = w.place.kind == ParkingKind.street ? '' : ParkingTexts.reachedSpoken(w.place.kind);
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
    final me = _c.me, goal = _c.plan.parking.goal?.location, seq = _seq, driving = _c.engine?.route;
    if (me == null || goal == null) return ParkingTexts.noWays;
    _looking++;
    _lookedAt = me;
    notifyListeners();
    try {
      await ParkingPermit.instance.load();
      final bike = _c.mode == TravelMode.motorbike;
      final places = pick(await _near(goal), motorbike: bike, driven: _driven);
      if (places.isEmpty && !leave) return ParkingTexts.none;
      final asked = <(ParkingOffer?, List<LatLng>)>[
        if (!_atGoal) (null, [goal]),
        for (final o in places)
          for (final t in _targets(o.place)) (o, t),
      ];
      final found = await _c.plan.waysTo(me, [for (final a in asked) a.$2], heading: _c.speed > 1.5 ? _c.heading : null);
      if (seq != _seq || _c.isDisposed || _c.engine == null) return null;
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
          if (leave || kept == null || w.place != kept.place) w
      ];
      if (kept != null && home != null) _home = home;
      // Left meanwhile for another route: that one stays.
      if (leave && identical(_c.engine!.route, driving)) _goAnew(home);
      return null;
    } finally {
      _looking--;
      notifyListeners();
    }
  }

  void _goAnew(RouteResult? home) {
    if (home != null) {
      followed = null;
      _home = home;
      _c.goOn(home);
    } else if (ways.isNotEmpty) {
      _follow(ways.firstWhere(mayPark, orElse: () => ways.first));
    } else {
      _failed = true; // the usual new route to the goal
    }
  }

  static Future<List<(Parking, double)>> _near(LatLng goal) async {
    final out = <(Parking, double)>[];
    try {
      final bytes = await ParkingFile.bytes();
      if (bytes != null) out.addAll((_file ??= ParkingFile(bytes)).near(goal, _reach));
      out.addAll((await StreetParkingFile.load())?.near(goal, _streetReach) ?? const []);
    } on FormatException {
      // without them
    }
    return out..sort((a, b) => a.$2.compareTo(b.$2));
  }

  static ParkingFile? _file;
  @visibleForTesting
  static void forget() => _file = null;

  /// Both ways along a stretch, unless it is one-way.
  static List<List<LatLng>> _targets(Parking p) {
    final s = p.stretch;
    if (s == null || distanceMeters(s.$1, s.$2) < 5) return [[p.at]];
    return [[s.$1, s.$2], if (!p.oneWay) [s.$2, s.$1]];
  }

  /// At most [most] of [near] (the nearest first): one of every sort, one that
  /// is free, then the nearest, of each street one before the second. Where one
  /// needs a permit one has not got: only what room is left, but the nearest in
  /// any case if it is close, and none in the town of the own permit.
  static List<ParkingOffer> pick(List<(Parking, double)> near, {required bool motorbike, Set<LatLng> driven = const {}}) {
    final permit = ParkingPermit.instance;
    final open = <(Parking, double)>[], foreign = <(Parking, double)>[];
    for (final p in near) {
      if (driven.contains(p.$1.at) || (motorbike ? _garage(p.$1) : p.$1.kind == ParkingKind.motorbike)) continue;
      switch (permit.use(p.$1)) {
        case ParkingUse.open || ParkingUse.mine:
          open.add(p);
        case ParkingUse.permit when !permit.near(p.$1.at):
          foreign.add(p);
        case ParkingUse.permit || ParkingUse.never:
      }
    }
    final out = <(Parking, double)>[];
    bool fits(Parking p, {required bool newStreet}) => out.every((o) {
          final d = distanceMeters(o.$1.at, p.at);
          if (p.kind != ParkingKind.street || o.$1.kind != ParkingKind.street) return o.$1.kind != p.kind || d >= _same;
          return p.name == o.$1.name && p.name.isNotEmpty ? !newStreet && d >= _apart : d >= _same;
        });
    void take(Iterable<(Parking, double)> from, int room) {
      for (final newStreet in [true, false]) {
        for (final p in from) {
          if (out.length < room && !out.contains(p) && fits(p.$1, newStreet: newStreet)) out.add(p);
        }
      }
    }

    for (final sort in <bool Function(Parking)>[
      (p) => p.kind == ParkingKind.street,
      (p) => p.kind == ParkingKind.open,
      _garage,
      (p) => p.kind == ParkingKind.motorbike,
    ]) {
      take(open.where((p) => sort(p.$1)), out.length + 1);
    }
    if (!out.any((p) => permit.freeNow(p.$1))) take(open.where((p) => permit.freeNow(p.$1)), math.min(out.length + 1, most));
    take(open, most);
    take(foreign, most);
    take(foreign.where((p) => p.$2 <= _beyond), out.any((p) => foreign.contains(p)) ? 0 : out.length + 1);
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (place, d) in out) (place: place, walk: d * ParkingFinder.ways)];
  }

  static bool _garage(Parking p) => p.kind == ParkingKind.multiStorey || p.kind == ParkingKind.underground;
}
