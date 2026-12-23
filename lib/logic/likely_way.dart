import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/offline/graph.dart';
import '../services/offline/roads.dart';
import 'route_strip.dart';

/// The way a car probably takes without a destination: along the road it is
/// on, over junctions straight on or where the road of the same name goes. It
/// ends where that is open, e.g. where the road meets another one.
List<LatLng> likelyWay(RoadSet set, LatLng at, double heading, {double reach = 1500}) {
  if (set.roads.isEmpty) return const [];
  final g = Graph(set, at.latitude)..build(const []);
  final first = _roadOf(g, at, heading);
  if (first == null) return const [];
  final line = <LatLng>[];
  var metres = -g.length(first);
  void add(int e) {
    final r = g.road(e);
    for (final i in g.points(e).skip(line.isEmpty ? 0 : 1)) {
      line.add(LatLng(r.lat[i] / 1e5, r.lon[i] / 1e5));
    }
    metres += g.length(e);
  }

  final seen = <int>{first};
  int? e = first;
  while (e != null) {
    add(e);
    if (metres >= reach) break;
    e = _next(g, e, seen);
    if (e != null && !seen.add(e)) break;
  }
  return line;
}

/// The road the car is on, in its direction; null if none is near.
int? _roadOf(Graph g, LatLng at, double heading) {
  final y = (at.latitude * 1e5).round(), x = (at.longitude * 1e5).round();
  int? best;
  var least = double.infinity;
  for (final edges in g.out) {
    for (final e in edges) {
      final (metres, course) = RouteStrip.beside(g, e, y, x);
      if (metres > 25) continue;
      final gap = angleBetween(course, heading);
      if (gap > 45) continue;
      final score = metres + gap / 3;
      if (score < least) (best, least) = (e, score);
    }
  }
  return best;
}

bool _same(Road a, Road b) => (a.name.isNotEmpty && a.name == b.name) || (a.ref.isNotEmpty && a.ref == b.ref);

int? _next(Graph g, int e, Set<int> seen) {
  final on = [for (final n in g.after(e)) if (n != (e ^ 1)) n];
  if (on.length <= 1) return on.firstOrNull;
  final here = g.road(e);
  if (here.type.roundabout) {
    // Straight over it: out where the road goes on as it came in.
    final came = seen.lastWhere((s) => !g.road(s).type.roundabout, orElse: () => e);
    final out = on.where((n) => !g.road(n).type.roundabout).firstOrNull;
    if (out != null && angleBetween(g.bearing(came, atEnd: true), g.bearing(out)) <= 45) return out;
    return on.where((n) => g.road(n).type.roundabout).firstOrNull;
  }
  double score(int n) {
    final r = g.road(n);
    return g.turn(e, n).abs() -
        (_same(here, r) ? 50 : 0) +
        (r.type.kind.index > here.type.kind.index ? 15 : 0);
  }

  on.sort((a, b) => score(a).compareTo(score(b)));
  final best = on.first;
  // Two ways as good as each other, or a turn: nobody knows.
  if (score(best) > 45 || score(on[1]) - score(best) < 15) return null;
  return best;
}
