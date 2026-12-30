import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/offline/graph.dart';
import '../services/offline/roads.dart';
import '../services/offline/route_builder.dart';
import '../services/offline/search.dart';
import 'route_strip.dart';

/// A road that leaves the route and is another way to the destination: [line]
/// is its beginning, [along] the metres on the route where it leaves. [way] is
/// all of it and a piece of the route behind it, which it comes back to at the
/// metres [back]; null: it goes to the destination itself.
typedef SideRoad = ({List<LatLng> line, double along, RouteResult way, double? back});

/// Finds the roads at the next junctions over which the car also gets to the
/// destination: each is followed until it meets the route again well ahead of
/// the junction, or the destination itself. A road that is only left by turning
/// round, that leads back behind the junction, from which going back would be
/// the faster way on, or whose way on is not known, is none. So are detours far longer than the piece of route they replace.
/// Pure calculation; never a guess.
class SideRoads {
  /// The length drawn of each (m).
  static const drawn = 250.0;

  /// Most of them at one junction.
  static const mostAtOne = 3;

  /// Closer to the junction than this (m) coming back is only round the block.
  static const backAfter = 300.0;

  /// A way may be this many times the piece of route it replaces, plus [_spare],
  /// and at most [_mostExtra] longer (m).
  static const _times = 2.0, _spare = 300.0, _mostExtra = 10000.0;

  /// Farther from the route than this (m) at least once: else it is only the
  /// lane beside it.
  static const _strays = 40.0;

  /// The destination lies at a road within this distance (m).
  static const _atDestination = 25.0;

  /// Roads that are a way for passing through.
  static bool passable(RoadKind kind) => kind != RoadKind.service && kind != RoadKind.livingStreet;

  /// The side roads between [from] and [to] metres along the route. [set] holds
  /// the roads around; the search ends where they end.
  static List<SideRoad> find({
    required RoadSet set,
    required List<LatLng> route,
    required List<double> cumulative,
    required double from,
    required double to,
  }) {
    if (set.roads.isEmpty || route.length < 2) return const [];
    final g = Graph(set, route.first.latitude)..build(const []);
    final strip = RouteStrip(route, cumulative, from - 1500, g.lonMetres);
    final on = <int, double>{};
    final nodes = g.out.length;
    for (var n = 0; n < nodes; n++) {
      final (y, x) = _place(g, n);
      final along = strip.along(y, x, within: 3);
      if (along != null) on[n] = along;
    }
    // Only junctions the route really drives through: a bridge above it has a
    // point near the line, too, but no road along it.
    final driven = <int, List<int>>{}; // node -> the edges of the route into it
    final routeEdges = <int>{};
    for (final n in on.keys) {
      for (final e in g.out[n]) {
        final there = on[g.head(e)];
        if (there == null || there <= on[n]! || !_onStrip(g, e, strip)) continue;
        routeEdges.add(e);
        (driven[g.head(e)] ??= []).add(e);
      }
    }
    final clock = _clock(g, on, routeEdges);
    final goals = _destinationEdges(g, route.last);
    final out = <SideRoad>[];
    final junctions = [
      for (final k in driven.keys)
        if (on[k]! >= from && on[k]! <= to) k,
    ]..sort((a, b) => on[a]!.compareTo(on[b]!));
    for (final j in junctions) {
      final here = <SideRoad>[];
      final tried = <int>{};
      for (final into in driven[j]!) {
        for (final e in g.after(into)) {
          if (e == (into ^ 1) || routeEdges.contains(e) || !g.road(e).type.through || !tried.add(e)) continue;
          if (g.turn(into, e).abs() > 150) continue; // back beside the route
          final way = _wayRound(g, e, on[j]!, on, clock, routeEdges, goals, cumulative.last, strip);
          if (way == null) continue;
          final join = way.join;
          here.add((
            line: _cut(_line(g, way.path)),
            along: on[j]!,
            // With the first piece of the route, for the turn back onto it.
            way: buildRoute(g, [...way.path, ?join], route.last),
            back: join == null ? null : on[g.tail(join)],
          ));
        }
      }
      out.addAll(here.take(mostAtOne));
    }
    return out;
  }

  static (int, int) _place(Graph g, int node) {
    final k = g.keyOfNode(node);
    return (k ~/ 100000000, k % 100000000);
  }

  static bool _onStrip(Graph g, int e, RouteStrip strip) {
    final r = g.road(e);
    return g.points(e).every((i) => strip.along(r.lat[i], r.lon[i], within: 6) != null);
  }

