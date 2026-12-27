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
import 'offline/graph.dart';
import 'offline/own_paces.dart';
import 'offline/refused.dart';
import 'offline/road_reader.dart';
import 'offline/roads.dart';
import 'offline/route_builder.dart';
import 'offline/route_cost.dart';
import 'offline/scenic_route.dart';
import 'offline/search.dart';
import 'offline/yard.dart';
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

/// How far a route stays from a place the driver reported as blocked (m), as
/// `detourClearance` of the detours.
const _clearance = 50.0;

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
      final made = _graph(pack, stops, heading, 0, const [], const [], DateTime.now());
      if (made == null) return null;
      final (g, nodes) = made;
      g.moving = heading != null;
      g.closed = edgesAlong(g, closed, least: 60);
      var at = 1;
      return [
        for (final t in targets)
          () {
            final path = _path(g, [nodes.first, ...nodes.sublist(at, at += t.length)], heading, 60, null);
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
        for (var i = 0; i < _tries.length; i++) {
          final made = _graph(pack, job.stops, job.heading, i, blocked, trails, DateTime.now());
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
              fast ??= _path(g, nodes, job.heading, 60, null);
              if (fast == null) break;
              if (!given) give?.call([...routes]);
              given = true;
              final route = _scenic(g, nodes, job, fast, onlySeen: wish == RouteWish.scenic)?.copyWith(wishes: {wish});
              give?.call([?route]);
              // None is worth it: no wider search either.
              route == null ? none++ : routes.add(route);
              continue;
            }
            final path = _path(g, nodes, job.heading, 60, RouteCost.of(wish, g));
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

  static RouteResult? _scenic(Graph g, List<int> nodes, WishJob job, List<int> fast, {required bool onlySeen}) {
    final file = job.scenery;
    if (file == null || nodes.first == nodes.last) return null;
    return ScenicRoute(
      g,
      _starts(g, nodes.first, job.heading, 60),
      nodes.last,
      fast,
      from: job.stops.first,
      to: job.stops.last,
      file: file,
      parking: job.parking,
      now: job.start ?? DateTime.now(),
      keep: job.keep,
      onlySeen: onlySeen,
    ).find();
  }

  /// The edges out of [node] in the driving direction; all if there are none.
  static List<int> _starts(Graph g, int node, double? heading, int range) {
    final all = g.out[node];
    if (heading == null) return all;
    final on = [
      for (final e in all)
        if (angleBetween(heading, g.bearing(e)) <= range) e,
    ];
    return on.isEmpty ? all : on;
  }

  /// The lights of a big junction lie on several links: those close together
  /// are counted once.
  /// The second try is as small as the first, but leaves yards (see [_graph]).
  static const _tries = [
    (near: 5000.0, stretch: 1.25, spare: 20000.0, all: false),
    (near: 5000.0, stretch: 1.25, spare: 20000.0, all: false),
    (near: 15000.0, stretch: 1.8, spare: 60000.0, all: true),
  ];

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
    final made = _graph(pack, stops, heading, attempt, avoid, trails, now);
    if (made == null) return null;
    final path = _path(made.$1, made.$2, heading, range, null);
    return path == null ? null : buildRoute(made.$1, path, stops.last);
  }

  /// The roads for one attempt and the node of every stop.
  static (Graph, List<int>)? _graph(
    RoadPacks pack,
    List<LatLng> stops,
    double? heading,
    int attempt,
    List<LatLng> avoid,
    List<OwnTrail> trails,
    DateTime now,
  ) {
    final set = roadsAround(pack, stops, _tries[attempt]);
    var made = _snapped(set, stops, heading, attempt, const {});
    // A yard behind a gate has roads, too, but no way out of it. If the first
    // try found no way, the stops go to the next road that leads on.
    final yards = <Road>{};
    for (var i = 0; attempt > 0 && made != null && i < _yards; i++) {
      if (_path(made.$1, made.$2, null, 0, null) != null || made.$2.toSet().length == 1) break;
      final here = [for (final node in made.$2) ?yardAround(made.$1, node)]..sort((a, b) => a.$2.compareTo(b.$2));
      if (here.isEmpty) break;
      yards.addAll(here.first.$1); // the smallest first
      final next = _snapped(set, stops, heading, attempt, yards);
      if (next == null) break;
      made = next;
    }
    if (made == null) return null;
    final (g, nodes) = made;
    g.block([for (final p in avoid) ((p.latitude * 1e5).round(), (p.longitude * 1e5).round())], _clearance);
    applyOwnLimits(g, trails, now);
    return (g, nodes);
  }

  /// How many yards are left, also one inside the other.
  static const _yards = 6;

  static (Graph, List<int>)? _snapped(
    RoadSet set,
    List<LatLng> stops,
    double? heading,
    int attempt,
    Set<Road> without,
  ) {
    final g = Graph(set, stops.first.latitude);
    final keys = <int>[];
    for (var i = 0; i < stops.length; i++) {
      final key = g.snap(
        (stops[i].latitude * 1e5).round(),
        (stops[i].longitude * 1e5).round(),
        heading: i == 0 ? heading : null,
        without: without,
        // A place beside the motorway is reached from the road, not from the
        // motorway. The later tries also leave driveways that lead nowhere.
        penalty: i == 0
            ? null
            : (kind) => kind.isHighway || kind.isRamp
                  ? 150
                  : (kind == RoadKind.service
                        ? attempt == 0
                              ? 30
                              : 530
                        : 0),
      );
      if (key == null) return null;
      keys.add(key);
    }
    return (g, g.build(keys));
  }

  static List<int>? _path(Graph g, List<int> nodes, double? heading, int range, RouteCost? cost) {
    final path = <int>[];
    for (var leg = 0; leg + 1 < nodes.length; leg++) {
      if (nodes[leg] == nodes[leg + 1]) continue;
      final all = g.out[nodes[leg]];
      final wanted = path.isNotEmpty
          ? g.after(path.last)
          : heading == null
          ? all
          : [
              for (final e in all)
                if (angleBetween(heading, g.bearing(e)) <= range) e,
            ];
      // If there is no way on in this direction, turning round is allowed.
      final part = search(g, wanted, nodes[leg + 1], cost: cost) ?? search(g, all, nodes[leg + 1], cost: cost);
      if (part == null) return null;
      path.addAll(part);
    }
    return path.isEmpty ? null : path;
  }
}
