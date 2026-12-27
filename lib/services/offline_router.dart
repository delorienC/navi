import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../route_wish.dart';
import 'geo_math.dart';
import 'osm_points.dart';
import 'route_lights.dart';
import 'own_trail.dart';
import 'error_trace.dart';
import 'parking.dart';
import 'offline/refused.dart';
import 'offline/route_builder.dart';
import 'offline/route_cost.dart';
import 'offline/route_graph.dart';
import 'in_isolate.dart';
import 'moon.dart';
import 'road_data/road_library.dart';
import 'road_data/road_packs.dart';
import 'scenery.dart';
import 'storage_service.dart';
import 'way_cells.dart';

/// [route] is null if the phone cannot do it; [outside]: because a place lies
/// outside the road file.
typedef LocalAnswer = ({RouteResult? route, bool outside});

/// What the routes of [OfflineRouter.wished] are asked for with.
class WishJob {
  final List<LatLng> stops;
  final List<RouteWish> wishes;
  final double? heading;
  final List<LatLng> avoid;

  /// Ways, in their direction, that are taken only if there is no other.
  final List<List<LatLng>> refused;

  /// The way back along the road driven: still less wanted.
  final List<LatLng> back;

  /// Roads closed to the vehicle (motorbikes).
  final List<List<LatLng>> closed;

  /// The traffic lights of the region (see [lightsOnLinks]).
  final List<int> lights;

  /// The file of [Scenery] and when the drive begins, for the scenic wish.
  final Uint8List? scenery;
  final DateTime? start;

  /// The file of [ParkingFile], to say where one can stop.
  final Uint8List? parking;

  /// The scenic route the car has left, from there on: it leads back to it.
  final List<LatLng> keep;
  const WishJob(
    this.stops,
    this.wishes, {
    this.heading,
    this.avoid = const [],
    this.refused = const [],
    this.back = const [],
    this.closed = const [],
    this.lights = const [],
    this.scenery,
    this.start,
    this.parking,
    this.keep = const [],
  });
}

typedef _Asked = ({List<String> paths, WishJob job, List<OwnTrail> trails});

/// Calculates a car route on the phone, from the road files on the phone. It goes
/// round the places to avoid and counts the driver's own limits. No traffic.
class OfflineRouter {
  final Future<List<String>> Function() _paths;
  final Future<List<OwnTrail>> Function() _trails;
  OfflineRouter(this._paths, {Future<List<OwnTrail>> Function()? trails}) : _trails = trails ?? (() async => const []);
  OfflineRouter.onDevice() : _paths = RoadLibrary.instance.paths, _trails = (() => StorageService().ownTrails());

  Future<LocalAnswer> route(
    LatLng from,
    LatLng to, {
    List<LatLng> via = const [],
    List<LatLng> avoid = const [],
    double? startBearing,
    int bearingRange = 60,
  }) async {
    try {
      final paths = await _paths();
      if (paths.isEmpty) return (route: null, outside: false);
      final stops = [from, ...via, to];
      List<OwnTrail> trails;
      try {
        trails = await _trails();
      } catch (e) {
        ErrorTrace.note('own trails', e);
        trails = const []; // the times of the map then
      }
      // In its own isolate: the screen must not stop while it calculates.
      return await _inIsolate(paths, stops, startBearing, bearingRange, avoid, trails);
    } catch (e) {
      ErrorTrace.note('route without network', e);
      return (route: null, outside: false);
    }
  }

  // Its own function, so that nothing but these values goes to the isolate.
  static Future<LocalAnswer> _inIsolate(
    List<String> paths,
    List<LatLng> stops,
    double? heading,
    int range,
    List<LatLng> avoid,
    List<OwnTrail> trails,
  ) => ErrorTrace.isolate(() => calculate(paths, stops, heading, range, avoid: avoid, trails: trails));

  /// The best route for each of [wishes], in their order; empty if the phone
  /// cannot do it, or finds no scenic one.
  Future<List<RouteResult>> wished(
    LatLng from,
    LatLng to,
    List<RouteWish> wishes, {
    double? heading,
    List<LatLng> avoid = const [],
    List<List<LatLng>> refused = const [],
    List<LatLng> back = const [],
    List<List<LatLng>> closed = const [],
    List<LatLng> keep = const [],
  }) async {
    try {
      final asked = await _job(
        from,
        to,
        wishes,
        heading: heading,
        avoid: avoid,
        refused: refused,
        back: back,
        closed: closed,
        keep: keep,
      );
      return asked == null ? const [] : await _wishesInIsolate(asked);
    } catch (e) {
      ErrorTrace.note('wished routes without network', e);
      return const [];
    }
  }

