import 'dart:typed_data';

import 'graph.dart';
import 'refused.dart';
import 'route_cost.dart';
import 'turns.dart';

/// Seconds lost when turning from [from] into [to].
double turnCost(Graph g, int from, int to) => turnSeconds(g, from, to).toDouble();

/// What [edge] costs with [by], dearer if it is closed or not wanted.
double edgeCost(Graph g, RouteCost by, int edge) {
  final cost = by.edge(edge);
  if (g.closed.isNotEmpty && g.closed.contains(edge)) return cost * closedFactor;
  if (g.back.isNotEmpty && g.back.contains(edge)) return cost * backFactor;
  return g.refused.isNotEmpty && g.refused.contains(edge) ? cost * refusedFactor : cost;
}

/// The cheapest way (A*; by [cost], else the fastest) that starts with one of [first] and ends at [goal], as
/// edges; null if there is none.
List<int>? search(Graph g, Iterable<int> first, int goal, {RouteCost? cost}) {
  final by = cost ?? FastestCost(g), turns = g.turns;
  final floor = by.floor;
  final best = Float64List(g.edgeCount)..fillRange(0, g.edgeCount, double.infinity);
  final parent = Int32List(g.edgeCount)..fillRange(0, g.edgeCount, -1);
  final done = Uint8List(g.edgeCount);
  final open = EdgeHeap();
  final goalLat = g.latOf(goal), goalLon = g.lonOf(goal);

  void push(int edge, double cost, int from) {
    if (cost >= best[edge]) return;
    best[edge] = cost;
    parent[edge] = from;
    final at = g.head(edge);
    open.add(cost + g.metres(g.latOf(at), g.lonOf(at), goalLat, goalLon) * floor, edge);
  }

  for (final e in first) {
    push(e, edgeCost(g, by, e), -1);
  }
  while (open.isNotEmpty) {
    final e = open.takeFirst();
    if (done[e] == 1) continue;
    done[e] = 1;
    if (g.head(e) == goal) {
      final path = [e];
      for (var p = parent[e]; p >= 0; p = parent[p]) {
        path.add(p);
      }
      return path.reversed.toList();
    }
    final begin = turns.begin(e), end = begin + turns.many(e);
    for (var i = begin; i < end; i++) {
      final n = turns.to(i);
      if (done[n] == 0) push(n, best[e] + edgeCost(g, by, n) + by.turn(e, n, turns.seconds(i)), e);
    }
  }
  return null;
}

/// The edges still to look at, the cheapest first (a binary heap).
class EdgeHeap {
  var _cost = Float64List(256);
  var _edge = Int32List(256);
  var _size = 0;

  bool get isNotEmpty => _size > 0;
  double get leastCost => _cost[0];

  void add(double cost, int edge) {
    if (_size == _edge.length) {
      _cost = Float64List(_size * 2)..setRange(0, _size, _cost);
      _edge = Int32List(_size * 2)..setRange(0, _size, _edge);
    }
    var i = _size++;
    while (i > 0) {
      final up = (i - 1) >> 1;
      if (_cost[up] <= cost) break;
      _cost[i] = _cost[up];
      _edge[i] = _edge[up];
      i = up;
    }
    _cost[i] = cost;
    _edge[i] = edge;
  }

  int takeFirst() {
    final top = _edge[0];
    final cost = _cost[--_size], edge = _edge[_size];
    if (_size == 0) return top;
    var i = 0;
    while (true) {
      var c = 2 * i + 1;
      if (c >= _size) break;
      if (c + 1 < _size && _cost[c + 1] < _cost[c]) c++;
      if (_cost[c] >= cost) break;
      _cost[i] = _cost[c];
      _edge[i] = _edge[c];
      i = c;
    }
    _cost[i] = cost;
    _edge[i] = edge;
    return top;
  }
}
