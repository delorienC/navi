import 'dart:typed_data';

import 'graph.dart';
import 'route_cost.dart';
import 'search.dart';

/// The cheapest ways over many places in one go: a search from the start and
/// one from the goal, each until it has met all of the places. A search of its
/// own for every place would look at the same roads again and again.
class WayTree {
  final List<int> _there, _on;
  final Uint8List _met;
  WayTree._(this._there, this._on, this._met);

  /// [over]: the edges the ways are asked for with [by].
  factory WayTree(Graph g, Iterable<int> first, int goal, Set<int> over, RouteCost cost) {
    final met = Uint8List(g.edgeCount);
    final there = _spread(g, first, over, cost, met, 1);
    final last = [
      for (final e in g.into(goal))
        if (g.out[g.tail(e)].contains(e)) e,
    ];
    final on = _spread(g, last, over, cost, met, 2, back: true);
    return WayTree._(there, on, met);
  }

  /// The cheapest way from the start over [edge] to the goal and the place of
  /// [edge] in it; null if there is none.
  (List<int>, int)? by(int edge) {
    if (_met[edge] != 3) return null;
    final path = <int>[];
    for (var e = edge; e >= 0; e = _there[e]) {
      path.add(e);
    }
    final way = path.reversed.toList(), at = way.length - 1;
    for (var e = _on[edge]; e >= 0; e = _on[e]) {
      way.add(e);
    }
    return (way, at);
  }

  /// For every edge the one before it (with [back] the one after it).
  static Int32List _spread(
    Graph g,
    Iterable<int> first,
    Set<int> over,
    RouteCost by,
    Uint8List met,
    int bit, {
    bool back = false,
  }) {
    final turns = g.turns, into = back ? turns.into : null;
    final best = Float64List(g.edgeCount)..fillRange(0, g.edgeCount, double.infinity);
    final parent = Int32List(g.edgeCount)..fillRange(0, g.edgeCount, -1);
    final open = EdgeHeap();
    var left = over.length;
    for (final e in first) {
      open.add(best[e] = edgeCost(g, by, e), e);
    }
    while (open.isNotEmpty && left > 0) {
      final cost = open.leastCost, e = open.takeFirst();
      if (cost > best[e]) continue; // met on a cheaper way since
      if (over.contains(e) && met[e] & bit == 0) {
        met[e] |= bit;
        left--;
      }
      final begin = into == null ? turns.begin(e) : into.begin(e);
      final end = into == null ? begin + turns.many(e) : into.end(e);
      for (var i = begin; i < end; i++) {
        final n = into == null ? turns.to(i) : into.from(i);
        if (best[n] <= cost) continue;
        final turn = into == null ? by.turn(e, n, turns.seconds(i)) : by.turn(n, e, into.seconds(i));
        final sum = cost + turn + edgeCost(g, by, n);
        if (sum >= best[n]) continue;
        best[n] = sum;
        parent[n] = e;
        open.add(sum, n);
      }
    }
    return parent;
  }
}