  /// All routes to choose from: first those of [RouteWish.plain], then
  /// those of [RouteWish.nice], each empty if there is none. All on the same roads, read
  /// once. Who stops listening stops the calculation.
  Stream<List<RouteResult>> options(LatLng from, LatLng to, {List<List<LatLng>> closed = const []}) =>
      inIsolate(() async {
        final asked = await _job(from, to, const [...RouteWish.plain, ...RouteWish.nice], closed: closed);
        return asked == null ? null : _optionsOf(asked);
      }, name: 'routes to choose without network');

  // Its own function, too: see [_inIsolate].
  static Work<List<RouteResult>> _optionsOf(_Asked asked) =>
      (give) => calculateWishes(asked.paths, asked.job, trails: asked.trails, give: give);

  /// The best way from [from] along the places of each of [targets], in their
  /// order, null where there is none; all on the same roads, read once. Null if
  /// the phone cannot do it.
  Future<List<RouteResult?>?> toEach(
    LatLng from,
    List<List<LatLng>> targets, {
    double? heading,
    List<List<LatLng>> closed = const [],
  }) async {
    try {
      final paths = await _paths();
      return paths.isEmpty || targets.isEmpty ? null : await _eachInIsolate(paths, from, targets, heading, closed);
    } catch (e) {
      ErrorTrace.note('ways to places without network', e);
      return null;
    }
  }

  static Future<List<RouteResult?>?> _eachInIsolate(
    List<String> paths,
    LatLng from,
    List<List<LatLng>> targets,
    double? heading,
    List<List<LatLng>> closed,
  ) => ErrorTrace.isolate(() => calculateEach(paths, from, targets, heading: heading, closed: closed));

  /// The calculation behind [toEach].
  static List<RouteResult?>? calculateEach(
    List<String> paths,
    LatLng from,
    List<List<LatLng>> targets, {
    double? heading,
    List<List<LatLng>> closed = const [],
  }) {
    final pack = RoadPacks.open(paths);
    if (pack == null) return null;
    try {
      final stops = [from, for (final t in targets) ...t];
      if (stops.any((p) => !pack.has(WayCells.keyOf(p.latitude, p.longitude)))) return null;
      final made = routeGraph(pack, stops, heading, 0, const [], const [], DateTime.now());
      if (made == null) return null;
      final (g, nodes) = made;
      g.moving = heading != null;
      g.closed = edgesAlong(g, closed, least: 60);
      var at = 1;
      return [
        for (final t in targets)
          () {
            final path = routePath(g, [nodes.first, ...nodes.sublist(at, at += t.length)], heading, 60, null);
            return path == null ? null : buildRoute(g, path, t.last);
          }(),
      ];
    } finally {
      pack.close();
    }
  }

  Future<_Asked?> _job(
    LatLng from,
    LatLng to,
    List<RouteWish> wishes, {
    double? heading,
    List<LatLng> avoid = const [],
    List<List<LatLng>> refused = const [],
    List<LatLng> back = const [],
    required List<List<LatLng>> closed,
    List<LatLng> keep = const [],
  }) async {
    final paths = await _paths();
    if (paths.isEmpty) return null;
    List<OwnTrail> trails;
    try {
      trails = await _trails();
    } catch (e) {
      ErrorTrace.note('own trails', e);
      trails = const [];
    }
    final job = WishJob(
      [from, to],
      wishes,
      heading: heading,
      avoid: avoid,
      refused: refused,
      back: back,
      closed: closed,
      lights: await _lightsAround(from, to),
      scenery: wishes.any((w) => w.isNice) ? await Scenery.bytes() : null,
      parking: wishes.any((w) => w.isNice) ? await ParkingFile.bytes() : null,
      start: lightClock(),
      keep: keep,
    );
    return (paths: paths, job: job, trails: trails);
  }

  static Future<List<RouteResult>> _wishesInIsolate(_Asked asked) =>
      ErrorTrace.isolate(() => calculateWishes(asked.paths, asked.job, trails: asked.trails));

