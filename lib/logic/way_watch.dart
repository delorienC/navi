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
import 'provided_signs.dart';
import 'side_road_region.dart';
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

  /// Off the likely way it looks again after this way (m).
  static const again = 15.0;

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
  List<LatLng> _likely = const [];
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
    return m - _along;
  }

  /// True if the sign concerns the driver.
  bool holds(LatLng at, double? bearing) => ahead(at, bearing) != null;

  /// One fix of [c].
  void feed(NaviController c) {
    _follow(c);
    final way = _way, me = c.me;
    if (way != null && me != null) provided.feed(way, _along, me, _route ?? _likely, c.limits.routeLimits);
  }

  void _follow(NaviController c) {
    final route = c.engine?.route, me = c.me;
    if (me == null) return;
    if (route != null && !(c.nav?.offRoute ?? false)) {
      if (!identical(route, _route)) {
        _route = route;
        _way = WayAhead(route.points, route.cumulative);
        _driven.clear();
        _likely = const [];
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
    _likely = const [];
  }

  /// One fix without a route; [heading] null while standing.
  void feedFree(LatLng me, double? heading) {
    if (heading == null) return; // standing: what was ahead still is
    _route = null;
    if (_driven.isEmpty || distanceMeters(_driven.last, me) >= 10) _driven.add(me);
    while (_driven.length > 2 && distanceMeters(_driven.first, me) > WayAhead.behind + 50) {
      _driven.removeAt(0);
    }
    final rest = _restOfLikely(me, heading);
    final tail = rest ?? [pointAhead(me, heading, _atEnd(me) ? beyond : straight)];
    final before = [
      for (final p in _driven)
        if (distanceMeters(p, me) > 5) p,
    ];
    _way = WayAhead([...before, me, ...tail]);
    _along = cumulativeDistances([...before, me]).last;
    final looked = _lookedAt;
    if (_busy || (looked != null && distanceMeters(looked, me) < (rest == null ? again : every))) return;
    _busy = true;
    _lookedAt = me;
    unawaited(_look(me, heading));
  }

  /// True at the junction where the likely way ends.
  bool _atEnd(LatLng me) => _likely.isNotEmpty && distanceMeters(_likely.last, me) <= WayAhead.beside;

  /// What is left of the likely way in front of the car; null when the car is
  /// not on it (any more).
  List<LatLng>? _restOfLikely(LatLng me, double heading) {
    if (_likely.length < 2) return null;
    final lengths = cumulativeDistances(_likely);
    final p = projectOnLine(me, _likely, lengths);
    if (p.offset > WayAhead.beside || lengths.last - p.along < 5) return null;
    final here = pointAlong(_likely, lengths, p.along), next = pointAlong(_likely, lengths, p.along + 15);
    if (distanceMeters(here, next) > 1 && angleBetween(bearingDegrees(here, next), heading) > 60) return null;
    return [
      for (var i = 0; i < _likely.length; i++)
        if (lengths[i] > p.along + 1) _likely[i],
    ];
  }

  Future<void> _look(LatLng me, double heading) async {
    try {
      final found = testRoads?.call(me, heading) ?? await _find(me, heading);
      if (_lookedAt == null) return;
      if (found.isEmpty) return; // perhaps one bad fix: the car may come back to the way
      _likely = found;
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
