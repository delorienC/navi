import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/overpass_service.dart';
import '../services/road_data/road_library.dart';
import '../services/speed_way.dart';
import '../services/way_store.dart';
import 'game/road_sign.dart';
import 'game/sign_kind.dart';
import 'junctions_ahead.dart';
import 'likely_way.dart';
import 'navi_controller.dart';
import 'own_road.dart';
import 'provided_signs.dart';
import 'side_road_region.dart';
import 'slip_signs.dart';
import 'trip_moves.dart';
import 'way_ahead.dart';

typedef LikelyWayJob = List<LatLng> Function();

/// Knows the [WayAhead] at every moment: the route while on it, else the road
/// driven and its likely continuation, found from the roads on the phone.
class WayWatch {
  /// Looks again after this way (m), or when the car is off the likely way.
  static const every = 300.0;

  /// Straight on this far (m) while the road is not known: signs farther on may stand
  /// on another one.
  static const straight = 100.0;

  /// And so far behind the end of the likely way: that is a junction, and nobody knows
  /// where the car goes there.
  static const beyond = 20.0;

  /// Off the likely way it looks again after this way (m), still close beside it after
  /// [beside]: each look costs battery.
  static const again = 15.0, beside = 50.0;

  final OverpassService _service;
  final void Function() _changed;
  final Future<List<LatLng>> Function(LikelyWayJob) _run;
  final Future<List<String>> Function() _files;

  WayWatch(
    this._service,
    this._changed, {
    Future<List<LatLng>> Function(LikelyWayJob)? run,
    Future<List<String>> Function()? files,
  }) : _run = run ?? _inBackground,
       _files = files ?? RoadLibrary.instance.paths;

  /// The roads of a test, where nothing runs in the background: gives the likely way.
  @visibleForTesting
  static List<LatLng> Function(LatLng me, double heading)? testRoads;

  static Future<List<LatLng>> _inBackground(LikelyWayJob job) => Isolate.run(job);

  WayAhead? _way;
  double _along = 0;
  RouteResult? _route;
  final _driven = <LatLng>[];
  final _road = OwnRoad();

  /// The signs of slip roads beside the way.
  final slips = SlipSigns();
  LatLng? _lookedAt;
  bool _busy = false;

  /// What OpenStreetMap knows on this way, for the map.
  final provided = ProvidedSigns();

  /// The provided signs to show beside the own ones on the way.
  List<ProvidedSign> providedSigns({required List<LatLng> ownLimits, required List<RoadSign> ownSigns}) {
    final way = _way;
    return way == null ? const [] : provided.shown(way, _along, ownLimits: ownLimits, ownSigns: ownSigns);
  }

  /// "Ampel gibt es nicht": see [ProvidedSigns.hide].
  Future<void Function()?> hideProvided(SignKind kind) async {
    final way = _way;
    return way == null ? null : provided.hide(kind, way, _along);
  }

  /// Where a sign about right of way said at [at] belongs, see [JunctionsAhead].
  ({LatLng at, double? bearing})? junctionFor(SignKind kind, LatLng at, Iterable<SpeedWay> ways) {
    final way = _way;
    return way == null ? null : JunctionsAhead.place(kind, at, way, ways);
  }

  /// Metres from [at] to the next junction of the way with [ways]; null if none is known.
  double? junctionAfter(LatLng at, Iterable<SpeedWay> ways) {
    final way = _way;
    return way == null ? null : JunctionsAhead.after(at, way, ways);
  }

  bool get busy => _busy;

  /// Metres from the car to a sign on the way (negative once passed), null if
  /// it is not on it. [bearing]: the direction in which it was seen.
  double? ahead(LatLng at, double? bearing, {double within = WayAhead.beside}) {
    final m = _way?.along(at, bearing, within: within);
    if (m == null || m < _along - WayAhead.behind) return null;
    if (within == WayAhead.beside && onSlipRoad(at, bearing)) return null;
    return m - _along;
  }

