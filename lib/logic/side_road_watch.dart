import 'dart:async';
import 'dart:isolate';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/overpass_service.dart';
import '../services/road_class.dart';
import '../services/speed_way.dart';
import 'navi_controller.dart';
import 'side_roads.dart';

typedef SideRoadJob = List<SideRoad> Function();

/// Keeps the [SideRoads] ahead up to date while navigating by car. Works on
/// the roads saved for the speed limits and asks no server.
class SideRoadWatch {
  /// How far ahead in a town and outside one (m); how often it looks again (m).
  static const aheadTown = 600.0, aheadOutside = 1500.0, every = 150.0;

  final OverpassService _service;
  final void Function() _changed;
  final Future<List<SideRoad>> Function(SideRoadJob) _run;

  RouteResult? _route;
  double? _doneAt;
  int _doneWays = -1;
  bool _busy = false;
  List<SideRoad> _found = const [];

  SideRoadWatch(this._service, this._changed, {Future<List<SideRoad>> Function(SideRoadJob)? run})
      : _run = run ?? _inBackground;

  static Future<List<SideRoad>> _inBackground(SideRoadJob job) => Isolate.run(job);

  bool get busy => _busy;

  /// The side roads still ahead of [along].
  List<List<LatLng>> ahead(double along) => [for (final s in _found) if (s.along > along) s.line];

  void clear() {
    _route = null;
    _doneAt = null;
    _found = const [];
  }

  /// One fix of [c]; only by car, on the route and before the arrival.
  void drive(NaviController c) {
    final route = c.engine?.route, st = c.nav, me = c.me, roads = c.limits.routeLimits;
    if (route == null || st == null || me == null || roads == null || st.offRoute || st.arrived) return;
    feed(route, c.along, me, road: c.limits.roadClass, loadedWays: roads.loadedWays);
  }

  /// One fix on [route]. [loadedWays] tells when more roads have arrived.
  void feed(RouteResult route, double along, LatLng at, {required RoadClass road, required int loadedWays}) {
    if (!identical(route, _route)) {
      clear();
      _route = route;
    }
    final last = _doneAt;
    if (_busy || (last != null && (along - last).abs() < every && loadedWays == _doneWays)) return;
    _busy = true;
    _doneAt = along;
    _doneWays = loadedWays;
    unawaited(_look(route, along, at, road == RoadClass.urban ? aheadTown : aheadOutside));
  }

  Future<void> _look(RouteResult route, double along, LatLng at, double reach) async {
    try {
      final saved = await _service.savedAround(at, radius: reach + every + SideRoads.farEnough);
      final found = await _run(_job(saved.ways, saved.cells, route.points, route.cumulative, along, along + reach + every));
      if (!identical(route, _route)) return;
      _found = found;
      _changed();
    } catch (_) {
      // Without them the map is as it was before.
    } finally {
      _busy = false;
    }
  }

  /// Made here so that the background job holds nothing else.
  static SideRoadJob _job(List<SpeedWay> ways, Set<String> cells, List<LatLng> route, List<double> cumulative,
          double from, double to) =>
      () => SideRoads.find(ways: ways, cells: cells, route: route, cumulative: cumulative, from: from, to: to);
}
