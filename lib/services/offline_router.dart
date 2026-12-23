import 'dart:isolate';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'geo_math.dart';
import 'own_trail.dart';
import 'offline/graph.dart';
import 'offline/own_paces.dart';
import 'offline/roads.dart';
import 'offline/route_builder.dart';
import 'offline/search.dart';
import 'road_pack.dart';
import 'road_pack_file.dart';
import 'storage_service.dart';
import 'way_cells.dart';

/// [route] is null if the phone cannot do it; [outside]: because a place lies
/// outside the road file.
typedef LocalAnswer = ({RouteResult? route, bool outside});

/// How far a route stays from a place the driver reported as blocked (m), as
/// `detourClearance` of the detours.
const _clearance = 50.0;

/// Calculates a car route on the phone, from the road file of the app. It goes
/// round the places to avoid and counts the driver's own limits. No traffic,
/// no alternatives.
class OfflineRouter {
  final Future<String?> Function() _path;
  final Future<List<OwnTrail>> Function() _trails;
  OfflineRouter(this._path, {Future<List<OwnTrail>> Function()? trails})
      : _trails = trails ?? (() async => const []);
  OfflineRouter.onDevice()
      : _path = (() => RoadPackFile.instance.path),
        _trails = (() => StorageService().ownTrails());

  Future<LocalAnswer> route(LatLng from, LatLng to,
      {List<LatLng> via = const [],
      List<LatLng> avoid = const [],
      double? startBearing,
      int bearingRange = 60}) async {
    try {
      final path = await _path();
      if (path == null) return (route: null, outside: false);
      final stops = [from, ...via, to];
      List<OwnTrail> trails;
      try {
        trails = await _trails();
      } catch (_) {
        trails = const []; // the times of the map then
      }
      // In its own isolate: the screen must not stop while it calculates.
      return await _inIsolate(path, stops, startBearing, bearingRange, avoid, trails);
    } catch (_) {
      return (route: null, outside: false);
    }
  }

  // Its own function, so that nothing but these values goes to the isolate.
  static Future<LocalAnswer> _inIsolate(String path, List<LatLng> stops, double? heading, int range,
          List<LatLng> avoid, List<OwnTrail> trails) =>
      Isolate.run(() => calculate(path, stops, heading, range, avoid: avoid, trails: trails));

  /// [near] metres around the stops all roads count, farther away only those
  /// that [far] takes, and only cells are read through which a way no longer
  /// than [stretch] times the straight line (plus [spare] metres) leads.
  static const _tries = [
    (near: 5000.0, stretch: 1.25, spare: 20000.0, all: false),
    (near: 15000.0, stretch: 1.8, spare: 60000.0, all: true),
  ];

  /// The calculation itself (public for tests and measurements). If no way
  /// keeps clear of [avoid], the route leads past them, as a server's would:
  /// the caller sees that and tells the driver.
  static LocalAnswer calculate(String path, List<LatLng> stops, double? heading, int range,
      {List<LatLng> avoid = const [], List<OwnTrail> trails = const []}) {
    final pack = RoadPack.open(path);
    if (pack == null) return (route: null, outside: false);
    try {
      if (stops.any((p) => !pack.has(WayCells.keyOf(p.latitude, p.longitude)))) {
        return (route: null, outside: true);
      }
      final now = DateTime.now();
      for (final blocked in [if (avoid.isNotEmpty) avoid, const <LatLng>[]]) {
        for (var i = 0; i < _tries.length; i++) {
          final route = _try(pack, stops, heading, range, i, blocked, trails, now);
          if (route != null) return (route: route, outside: false);
        }
      }
      return (route: null, outside: false);
    } finally {
      pack.close();
    }
  }

  static RouteResult? _try(RoadPack pack, List<LatLng> stops, double? heading, int range, int attempt,
      List<LatLng> avoid, List<OwnTrail> trails, DateTime now) {
    final t = _tries[attempt];
    final g = Graph(_load(pack, stops, t.near, t.stretch, t.spare, t.all), stops.first.latitude);
    final keys = <int>[];
    for (var i = 0; i < stops.length; i++) {
      final key = g.snap((stops[i].latitude * 1e5).round(), (stops[i].longitude * 1e5).round(),
          heading: i == 0 ? heading : null,
          // A place beside the motorway is reached from the road, not from the
          // motorway. The second try also leaves driveways that lead nowhere.
          penalty: i == 0
              ? null
              : (kind) => kind.isHighway || kind.isRamp ? 150 : (kind == RoadKind.service ? 30 + 500.0 * attempt : 0));
      if (key == null) return null;
      keys.add(key);
    }
    final nodes = g.build(keys);
    g.block([for (final p in avoid) ((p.latitude * 1e5).round(), (p.longitude * 1e5).round())], _clearance);
    applyOwnLimits(g, trails, now);
    final path = <int>[];
    for (var leg = 0; leg + 1 < nodes.length; leg++) {
      if (nodes[leg] == nodes[leg + 1]) continue;
      final all = g.out[nodes[leg]];
      final wanted = path.isNotEmpty
          ? g.after(path.last)
          : heading == null
              ? all
              : [for (final e in all) if (angleBetween(heading, g.bearing(e)) <= range) e];
      // If there is no way on in this direction, turning round is allowed.
      final part = search(g, wanted, nodes[leg + 1]) ?? search(g, all, nodes[leg + 1]);
      if (part == null) return null;
      path.addAll(part);
    }
    return path.isEmpty ? null : buildRoute(g, path, stops.last);
  }

  static RoadSet _load(RoadPack pack, List<LatLng> stops, double near, double stretch, double spare, bool all) {
    final set = RoadSet(pack);
    final legs = [
      for (var i = 0; i + 1 < stops.length; i++)
        (stops[i], stops[i + 1], distanceMeters(stops[i], stops[i + 1]) * stretch + spare)
    ];
    var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
    for (final p in stops) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }
    var widest = 0.0;
    for (final leg in legs) {
      if (leg.$3 > widest) widest = leg.$3;
    }
    final dLat = widest / 2 / 111195, dLon = widest / 2 / 70000;
    for (var y = ((south - dLat) * 100).floor(); y <= ((north + dLat) * 100).floor(); y++) {
      for (var x = ((west - dLon) / 0.015).floor(); x <= ((east + dLon) / 0.015).floor(); x++) {
        final centre = LatLng((y + 0.5) * 0.01, (x + 0.5) * 0.015);
        if (!legs.any((l) => distanceMeters(l.$1, centre) + distanceMeters(centre, l.$2) <= l.$3)) continue;
        final bytes = pack.raw('${y}_$x');
        if (bytes == null) continue;
        final close = stops.any((p) => distanceMeters(p, centre) <= near);
        set.add(bytes, (kind) => close || kind.isMajor || (all && kind.index <= RoadKind.residential.index));
      }
    }
    return set;
  }
}
