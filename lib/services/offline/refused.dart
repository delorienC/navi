import 'package:latlong2/latlong.dart';

import 'graph.dart';

/// How much dearer a refused road is: taken only where the way round is
/// three times as long, or where there is none (a dead end).
const refusedFactor = 3.0;

/// How much dearer the way back along the road just driven is: who took
/// another road on purpose wants to go on.
const backFactor = 10.0;

/// How much dearer a road closed to the vehicle is.
const closedFactor = 50.0;

const _near = 25.0;

/// The edges that run along one of [ways] in its direction: roads the driver
/// does not want (the way back, a stretch left on purpose).
/// Half of a link must lie on a way, or [least] metres of it.
Set<int> edgesAlong(Graph g, List<List<LatLng>> ways, {double least = double.infinity}) {
  final out = <int>{};
  if (ways.every((w) => w.length < 2)) return out;
  const cell = 50; // units of 1e-5 degrees: at least 32 m
  final at = <int, List<(double, double, double, double)>>{};
  for (final way in ways) {
    for (var i = 0; i + 1 < way.length; i++) {
      final ay = way[i].latitude * 1e5, ax = way[i].longitude * 1e5;
      final by = way[i + 1].latitude * 1e5, bx = way[i + 1].longitude * 1e5;
      final s = (ay, ax, by, bx);
      final steps = ((by - ay).abs() > (bx - ax).abs() ? (by - ay).abs() : (bx - ax).abs()) ~/ cell + 1;
      int? last;
      for (var k = 0; k <= steps; k++) {
        final key = ((ay + (by - ay) * k / steps) ~/ cell) * 1000000 + (ax + (bx - ax) * k / steps) ~/ cell;
        if (key != last) (at[key] ??= []).add(s);
        last = key;
      }
    }
  }
  bool on(double y, double x, double dy, double dx) {
    for (var cy = y ~/ cell - 1; cy <= y ~/ cell + 1; cy++) {
      for (var cx = x ~/ cell - 1; cx <= x ~/ cell + 1; cx++) {
        for (final s in at[cy * 1000000 + cx] ?? const <(double, double, double, double)>[]) {
          final ay = (s.$1 - y) * unitMetres, ax = (s.$2 - x) * g.lonMetres;
          final by = (s.$3 - s.$1) * unitMetres, bx = (s.$4 - s.$2) * g.lonMetres;
          if (by * dy + bx * dx <= 0) continue;
          final len2 = by * by + bx * bx;
          final t = len2 == 0 ? 0.0 : (-(ay * by + ax * bx) / len2).clamp(0.0, 1.0);
          final py = ay + t * by, px = ax + t * bx;
          if (py * py + px * px <= _near * _near) return true;
        }
      }
    }
    return false;
  }

  for (final edges in g.out) {
    for (final e in edges) {
      final r = g.road(e), p = g.points(e).toList();
      var beside = 0.0;
      for (var i = 0; i + 1 < p.length; i++) {
        final a = p[i], b = p[i + 1];
        final length = g.metres(r.lat[a], r.lon[a], r.lat[b], r.lon[b]);
        final parts = length ~/ 40 + 1;
        final dy = (r.lat[b] - r.lat[a]) * unitMetres, dx = (r.lon[b] - r.lon[a]) * g.lonMetres;
        for (var k = 0; k < parts; k++) {
          final f = (k + 0.5) / parts;
          if (on(r.lat[a] + (r.lat[b] - r.lat[a]) * f, r.lon[a] + (r.lon[b] - r.lon[a]) * f, dy, dx)) {
            beside += length / parts;
          }
        }
      }
      if (beside > g.length(e) / 2 || beside >= least) out.add(e);
    }
  }
  return out;
}
