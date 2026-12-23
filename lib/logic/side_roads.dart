import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/speed_way.dart';
import '../services/way_cells.dart';

/// A road that leaves the route and still leads on: [line] is its beginning,
/// [along] the metres on the route where it leaves.
typedef SideRoad = ({List<LatLng> line, double along});

/// Finds the roads at the next junctions that are a way round: they come back
/// to the route farther on, or lead on far enough that a new route goes there.
/// A dead end, a one-way road against its direction and a road closed for cars
/// are none. Pure calculation on the saved roads; where they are not known
/// well enough there is no line, never a guess.
class SideRoads {
  /// The length drawn of each (m).
  static const drawn = 250.0;

  /// Most of them at one junction.
  static const mostAtOne = 3;

  /// A road that leads this far away from the junction is no dead end (m).
  static const farEnough = 700.0;

  /// Out of the known roads already this far from the junction, it leads on.
  static const _leavesKnown = 300.0;

  /// A point of a road this close to the route lies on it (m).
  static const _onRoute = 3.0;

  static String _key(LatLng p) => '${(p.latitude * 1e5).round()}_${(p.longitude * 1e5).round()}';

  /// The side roads between [from] and [to] metres along the route. [cells]
  /// are the parts of the map that [ways] knows completely.
  static List<SideRoad> find({
    required List<SpeedWay> ways,
    required Set<String> cells,
    required List<LatLng> route,
    required List<double> cumulative,
    required double from,
    required double to,
  }) {
    final at = <String, LatLng>{};
    final next = <String, Set<String>>{};
    for (final w in ways) {
      if (!w.open) continue;
      for (var i = 0; i < w.points.length; i++) {
        final k = _key(w.points[i]);
        at[k] = w.points[i];
        if (i == 0) continue;
        final before = _key(w.points[i - 1]);
        if (before == k) continue;
        if (w.direction != WayDirection.backward) (next[before] ??= {}).add(k);
        if (w.direction != WayDirection.forward) (next[k] ??= {}).add(before);
      }
    }
    // The points of the roads that lie on the route ahead, with their metres.
    final piece = <LatLng>[], start = (from - 1500).clamp(0.0, double.infinity), end = to + 1500;
    double? first;
    for (var i = 0; i < route.length; i++) {
      if (cumulative[i] < start || cumulative[i] > end) continue;
      first ??= cumulative[i];
      piece.add(route[i]);
    }
    if (piece.length < 2 || first == null) return const [];
    final base = first;
    final lengths = cumulativeDistances(piece);
    final on = <String, double>{};
    final near = _box(piece);
    for (final e in at.entries) {
      if (!near(e.value)) continue;
      final p = projectOnLine(e.value, piece, lengths);
      if (p.offset <= _onRoute) on[e.key] = base + p.along;
    }
    // Only junctions the route really drives through: a bridge above it has
    // points near the line, too, but no road from one to the next.
    final driven = <String, String>{}; // point -> the one before it on the route
    for (final e in on.entries) {
      for (final n in next[e.key] ?? const <String>{}) {
        final there = on[n];
        if (there != null && there > e.value && there - e.value < 1500) driven[n] = e.key;
      }
    }
    final out = <SideRoad>[];
    final junctions = [for (final k in driven.keys) if (on[k]! >= from && on[k]! <= to) k]
      ..sort((a, b) => on[a]!.compareTo(on[b]!));
    for (final j in junctions) {
      final here = <SideRoad>[];
      final inward = bearingDegrees(at[driven[j]]!, at[j]!);
      for (final n in next[j]!.where((n) => !on.containsKey(n))) {
        if (angleBetween(inward, bearingDegrees(at[j]!, at[n]!)) > 150) continue; // back beside the route
        final way = _leadsOn(j, n, at, next, on, cells);
        if (way != null) here.add((line: _cut(way), along: on[j]!));
      }
      out.addAll(here.take(mostAtOne));
    }
    return out;
  }

  /// The shortest way from [junction] over [first] that comes back to the
  /// route farther on or leads far enough away; null if there is none.
  static List<LatLng>? _leadsOn(String junction, String first, Map<String, LatLng> at, Map<String, Set<String>> next,
      Map<String, double> on, Set<String> cells) {
    final j = at[junction]!, along = on[junction]!;
    final before = <String, String>{first: junction};
    final done = <String>{junction};
    final open = _Heap()..add(distanceMeters(j, at[first]!), first);
    while (open.isNotEmpty) {
      final (way, k) = open.takeFirst();
      if (!done.add(k)) continue;
      final p = at[k]!, away = distanceMeters(j, p);
      final back = on[k];
      final known = cells.contains(WayCells.keyOf(p.latitude, p.longitude));
      if ((back != null && back > along + 30) || away >= farEnough || (!known && away >= _leavesKnown)) {
        final line = <LatLng>[p];
        for (String? b = before[k]; b != null; b = b == junction ? null : before[b]) {
          line.add(at[b]!);
        }
        return line.reversed.toList();
      }
      for (final n in next[k] ?? const <String>{}) {
        // Back on the route behind the junction is turning round, no way round.
        if (done.contains(n) || (on[n] ?? double.infinity) <= along) continue;
        final d = way + distanceMeters(p, at[n]!);
        if (open.improves(n, d)) {
          before[n] = k;
          open.add(d, n);
        }
      }
    }
    return null;
  }

  static List<LatLng> _cut(List<LatLng> line) {
    final lengths = cumulativeDistances(line);
    if (lengths.last <= drawn) return line;
    return [
      for (var i = 0; i < line.length; i++) if (lengths[i] < drawn) line[i],
      pointAlong(line, lengths, drawn),
    ];
  }

  /// Quick test whether a point can lie on [line] at all.
  static bool Function(LatLng) _box(List<LatLng> line) {
    var s = 90.0, n = -90.0, w = 180.0, e = -180.0;
    for (final p in line) {
      if (p.latitude < s) s = p.latitude;
      if (p.latitude > n) n = p.latitude;
      if (p.longitude < w) w = p.longitude;
      if (p.longitude > e) e = p.longitude;
    }
    return (p) =>
        p.latitude > s - 1e-4 && p.latitude < n + 1e-4 && p.longitude > w - 1e-4 && p.longitude < e + 1e-4;
  }
}

/// The points still to look at, the nearest first (a binary heap).
class _Heap {
  final _items = <(double, String)>[];
  final _best = <String, double>{};

  bool get isNotEmpty => _items.isNotEmpty;

  bool improves(String k, double d) => d < (_best[k] ?? double.infinity);

  void add(double d, String k) {
    _best[k] = d;
    _items.add((d, k));
    var i = _items.length - 1;
    while (i > 0 && _items[(i - 1) >> 1].$1 > _items[i].$1) {
      _swap(i, i = (i - 1) >> 1);
    }
  }

  (double, String) takeFirst() {
    final top = _items.first, last = _items.removeLast();
    if (_items.isEmpty) return top;
    _items[0] = last;
    var i = 0;
    while (true) {
      var least = i;
      for (final c in [2 * i + 1, 2 * i + 2]) {
        if (c < _items.length && _items[c].$1 < _items[least].$1) least = c;
      }
      if (least == i) return top;
      _swap(i, i = least);
    }
  }

  void _swap(int a, int b) {
    final x = _items[a];
    _items[a] = _items[b];
    _items[b] = x;
  }
}
