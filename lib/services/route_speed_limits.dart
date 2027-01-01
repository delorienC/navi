import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'geo_math.dart';
import 'overpass_service.dart';
import 'route_chunks.dart';
import 'road_class.dart';
import 'speed_limit.dart';
import 'speed_limit_tracker.dart';
import 'speed_way.dart';

/// How far loading the speed limits of a route has come.
enum SpeedLimitLoad { idle, loading, done, partial, failed }

/// Speed limits for one route: loads the roads along it in a few pieces,
/// then answers from memory. Create one per route, call [load] without
/// awaiting it, and call [update] for each GPS fix.
class RouteSpeedLimits {
  final List<LatLng> _route;
  final OverpassService _service;
  final SpeedWayIndex _index = SpeedWayIndex();
  late final SpeedLimitTracker _tracker = SpeedLimitTracker(_index);

  /// Changes whenever a piece has been loaded or loading ended.
  final ValueNotifier<SpeedLimitLoad> status = ValueNotifier(SpeedLimitLoad.idle);

  bool _cancelled = false;

  RouteSpeedLimits(List<LatLng> route, {OverpassService? service})
    : _route = route,
      _service = service ?? OverpassService(),
      _prune = false;

  /// Without a route (free drive): the roads around the car are loaded with
  /// [follow] and only the last two areas are kept.
  RouteSpeedLimits.free({OverpassService? service})
    : _route = const [],
      _service = service ?? OverpassService(),
      _prune = true;

  /// The radius of the area loaded around the car, and how far the car may
  /// drive from its centre before the next area is loaded (m).
  static const areaRadius = 2000.0;
  static const reloadAfter = 800.0;

  final bool _prune;
  LatLng? _area;
  List<SpeedWay> _lastArea = const [];
  bool _following = false;
  DateTime? _retryAt;
  int _failures = 0;

  /// Loads the roads around [pos] when the car left the last area (or none
  /// was loaded yet): saved cells first, only missing ones from the servers.
  /// After a failure the next try waits 15 s, then longer (at most 2 min).
  /// Call it with every fix; it does nothing most of the time.
  void follow(LatLng pos, DateTime now) {
    if (_cancelled || _following || status.value == SpeedLimitLoad.loading) return;
    final a = _area;
    if (a != null && distanceMeters(a, pos) < reloadAfter) return;
    final retry = _retryAt;
    if (retry != null && now.isBefore(retry)) return;
    unawaited(_loadArea(pos, now));
  }

  Future<void> _loadArea(LatLng pos, DateTime now) async {
    _following = true;
    var ways = const <SpeedWay>[];
    var ok = true;
    try {
      ways = await _service.waysAround(pos, radius: areaRadius, cancelled: () => _cancelled);
    } on OverpassException catch (e) {
      ways = e.found; // what is known is used all the same
      ok = false;
    } catch (_) {
      // limits are a bonus; not ok means they are asked for again
      ok = false;
    }
    _following = false;
    if (_cancelled) return;
    if (_prune) {
      _index.replaceAll([..._lastArea, ...ways]);
      _lastArea = ways;
    } else {
      _index.addAll(ways);
    }
    if (ok) {
      _area = pos;
      _failures = 0;
      _retryAt = null;
    } else {
      _area = null;
      _failures++;
      _retryAt = now.add(Duration(seconds: math.min(120, 15 * (1 << math.min(_failures - 1, 4)))));
    }
    status.value = SpeedLimitLoad.loading == status.value
        ? status.value
        : (ok ? SpeedLimitLoad.done : SpeedLimitLoad.partial);
  }

  /// Loads all pieces one after another. Never throws; a failed piece is
  /// left out (its stretch stays unknown) and the status becomes partial or
  /// failed. After a 429 no further piece is requested.
  Future<void> load() async {
    if (status.value != SpeedLimitLoad.idle) return;
    status.value = SpeedLimitLoad.loading;
    final chunks = chunkLine(simplifyLine(_route));
    var loaded = 0;
    for (final chunk in chunks) {
      if (_cancelled) return;
      try {
        _index.addAll(await _service.waysAlong(chunk, cancelled: () => _cancelled));
        loaded++;
      } on OverpassException catch (e) {
        _index.addAll(e.found); // what is known is used all the same
        if (e.rateLimited) break;
      } catch (_) {
        // Keep going: the stretch stays unknown.
      }
    }
    if (_cancelled) return;
    status.value = loaded == chunks.length
        ? SpeedLimitLoad.done
        : loaded == 0
        ? SpeedLimitLoad.failed
        : SpeedLimitLoad.partial;
  }

  /// Confirmed limit for a GPS fix. [heading] must be null when standing
  /// still. Unknown means: show nothing.
  SpeedLimit update(LatLng position, double? heading, {double margin = SpeedWayIndex.stickMargin}) =>
      _tracker.update(position, heading, margin: margin);

  /// Takes the roads around [pos] and the limit in force from [old], so that
  /// nothing is missing until the own roads are loaded.
  void takeOver(RouteSpeedLimits old, LatLng pos) {
    final near = [
      for (final w in old._index.ways)
        if (w.points.any((p) => distanceMeters(p, pos) <= areaRadius)) w,
    ];
    _index.addAll(near);
    if (_prune) _lastArea = near;
    _tracker.takeOver(old._tracker);
  }

  /// Limit of the road at [position] driven towards [heading], read straight
  /// from the loaded roads (no confirmation). Unknown where nothing is loaded.
  SpeedLimit limitAt(LatLng position, double heading) => _index.match(position, heading)?.limit ?? SpeedLimit.unknown;

  /// The roads loaded now.
  Iterable<SpeedWay> get ways => _index.ways;

  /// The id of the road under the car, null where none is loaded or matched.
  int? wayIdAt(LatLng position, double? heading) => _index.match(position, heading)?.way.id;

  /// Whether the road under the car is a public one; false also where none is
  /// near, null while no roads around are loaded.
  bool? openAt(LatLng position, double? heading) {
    final at = _index.match(position, heading);
    if (at != null) return at.way.open;
    return _index.ways.any((w) => w.points.any((p) => distanceMeters(p, position) < 300)) ? false : null;
  }

  /// How many roads are loaded; grows while pieces arrive.
  int get loadedWays => _index.length;

  /// Class of the road last matched, null if no road was matched yet.
  RoadClass? get roadClass => _tracker.roadClass;

  /// True while the car is on an exit or another slip road.
  bool get onSlipRoad => _tracker.onSlipRoad;

  /// The same, null while the road under the car is not known.
  bool? get slipRoad => _tracker.slipRoad;

  /// Stops loading (new route or navigation ended).
  void cancel() {
    _cancelled = true;
  }
}
