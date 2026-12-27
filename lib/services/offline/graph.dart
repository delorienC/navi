import 'dart:math' as math;
import 'dart:typed_data';

import 'roads.dart';
import 'shared_points.dart';
import 'turns.dart';

/// Metres per 1e-5 degrees of latitude.
const unitMetres = 1.11195;

/// The roads cut at their junctions. A *link* is the piece of a road between
/// two junctions; an *edge* is a link driven in one direction (link * 2, plus
/// 1 against the direction of the road).
class Graph {
  final RoadSet set;

  /// Width of a unit of longitude in metres (one value for the whole region).
  final double lonMetres;
  Graph(this.set, double latitude) : lonMetres = unitMetres * math.cos(latitude * math.pi / 180);

  late final List<int> _nodeKeys;
  // Plain numbers side by side: what a search asks for again and again.
  late final Int32List _linkRoad, _linkFrom, _linkTo, _linkA, _linkB;
  late final Float64List _length, _pace;

  /// Edges that leave a node.
  late final List<List<int>> out;

  int get edgeCount => _linkRoad.length * 2;
  Road road(int edge) => set.roads[_linkRoad[edge >> 1]];
  int tail(int edge) => edge.isEven ? _linkA[edge >> 1] : _linkB[edge >> 1];
  int head(int edge) => edge.isEven ? _linkB[edge >> 1] : _linkA[edge >> 1];

  /// Edges that lead to [node]. Looked for one by one, only for a few places.
  Iterable<int> into(int node) sync* {
    for (var i = 0; i < _linkRoad.length; i++) {
      final type = set.roads[_linkRoad[i]].type;
      if (_linkB[i] == node && type.forward) yield i * 2;
      if (_linkA[i] == node && type.backward) yield i * 2 + 1;
    }
  }

  double length(int edge) => _length[edge >> 1];
  double time(int edge) => length(edge) / pace(edge);

  /// Metres per second on [edge]; [paces] holds those that differ from the map.
  double pace(int edge) => (paces.isEmpty ? null : paces[edge]) ?? _pace[edge >> 1];
  final paces = <int, double>{};

  /// Edges the driver does not want.
  Set<int> refused = const {};

  /// The way driven, the other way round.
  Set<int> back = const {};

  /// The car is on its way: turning round costs [turningRound].
  bool get moving => _moving;
  bool _moving = false;
  set moving(bool on) {
    _moving = on;
    _turns = null;
  }

  /// Closed to the vehicle: taken only where nothing else leads there.
  Set<int> closed = const {};
  Uint8List lights = Uint8List(0);
  int lightsOn(int edge) => lights.isEmpty ? 0 : lights[edge >> 1];
  final _bends = <int, double>{};

  /// How many degrees the road of [edge] winds in all.
  double bend(int edge) => _bends[edge >> 1] ??= _bend(edge);

  double _bend(int edge) {
    final r = road(edge), end = _linkTo[edge >> 1];
    double? before;
    var sum = 0.0;
    for (var i = _linkFrom[edge >> 1]; i < end; i++) {
      final y = (r.lat[i + 1] - r.lat[i]) * unitMetres, x = (r.lon[i + 1] - r.lon[i]) * lonMetres;
      final course = math.atan2(x, y) * 180 / math.pi;
      if (before != null) sum += ((course - before + 540) % 360 - 180).abs();
      before = course;
    }
    return sum;
  }

  int keyOfNode(int node) => _nodeKeys[node];
  late final _lat = Int32List.fromList([for (final k in _nodeKeys) k ~/ 100000000]);
  late final _lon = Int32List.fromList([for (final k in _nodeKeys) k % 100000000]);
  int latOf(int node) => _lat[node];
  int lonOf(int node) => _lon[node];

  Turns? _turns;
  Turns get turns => _turns ??= Turns(this);
  bool isClosed(int node) => set.closed.contains(_nodeKeys[node]);

  /// Indices of the points of [edge] in its road, in driving order.
  Iterable<int> points(int edge) sync* {
    final a = _linkFrom[edge >> 1], b = _linkTo[edge >> 1];
    if (edge.isEven) {
      for (var i = a; i <= b; i++) {
        yield i;
      }
    } else {
      for (var i = b; i >= a; i--) {
        yield i;
      }
    }
  }