  static Future<List<int>> _lightsAround(LatLng a, LatLng b) async {
    await OsmPoints.instance.load();
    final room = 0.1 + distanceMeters(a, b) / 111195 * 0.3;
    final lat = [a.latitude, b.latitude]..sort(), lon = [a.longitude, b.longitude]..sort();
    final found = OsmPoints.instance.around(
      south: lat.first - room,
      north: lat.last + room,
      west: lon.first - room * 1.5,
      east: lon.last + room * 1.5,
    );
    return Int32List.fromList([
      for (final p in found)
        if (p.kind == OsmPointKind.light) ...[(p.at.latitude * 1e5).round(), (p.at.longitude * 1e5).round()],
    ]);
  }

  /// The calculation behind [wished] and [options] (public for tests and
  /// measurements). With [give] the plain routes are given as soon as they are
  /// there, then each of the nice ones.
  static List<RouteResult> calculateWishes(
    List<String> paths,
    WishJob job, {
    List<OwnTrail> trails = const [],
    void Function(List<RouteResult>)? give,
  }) {
    final pack = RoadPacks.open(paths);
    if (pack == null) return const [];
    try {
      if (job.stops.any((p) => !pack.has(WayCells.keyOf(p.latitude, p.longitude)))) return const [];
      for (final blocked in [if (job.avoid.isNotEmpty) job.avoid, const <LatLng>[]]) {
        for (var i = 0; i < routeTries.length; i++) {
          final made = routeGraph(pack, job.stops, job.heading, i, blocked, trails, DateTime.now());
          if (made == null) continue;
          final (g, nodes) = made;
          g.refused = edgesAlong(g, job.refused);
          g.back = edgesAlong(g, [job.back]);
          g.moving = job.heading != null;
          g.closed = edgesAlong(g, job.closed, least: 60);
          g.lights = lightsOnLinks(g, job.lights);
          final routes = <RouteResult>[];
          List<int>? fast; // looked for once
          var given = false, none = 0;
          for (final wish in job.wishes) {
            if (wish.isNice) {
              // No way at all: the wider search, which also leaves yards.
              fast ??= routePath(g, nodes, job.heading, 60, null);
              if (fast == null) break;
              if (!given) give?.call([...routes]);
              given = true;
              final route = scenicRoute(
                g,
                nodes,
                job,
                fast,
                onlySeen: wish == RouteWish.scenic,
              )?.copyWith(wishes: {wish});
              give?.call([?route]);
              // None is worth it: no wider search either.
              route == null ? none++ : routes.add(route);
              continue;
            }
            final path = routePath(g, nodes, job.heading, 60, RouteCost.of(wish, g));
            if (path == null) break;
            if (wish == RouteWish.fastest) fast = path;
            final route = buildRoute(g, path, job.stops.last);
            routes.add(
              route.copyWith(wishes: {wish}, lights: job.lights.isEmpty ? null : lightsOnRoute(route, job.lights)),
            );
          }
          if (routes.length + none == job.wishes.length) return routes;
        }
      }
      return const [];
    } finally {
      pack.close();
    }
  }

  /// The calculation itself (public for tests and measurements). If no way
  /// keeps clear of [avoid], the route leads past them, as a server's would:
  /// the caller sees that and tells the driver.
  static LocalAnswer calculate(
    List<String> paths,
    List<LatLng> stops,
    double? heading,
    int range, {
    List<LatLng> avoid = const [],
    List<OwnTrail> trails = const [],
  }) {
    final pack = RoadPacks.open(paths);
    if (pack == null) return (route: null, outside: false);
    try {
      if (stops.any((p) => !pack.has(WayCells.keyOf(p.latitude, p.longitude)))) {
        return (route: null, outside: true);
      }
      final now = DateTime.now();
      for (final blocked in [if (avoid.isNotEmpty) avoid, const <LatLng>[]]) {
        for (var i = 0; i < routeTries.length; i++) {
          final route = _try(pack, stops, heading, range, i, blocked, trails, now);
          if (route != null) return (route: route, outside: false);
        }
      }
      return (route: null, outside: false);
    } finally {
      pack.close();
    }
  }

  static RouteResult? _try(
    RoadPacks pack,
    List<LatLng> stops,
    double? heading,
    int range,
    int attempt,
    List<LatLng> avoid,
    List<OwnTrail> trails,
    DateTime now,
  ) {
    final made = routeGraph(pack, stops, heading, attempt, avoid, trails, now);
    if (made == null) return null;
    final path = routePath(made.$1, made.$2, heading, range, null);
    return path == null ? null : buildRoute(made.$1, path, stops.last);
  }
}
