import 'dart:typed_data';

import 'graph.dart';

/// What turning round counts on the way (s): any sensible way on is better.
const turningRound = 900;

/// Seconds lost when turning from [from] into [to].
int turnSeconds(Graph g, int from, int to) {
  if (g.moving && to == (from ^ 1)) return turningRound;
  if (g.out[g.head(from)].length < 2) return 0;
  final angle = g.turn(from, to).abs();
  var cost = angle > 150 ? 30 : (angle > 45 ? 6 : 0);
  // Giving way before a bigger road.
  if (g.road(to).type.kind.index < g.road(from).type.kind.index && !g.road(from).type.kind.isRamp) cost += 4;
  return cost;
}

/// Where the car can go on after every edge, and the seconds each turn takes.
/// One request searches the same roads many times: worked out once, on the
/// first search that comes by.
class Turns {
  final Graph g;
  final Int32List _begin;
  final Uint8List _many;
  var _next = Int32List(1024);
  var _seconds = Uint16List(1024);
  var _used = 0;
  Turns(this.g)
      : _begin = Int32List(g.edgeCount)..fillRange(0, g.edgeCount, -1),
        _many = Uint8List(g.edgeCount);

  /// The turns after [edge] are number [begin] to [begin] + [many] (without it).
  /// Ask for [begin] first.
  int begin(int edge) {
    final known = _begin[edge];
    if (known >= 0) return known;
    final after = g.after(edge);
    if (_used + after.length > _next.length) {
      _next = Int32List(_next.length * 2)..setRange(0, _used, _next);
      _seconds = Uint16List(_next.length)..setRange(0, _used, _seconds);
    }
    final begin = _begin[edge] = _used;
    _many[edge] = after.length;
    for (final e in after) {
      _next[_used] = e;
      _seconds[_used++] = turnSeconds(g, edge, e);
    }
    return begin;
  }

  int many(int edge) => _many[edge];
  int to(int turn) => _next[turn];
  double seconds(int turn) => _seconds[turn].toDouble();

  /// The same the other way round: which edges lead into an edge.
  late final TurnsInto into = TurnsInto._(this);
}

/// The turns into every edge, for searches that start at the goal.
class TurnsInto {
  final Int32List _begin;
  late final Int32List _from;
  late final Uint16List _seconds;
  TurnsInto._(Turns t) : _begin = Int32List(t.g.edgeCount + 1) {
    final edges = [for (final out in t.g.out) ...out];
    for (final e in edges) {
      final begin = t.begin(e);
      for (var i = begin; i < begin + t.many(e); i++) {
        _begin[t.to(i) + 1]++;
      }
    }
    for (var e = 0; e + 1 < _begin.length; e++) {
      _begin[e + 1] += _begin[e];
    }
    final at = Int32List.fromList(_begin);
    _from = Int32List(_begin.last);
    _seconds = Uint16List(_begin.last);
    for (final e in edges) {
      final begin = t.begin(e);
      for (var i = begin; i < begin + t.many(e); i++) {
        final k = at[t.to(i)]++;
        _from[k] = e;
        _seconds[k] = t._seconds[i];
      }
    }
  }

  int begin(int edge) => _begin[edge];
  int end(int edge) => _begin[edge + 1];
  int from(int turn) => _from[turn];
  double seconds(int turn) => _seconds[turn].toDouble();
}