  /// Places on [edge], in 1e-5 degrees, no more than [step] metres apart:
  /// long straight roads have points at their ends only.
  List<(int, int)> places(int edge, double step) {
    final r = road(edge), a = _linkFrom[edge >> 1], b = _linkTo[edge >> 1];
    final up = edge.isEven, by = up ? 1 : -1, end = up ? b : a;
    var h = up ? a : b;
    final out = [(r.lat[h], r.lon[h])];
    while (h != end) {
      final i = h + by;
      final n = (metres(r.lat[h], r.lon[h], r.lat[i], r.lon[i]) / step).ceil();
      for (var k = 1; k < n; k++) {
        out.add((r.lat[h] + (r.lat[i] - r.lat[h]) * k ~/ n, r.lon[h] + (r.lon[i] - r.lon[h]) * k ~/ n));
      }
      out.add((r.lat[i], r.lon[i]));
      h = i;
    }
    return out;
  }

  double metres(int lat1, int lon1, int lat2, int lon2) {
    final y = (lat2 - lat1) * unitMetres, x = (lon2 - lon1) * lonMetres;
    return math.sqrt(y * y + x * x);
  }

  /// Makes a point on the road segment nearest to the place and returns its
  /// key; null if no road is within [reach] metres. [heading] is the driving
  /// direction of the car, [penalty] metres added for a kind of road.
  int? snap(
    int lat,
    int lon, {
    double? heading,
    double Function(RoadKind)? penalty,
    double reach = 1000,
    Set<Road> without = const {},
  }) {
    Road? best;
    var at = 0, bestScore = double.infinity, bestY = 0, bestX = 0;
    final dLat = (reach / unitMetres).ceil(), dLon = (reach / lonMetres).ceil();
    for (final r in set.roads) {
      if (without.contains(r)) continue;
      final extra = penalty?.call(r.type.kind) ?? 0;
      for (var i = 0; i + 1 < r.length; i++) {
        final ay = r.lat[i] - lat, by = r.lat[i + 1] - lat;
        final ax = r.lon[i] - lon, bx = r.lon[i + 1] - lon;
        if ((ay > dLat && by > dLat) || (ay < -dLat && by < -dLat)) continue;
        if ((ax > dLon && bx > dLon) || (ax < -dLon && bx < -dLon)) continue;
        final py = ay * unitMetres, px = ax * lonMetres;
        final dy = (by - ay) * unitMetres, dx = (bx - ax) * lonMetres;
        final len2 = dy * dy + dx * dx;
        final t = len2 == 0 ? 0.0 : (-(px * dx + py * dy) / len2).clamp(0.0, 1.0);
        final y = py + t * dy, x = px + t * dx;
        final d = math.sqrt(y * y + x * x);
        if (d > reach) continue;
        var score = d + extra;
        if (heading != null) {
          final along = math.atan2(dx, dy) * 180 / math.pi;
          var gap = ((heading - along) % 360).abs();
          if (gap > 180) gap = 360 - gap;
          if (!r.type.forward) gap = 180 - gap;
          if (r.type.forward && r.type.backward) gap = math.min(gap, 180 - gap);
          if (gap > 60) score += 40; // a crossing road or the other carriageway
        }
        if (score < bestScore) {
          bestScore = score;
          best = r;
          at = i;
          bestY = lat + (y / unitMetres).round();
          bestX = lon + (x / lonMetres).round();
        }
      }
    }
    final r = best;
    if (r == null) return null;
    for (final i in [at, at + 1]) {
      if (metres(bestY, bestX, r.lat[i], r.lon[i]) < 3) return pointKey(r.lat[i], r.lon[i]);
    }
    r.lat = Int32List.fromList([...r.lat.take(at + 1), bestY, ...r.lat.skip(at + 1)]);
    r.lon = Int32List.fromList([...r.lon.take(at + 1), bestX, ...r.lon.skip(at + 1)]);
    return pointKey(bestY, bestX);
  }