  /// The driving time (s) along the route at a number of metres. Pieces of the
  /// route on roads that are not known count as 50 km/h.
  static double Function(double) _clock(Graph g, Map<int, double> on, Set<int> routeEdges) {
    const usual = 50 / 3.6;
    final edges = routeEdges.toList()..sort((a, b) => on[g.tail(a)]!.compareTo(on[g.tail(b)]!));
    final at = <double>[0], time = <double>[0];
    for (final e in edges) {
      final a = on[g.tail(e)]!, b = on[g.head(e)]!;
      if (a < at.last - 1) continue;
      time.add(time.last + (a - at.last) / usual);
      at.add(a);
      time.add(time.last + g.time(e));
      at.add(b);
    }
    return (m) {
      var lo = 0, hi = at.length - 1;
      while (lo < hi) {
        final mid = (lo + hi + 1) >> 1;
        at[mid] <= m ? lo = mid : hi = mid - 1;
      }
      if (lo == at.length - 1 || at[lo + 1] <= at[lo]) return time[lo] + (m - at[lo]) / usual;
      return time[lo] + (time[lo + 1] - time[lo]) * (m - at[lo]) / (at[lo + 1] - at[lo]);
    };
  }

  /// The fastest way over the edge [first] that gets back to the route or to
  /// the destination, as edges; null if there is none worth it. [join]: the
  /// edge of the route it goes on along.
  static ({List<int> path, int? join})? _wayRound(
    Graph g,
    int first,
    double along,
    Map<int, double> on,
    double Function(double) clock,
    Set<int> routeEdges,
    Set<int> goals,
    double end,
    RouteStrip strip,
  ) {
    bool worth(double way, double gap) => way <= _times * gap + _spare && way - gap <= _mostExtra;
    final longest = math.min(_times * (end - along) + _spare, end - along + _mostExtra);
    final start = clock(along);
    var goingBack = double.infinity; // seconds lost by going back to the junction
    final best = <int, double>{first: g.time(first)}, metres = <int, double>{first: g.length(first)};
    final parent = <int, int>{};
    final done = <int>{};
    final open = EdgeHeap()..add(g.time(first), first);
    List<int> path(int last) => [for (int? e = last; e != null; e = parent[e]) e].reversed.toList();

    while (open.isNotEmpty) {
      final e = open.takeFirst();
      if (!done.add(e)) continue;
      final time = best[e]!, way = metres[e]!;
      if (way > longest) continue;
      final behind = _besideBehind(g, e, along, strip);
      if (behind != null) {
        goingBack = math.min(goingBack, time + start - clock(behind));
        continue;
      }
      if (goals.contains(e) && worth(way, end - along)) {
        return time - (clock(end) - start) <= goingBack ? (path: path(e), join: null) : null;
      }
      final next = g.after(e);
      final back = on[g.head(e)];
      if (back != null) {
        final lost = time - (clock(back) - start), gap = back - along;
        if (gap <= 20) goingBack = math.min(goingBack, lost);
        // On the route again: well ahead and able to drive on along it?
        if (gap >= backAfter && worth(way, gap) && lost <= goingBack && next.any(routeEdges.contains)) {
          final p = path(e);
          if (_farFrom(g, p, strip)) return (path: p, join: next.firstWhere(routeEdges.contains));
        }
        continue; // never along the route or across it: that is no other way
      }
      for (final n in next) {
        // Turning round at a dead end is no way.
        if (n == (e ^ 1) || !g.road(n).type.through || done.contains(n)) continue;
        final t = time + g.time(n) + turnCost(g, e, n);
        if (t < (best[n] ?? double.infinity)) {
          best[n] = t;
          metres[n] = way + g.length(n);
          parent[n] = e;
          open.add(t, n);
        }
      }
    }
    return null;
  }

  /// Where [e] runs beside the road the car came on, e.g. on the other
  /// carriageway: the metres along the route, null if it does not.
  static double? _besideBehind(Graph g, int e, double along, RouteStrip strip) {
    final r = g.road(e);
    for (final i in g.points(e)) {
      final at = strip.along(r.lat[i], r.lon[i], within: _strays);
      if (at != null && at < along - 60) return at;
    }
    return null;
  }

  static bool _farFrom(Graph g, List<int> path, RouteStrip strip) => path.any((e) {
    final r = g.road(e);
    return g.points(e).any((i) => strip.along(r.lat[i], r.lon[i], within: _strays) == null);
  });

  /// The edges the destination lies at.
  static Set<int> _destinationEdges(Graph g, LatLng at) {
    final y = (at.latitude * 1e5).round(), x = (at.longitude * 1e5).round();
    return {
      for (var n = 0; n < g.out.length; n++)
        for (final e in g.out[n])
          if (RouteStrip.beside(g, e, y, x).$1 <= _atDestination) e,
    };
  }

  static List<LatLng> _line(Graph g, List<int> path) {
    final line = <LatLng>[];
    for (final e in path) {
      final r = g.road(e);
      for (final i in g.points(e).skip(line.isEmpty ? 0 : 1)) {
        line.add(LatLng(r.lat[i] / 1e5, r.lon[i] / 1e5));
      }
    }
    return line;
  }

  static List<LatLng> _cut(List<LatLng> line) {
    final lengths = cumulativeDistances(line);
    if (lengths.last <= drawn) return line;
    return [
      for (var i = 0; i < line.length; i++)
        if (lengths[i] < drawn) line[i],
      pointAlong(line, lengths, drawn),
    ];
  }
}