  /// True for a sign of an exit or another slip road the car does not take.
  bool onSlipRoad(LatLng at, double? bearing) {
    final way = _way;
    return way != null && bearing != null && slips.elsewhere(at, bearing, way);
  }

  /// True if the sign concerns the driver.
  bool holds(LatLng at, double? bearing) => ahead(at, bearing) != null;

  /// One fix of [c].
  void feed(NaviController c) {
    _follow(c);
    slips.take(c.limits.routeLimits?.ways ?? const []);
    final way = _way, me = c.me;
    if (way != null && me != null) provided.feed(way, _along, me, _route ?? _road.line, c.limits.routeLimits);
  }

  void _follow(NaviController c) {
    final route = c.engine?.route, me = c.me;
    if (me == null) return;
    if (route != null && !(c.nav?.offRoute ?? false)) {
      if (!identical(route, _route)) {
        _route = route;
        _way = WayAhead(route.points, route.cumulative);
        _driven.clear();
        _road.clear();
        _lookedAt = null;
      }
      _along = c.along;
      return;
    }
    if (route == null && !c.free.active) return clear();
    feedFree(me, c.speed > 1 ? c.heading : null);
  }

  void clear() {
    _way = _route = _lookedAt = null;
    provided.clear();
    _driven.clear();
    _road.clear();
  }

  /// One fix without a route; [heading] null while standing.
  void feedFree(LatLng me, double? heading) {
    if (heading == null) return; // standing: what was ahead still is
    _route = null;
    final ended = _atEnd(me), place = _road.feed(me, heading), at = place?.at ?? me;
    if (_driven.isEmpty || distanceMeters(_driven.last, at) >= 10) _driven.add(at);
    while (_driven.length > 2 && distanceMeters(_driven.first, at) > WayAhead.behind + 50) {
      _driven.removeAt(0);
    }
    final tail = place?.rest ?? [pointAhead(me, heading, ended ? beyond : straight)];
    final before = [
      for (final p in _driven)
        if (distanceMeters(p, at) > 5) p,
    ];
    _way = WayAhead([...before, at, ...tail]);
    _along = cumulativeDistances([...before, at]).last;
    _lookAgain(me, heading, place);
  }

  /// Looks for the road if it is time to. On its road the car is where the road is, not
  /// where the GPS and its arrow say: else the exit beside it may be found.
  void _lookAgain(LatLng me, double heading, RoadPlace? place) {
    final looked = _lookedAt, leaving = _road.leaving;
    if (_busy || (place != null && _road.fixesBeside > 0 && !leaving)) return;
    final after = place == null ? again : (leaving ? beside : every);
    final now = looked == null || _road.fixesBeside == OwnRoad.leaves || distanceMeters(looked, me) >= after;
    if (!now) return;
    _busy = true;
    _lookedAt = me;
    final onRoad = place != null && !leaving;
    unawaited(onRoad ? _look(place.at, place.course, onRoad: true) : _look(me, heading));
  }

  /// True at the junction where the likely way ends.
  bool _atEnd(LatLng me) => _road.known && distanceMeters(_road.line.last, me) <= WayAhead.beside;

  Future<void> _look(LatLng me, double heading, {bool onRoad = false}) async {
    try {
      final found = testRoads?.call(me, heading) ?? await _find(me, heading);
      if (_lookedAt == null) return;
      if (found.isEmpty) return; // perhaps one bad fix: the car may come back to the way
      if (!onRoad && !_road.yieldsTo(found, me, heading)) return;
      _road.take(found);
      _changed();
    } catch (_) {
      // Then only what lies straight ahead counts.
    } finally {
      _busy = false;
    }
  }

  Future<List<LatLng>> _find(LatLng me, double heading) async {
    final saved = await _service.savedAround(me, radius: 2000);
    return _run(_job(await _files(), saved, me, heading));
  }

  /// Made here so that the background job holds nothing else.
  static LikelyWayJob _job(List<String> files, List<RawWay> saved, LatLng at, double heading) =>
      () => likelyWay(sideRoadRegion(at, paths: files, saved: saved, near: 2000, far: 2000), at, heading);
}