  /// Cuts the roads where they meet, at their ends and at [stops]. Returns the
  /// node of every stop.
  List<int> build(List<int> stops) {
    final shared = SharedPoints(set.roads, {...stops, ...set.closed, ...set.rules.keys});
    _nodeKeys = shared.keys;
    final linkRoad = <int>[], linkFrom = <int>[], linkTo = <int>[], linkA = <int>[], linkB = <int>[];
    final lengths = <double>[];
    out = List.generate(_nodeKeys.length, (_) => <int>[]);
    for (var w = 0; w < set.roads.length; w++) {
      final r = set.roads[w];
      var from = 0, length = 0.0;
      for (var i = 1; i < r.length; i++) {
        length += metres(r.lat[i - 1], r.lon[i - 1], r.lat[i], r.lon[i]);
        final b = shared.nodeAt(pointKey(r.lat[i], r.lon[i]));
        if (b < 0) continue;
        final a = shared.nodeAt(pointKey(r.lat[from], r.lon[from]));
        final edge = linkRoad.length * 2;
        linkRoad.add(w);
        linkFrom.add(from);
        linkTo.add(i);
        linkA.add(a);
        linkB.add(b);
        lengths.add(length);
        if (r.type.forward) out[a].add(edge);
        if (r.type.backward) out[b].add(edge + 1);
        from = i;
        length = 0;
      }
    }
    _linkRoad = Int32List.fromList(linkRoad);
    _linkFrom = Int32List.fromList(linkFrom);
    _linkTo = Int32List.fromList(linkTo);
    _linkA = Int32List.fromList(linkA);
    _linkB = Int32List.fromList(linkB);
    _length = Float64List.fromList(lengths);
    _pace = Float64List.fromList([for (final w in linkRoad) set.roads[w].type.pace]);
    return [for (final s in stops) shared.nodeAt(s)];
  }

  /// The edges a car may take after [edge]: no turning round except in a dead
  /// end, no closed point, the turn rules of the junction.
  List<int> after(int edge) {
    final at = head(edge);
    if (isClosed(at)) return const [];
    var next = [
      for (final e in out[at])
        if (e != (edge ^ 1)) e,
    ];
    if (next.isEmpty) return out[at];
    final rules = set.rules[_nodeKeys[at]];
    if (rules == null) return next;
    final from = road(edge).id;
    final only = {
      for (final r in rules)
        if (r.only && r.from == from) r.to,
    };
    if (only.isNotEmpty && next.any((e) => only.contains(road(e).id))) {
      next = [
        for (final e in next)
          if (only.contains(road(e).id)) e,
      ];
    }
    final no = {
      for (final r in rules)
        if (!r.only && r.from == from && r.to != from) r.to,
    };
    return no.isEmpty
        ? next
        : [
            for (final e in next)
              if (!no.contains(road(e).id)) e,
          ];
  }

  /// Takes out of the roads every link that passes within [metres] of one of
  /// the places [at] (lat, lon in 1e-5 degrees): closed for this calculation.
  void block(List<(int, int)> at, double metres) {
    if (at.isEmpty) return;
    bool near(int edge) {
      final r = road(edge), p = points(edge).toList();
      for (final (lat, lon) in at) {
        for (var i = 0; i + 1 < p.length; i++) {
          final ay = (r.lat[p[i]] - lat) * unitMetres, ax = (r.lon[p[i]] - lon) * lonMetres;
          final by = (r.lat[p[i + 1]] - lat) * unitMetres, bx = (r.lon[p[i + 1]] - lon) * lonMetres;
          final dy = by - ay, dx = bx - ax, len2 = dy * dy + dx * dx;
          final t = len2 == 0 ? 0.0 : (-(ay * dy + ax * dx) / len2).clamp(0.0, 1.0);
          final y = ay + t * dy, x = ax + t * dx;
          if (y * y + x * x < metres * metres) return true;
        }
      }
      return false;
    }

    for (final edges in out) {
      edges.removeWhere(near);
    }
    _turns = null;
  }

  /// Direction of travel (degrees, 0 = north) over the first or last
  /// [span] metres of [edge].
  double bearing(int edge, {bool atEnd = false, double span = 25}) {
    final r = road(edge), first = _linkFrom[edge >> 1], last = _linkTo[edge >> 1];
    // From the end asked for along the road, up or down its points.
    final up = edge.isEven != atEnd, begin = up ? first : last, end = up ? last : first, step = up ? 1 : -1;
    var i = begin + step;
    var gone = 0.0;
    while (i != end) {
      gone += metres(r.lat[i - step], r.lon[i - step], r.lat[i], r.lon[i]);
      if (gone >= span) break;
      i += step;
    }
    final a = atEnd ? i : begin, b = atEnd ? begin : i;
    final y = (r.lat[b] - r.lat[a]) * unitMetres, x = (r.lon[b] - r.lon[a]) * lonMetres;
    return (math.atan2(x, y) * 180 / math.pi + 360) % 360;
  }

  /// How far the car turns from [from] to [to]: right positive, left negative.
  double turn(int from, int to) => (bearing(to) - bearing(from, atEnd: true) + 540) % 360 - 180;
}
