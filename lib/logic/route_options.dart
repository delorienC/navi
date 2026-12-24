import '../models.dart';
import '../route_wish.dart';
import '../services/geo_math.dart';
import '../services/osm_points.dart';

/// Names the routes of a server, which only knows the fastest: that one, and
/// the shortest if it is another. The others stay without a name.
List<RouteResult> nameRoutes(List<RouteResult> routes) {
  if (routes.isEmpty) return routes;
  var short = 0;
  for (var i = 1; i < routes.length; i++) {
    if (routes[i].distance < routes[short].distance * 0.99) short = i;
  }
  return [
    for (final (i, r) in routes.indexed)
      r.copyWith(wishes: {if (i == 0) RouteWish.fastest, if (i == short) RouteWish.shortest}),
  ];
}

/// The routes to choose from: [first], the fastest of the server, stays as it is
/// and comes first; [wished] are the phone's, one for each wish. Equal ways
/// become one route with several names. The phone's times are brought to the
/// server's scale, so no route looks faster than the fastest.
List<RouteResult> mergeOptions(RouteResult first, List<RouteResult> wished) {
  RouteResult? of(RouteWish w) => wished.where((r) => r.wishes.contains(w)).firstOrNull;
  final fastest = of(RouteWish.fastest);
  if (fastest == null) return nameRoutes([first]);
  final scale = fastest.duration <= 0 ? 1.0 : (first.duration / fastest.duration).clamp(0.6, 1.6);
  final out = [first.copyWith(wishes: {RouteWish.fastest}, lights: sameWay(first, fastest) ? fastest.lights : lightsAlong(first, OsmPoints.instance))];
  for (final w in RouteWish.plain) {
    final r = of(w);
    if (w == RouteWish.fastest || r == null) continue;
    // The server may know a shorter way than the phone.
    var same = w == RouteWish.shortest && r.distance >= first.distance * 0.99
        ? 0
        : out.indexWhere((o) => sameWay(o, r));
    if (same >= 0) {
      out[same] = out[same].copyWith(wishes: {...out[same].wishes, w}, lights: out[same].lights ?? _lightsIf(out[same], r));
    } else {
      out.add(_scaled(r, scale).copyWith(offline: first.offline));
    }
  }
  return out;
}

/// [routes] with the phone's scenic route behind them, its time brought to the
/// scale of the server as well; null if it is just the fastest. If it is also
/// the shortest or the economical one it still has its own card, which tells
/// what comes on the way. [fastest]: the phone's fastest route.
List<RouteResult>? withScenic(List<RouteResult> routes, RouteResult scenic, RouteResult? fastest) {
  final first = routes.first;
  if (sameWay(first, scenic)) return null;
  final scale = fastest == null || fastest.duration <= 0 ? 1.0 : (first.duration / fastest.duration).clamp(0.6, 1.6);
  return [...routes, _scaled(scenic, scale).copyWith(offline: first.offline)];
}

int? _lightsIf(RouteResult a, RouteResult b) => sameWay(a, b) ? b.lights : null;

RouteResult _scaled(RouteResult r, double by) => by == 1
    ? r
    : r.copyWith(duration: r.duration * by, steps: [
        for (final s in r.steps)
          RouteStep(
              maneuver: s.maneuver,
              name: s.name,
              ref: s.ref,
              destinations: s.destinations,
              distance: s.distance,
              duration: s.duration * by,
              alongRoute: s.alongRoute)
      ]);

/// True if both routes are the same way but for a few metres.
bool sameWay(RouteResult a, RouteResult b) =>
    (a.distance - b.distance).abs() <= 100 + a.distance * 0.02 && _covers(a, b) && _covers(b, a);

/// Whether at least 97 of 100 places on [b] lie on [a].
bool _covers(RouteResult a, RouteResult b) {
  const places = 100;
  var on = 0, from = 0;
  for (var i = 0; i <= places; i++) {
    final p = pointAlong(b.points, b.cumulative, b.lineLength * i / places);
    // Both run in the same direction, so the search goes on from the last hit.
    var hit = projectOnLine(p, a.points, a.cumulative, fromSegment: from, toSegment: from + 400);
    if (hit.offset > 40) hit = projectOnLine(p, a.points, a.cumulative);
    if (hit.offset > 40) continue;
    from = hit.segment;
    on++;
  }
  return on >= places * 0.97;
}

/// The traffic lights on [r], for a route the server made; null if the places
/// of the lights are not known. Lights of one junction count once.
int? lightsAlong(RouteResult r, OsmPoints points) {
  if (!points.ready) return null;
  const part = 2000.0, room = 0.0004;
  final found = <double>[];
  var from = 0;
  while (from < r.points.length - 1) {
    var to = from + 1;
    while (to < r.points.length - 1 && r.cumulative[to] - r.cumulative[from] < part) {
      to++;
    }
    final lat = [for (var i = from; i <= to; i++) r.points[i].latitude]..sort();
    final lon = [for (var i = from; i <= to; i++) r.points[i].longitude]..sort();
    for (final p in points.around(
        south: lat.first - room, north: lat.last + room, west: lon.first - room, east: lon.last + room)) {
      if (p.kind != OsmPointKind.light) continue;
      final on = projectOnLine(p.at, r.points, r.cumulative, fromSegment: from, toSegment: to - 1);
      if (on.offset < 8) found.add(on.along);
    }
    from = to;
  }
  found.sort();
  var count = 0;
  double? last;
  for (final m in found) {
    if (last == null || m - last >= 80) count++;
    last = m;
  }
  return count;
}
