import '../own_trail.dart';
import 'graph.dart';
import 'roads.dart';

/// How far a road may lie from the way driven and still be the same (m).
const _near = 20.0;

/// Counts the driving time of roads with the limits the driver set earlier:
/// the part of a link that runs along such a stretch, in the same direction and
/// inside its hours at [now].
void applyOwnLimits(Graph g, List<OwnTrail> trails, DateTime now) {
  // Newer stretches come later and win.
  for (final t in trails) {
    if (t.kmh <= 0 || t.path.length < 2 || !(t.window?.contains(now) ?? true)) continue;
    final path = [for (final p in t.path) (p.latitude * 1e5, p.longitude * 1e5)];
    var south = path.first.$1, north = south, west = path.first.$2, east = west;
    for (final (y, x) in path) {
      if (y < south) south = y;
      if (y > north) north = y;
      if (x < west) west = x;
      if (x > east) east = x;
    }
    // Is the point beside the way, and does the way there head along (dy, dx)?
    bool on(double y, double x, double dy, double dx) {
      for (var i = 0; i + 1 < path.length; i++) {
        final ay = (path[i].$1 - y) * unitMetres, ax = (path[i].$2 - x) * g.lonMetres;
        final by = (path[i + 1].$1 - path[i].$1) * unitMetres, bx = (path[i + 1].$2 - path[i].$2) * g.lonMetres;
        if (by * dy + bx * dx <= 0) continue;
        final len2 = by * by + bx * bx;
        final s = len2 == 0 ? 0.0 : (-(ay * by + ax * bx) / len2).clamp(0.0, 1.0);
        final py = ay + s * by, px = ax + s * bx;
        if (py * py + px * px <= _near * _near) return true;
      }
      return false;
    }

    for (var e = 0; e < g.edgeCount; e++) {
      final r = g.road(e);
      final k = g.keyOfNode(g.tail(e));
      final y = k ~/ 100000000, x = k % 100000000;
      // Quick skip of links that start far from the stretch.
      if (y < south - 2000 || y > north + 2000 || x < west - 3000 || x > east + 3000) continue;
      final points = g.points(e).toList();
      var beside = 0.0;
      for (var i = 0; i + 1 < points.length; i++) {
        final a = points[i], b = points[i + 1];
        final dy = (r.lat[b] - r.lat[a]) * unitMetres, dx = (r.lon[b] - r.lon[a]) * g.lonMetres;
        if (on((r.lat[a] + r.lat[b]) / 2, (r.lon[a] + r.lon[b]) / 2, dy, dx)) {
          beside += g.metres(r.lat[a], r.lon[a], r.lat[b], r.lon[b]);
        }
      }
      if (beside == 0) continue;
      // A long link may run along the stretch only in part.
      final length = g.length(e);
      final time = beside / RoadType.paceFor(r.type.kind, t.kmh) + (length - beside) / g.pace(e);
      g.paces[e] = length / time;
    }
  }
}
