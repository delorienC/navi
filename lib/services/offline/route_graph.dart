// The roads loaded for one calculation and the ways over them.

import 'package:latlong2/latlong.dart';

import '../../models.dart';
import '../geo_math.dart';
import '../own_trail.dart';
import '../offline_router.dart';
import 'graph.dart';
import 'own_paces.dart';
import 'road_reader.dart';
import 'roads.dart';
import 'route_cost.dart';
import 'scenic_route.dart';
import 'search.dart';
import 'yard.dart';
import '../road_data/road_packs.dart';

/// How far a route stays from a place the driver reported as blocked (m), as
/// `detourClearance` of the detours.
const _clearance = 50.0;

RouteResult? scenicRoute(Graph g, List<int> nodes, WishJob job, List<int> fast, {required bool onlySeen}) {
  final file = job.scenery;
  if (file == null || nodes.first == nodes.last) return null;
  return ScenicRoute(
    g,
    startEdges(g, nodes.first, job.heading, 60),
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
List<int> startEdges(Graph g, int node, double? heading, int range) {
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
/// The second try is as small as the first, but leaves yards (see [routeGraph]).
const routeTries = [
  (near: 5000.0, stretch: 1.25, spare: 20000.0, all: false),
  (near: 5000.0, stretch: 1.25, spare: 20000.0, all: false),
  (near: 15000.0, stretch: 1.8, spare: 60000.0, all: true),
];

/// The roads for one attempt and the node of every stop.
(Graph, List<int>)? routeGraph(
  RoadPacks pack,
  List<LatLng> stops,
  double? heading,
  int attempt,
  List<LatLng> avoid,
  List<OwnTrail> trails,
  DateTime now,
) {
  final set = roadsAround(pack, stops, routeTries[attempt]);
  var made = _snapped(set, stops, heading, attempt, const {});
  // A yard behind a gate has roads, too, but no way out of it. If the first
  // try found no way, the stops go to the next road that leads on.
  final yards = <Road>{};
  for (var i = 0; attempt > 0 && made != null && i < _yards; i++) {
    if (routePath(made.$1, made.$2, null, 0, null) != null || made.$2.toSet().length == 1) break;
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
const _yards = 6;

(Graph, List<int>)? _snapped(RoadSet set, List<LatLng> stops, double? heading, int attempt, Set<Road> without) {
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

List<int>? routePath(Graph g, List<int> nodes, double? heading, int range, RouteCost? cost) {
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
