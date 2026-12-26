import 'dart:typed_data';

import 'graph.dart';
import 'refused.dart';
import 'route_cost.dart';

/// Seconds lost when turning from [from] into [to].
double turnCost(Graph g, int from, int to) {
  if (g.out[g.head(from)].length < 2) return 0;
  var cost = 0.0;
  final angle = g.turn(from, to).abs();
  if (angle > 150) {
    cost += 30;
  } else if (angle > 45) {
    cost += 6;
  }
  // Giving way before a bigger road.
  if (g.road(to).type.kind.index < g.road(from).type.kind.index && !g.road(from).type.kind.isRamp) cost += 4;
  return cost;
}

/// The cheapest way (A*; by [cost], else the fastest) that starts with one of [first] and ends at [goal], as
/// edges; null if there is none.
List<int>? search(Graph g, Iterable<int> first, int goal, {RouteCost? cost}) {
  final by = cost ?? FastestCost(g);
  final floor = by.floor;
  double edge(int e) => g.closed.contains(e)
      ? by.edge(e) * closedFactor
      : g.refused.contains(e) ? by.edge(e) * refusedFactor : by.edge(e);
  final best = Float64List(g.edgeCount)..fillRange(0, g.edgeCount, double.infinity);
  final parent = Int32List(g.edgeCount)..fillRange(0, g.edgeCount, -1);
  final done = Uint8List(g.edgeCount);
  final open = EdgeHeap();
  final goalKey = g.keyOfNode(goal);
  final goalLat = goalKey ~/ 100000000, goalLon = goalKey % 100000000;

  void push(int edge, double cost, int from) {
    if (cost >= best[edge]) return;
    best[edge] = cost;
    parent[edge] = from;
    final k = g.keyOfNode(g.head(edge));
    open.add(cost + g.metres(k ~/ 100000000, k % 100000000, goalLat, goalLon) * floor, edge);
  }

  for (final e in first) {
    push(e, edge(e), -1);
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
    for (final n in g.after(e)) {
      if (done[n] == 0) push(n, best[e] + edge(n) + by.turn(e, n), e);
    }
  }
  return null;
}

/// The edges still to look at, the cheapest first (a binary heap).
class EdgeHeap {
  final _cost = <double>[];
  final _edge = <int>[];

  bool get isNotEmpty => _edge.isNotEmpty;

  void add(double cost, int edge) {
    var i = _edge.length;
    _cost.add(cost);
    _edge.add(edge);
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
    final top = _edge.first;
    final cost = _cost.removeLast(), edge = _edge.removeLast();
    if (_edge.isEmpty) return top;
    var i = 0;
    while (true) {
      var c = 2 * i + 1;
      if (c >= _edge.length) break;
      if (c + 1 < _edge.length && _cost[c + 1] < _cost[c]) c++;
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
