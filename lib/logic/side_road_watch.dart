import 'dart:async';
import 'dart:isolate';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/overpass_service.dart';
import '../services/road_class.dart';
import '../services/road_data/road_library.dart';
import '../services/way_store.dart';
import 'navi_controller.dart';
import 'side_road_region.dart';
import 'side_roads.dart';
import 'side_way.dart';

typedef SideRoadJob = List<SideRoad> Function();

/// Keeps the [SideRoads] ahead up to date while navigating by car. Works on
/// the roads saved for the speed limits and asks no server.
class SideRoadWatch {
  /// How far ahead in a town and outside one (m); how often it looks again (m).
  static const aheadTown = 600.0, aheadOutside = 1500.0, every = 150.0;

  /// All roads this far around are looked at (m), the larger ones up to the
  /// second distance: an exit of the motorway needs room to lead on.
  static const nearTown = 2500.0, farTown = 5000.0, nearOutside = 4000.0, farOutside = 10000.0;

  final OverpassService _service;
  final void Function() _changed;
  final Future<List<SideRoad>> Function(SideRoadJob) _run;

  RouteResult? _route;
  double? _doneAt;
  int _doneWays = -1;
  bool _busy = false;
  List<SideRoad> _found = const [];
  final _taken = SideWayTaken();

  final Future<List<String>> Function() _files;

  SideRoadWatch(
    this._service,
    this._changed, {
    Future<List<SideRoad>> Function(SideRoadJob)? run,
    Future<List<String>> Function()? files,
  }) : _run = run ?? _inBackground,
       _files = files ?? RoadLibrary.instance.paths;

  static Future<List<SideRoad>> _inBackground(SideRoadJob job) => Isolate.run(job);

  bool get busy => _busy;

  /// The side roads still ahead of [along].
  List<List<LatLng>> ahead(double along) => [
    for (final s in _found)
      if (s.along > along) s.line,
  ];

  void clear() {
    _route = null;
    _doneAt = null;
    _found = const [];
    _taken.reset();
  }

  /// One fix of [c]; only by car, on the route and before the arrival. [course]
  /// as the GPS says it. A car that turned into one of the side roads goes on
  /// along it at once.
  void drive(NaviController c, double? course) {
    final route = c.engine?.route, st = c.nav, me = c.me, roads = c.limits.routeLimits;
    if (route != null && me != null && !(st?.arrived ?? true) && identical(route, _route)) {
      final side = _taken.feed(_found, route, c.along, me, course, accuracy: c.accuracy);
      if (side != null && c.session.takeSideWay(sideWayOf(side, route), until: side.back)) return clear();
    }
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
    unawaited(_look(route, along, at, town: road == RoadClass.urban));
  }

  Future<void> _look(RouteResult route, double along, LatLng at, {required bool town}) async {
    try {
      final near = town ? nearTown : nearOutside;
      final saved = await _service.savedAround(at, radius: near);
      final found = await _run(
        _job(
          await _files(),
          saved,
          at,
          route.points,
          route.cumulative,
          along,
          along + (town ? aheadTown : aheadOutside) + every,
          near,
          town ? farTown : farOutside,
        ),
      );
      if (!identical(route, _route)) return;
      // The junctions just passed stay: the car may be turning there.
      _found = [
        for (final s in _found)
          if (s.along < along && s.along > along - SideWayTaken.around) s,
        ...found,
      ];
      _changed();
    } catch (_) {
      // Without them the map is as it was before.
    } finally {
      _busy = false;
    }
  }

  /// Made here so that the background job holds nothing else.
  static SideRoadJob _job(
    List<String> files,
    List<RawWay> saved,
    LatLng at,
    List<LatLng> route,
    List<double> cumulative,
    double from,
    double to,
    double near,
    double far,
  ) =>
      () => SideRoads.find(
        set: sideRoadRegion(at, paths: files, saved: saved, near: near, far: far),
        route: route,
        cumulative: cumulative,
        from: from,
        to: to,
      );
}
