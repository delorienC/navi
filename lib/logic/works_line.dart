import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import 'detour.dart';
import 'road_report.dart';
import 'works_stretch.dart' show lineLength;

/// Where the roadworks [w] lie on [route], in metres; null if they do not, or if the
/// route comes from the other side. [end] is their end.
({double from, double to})? _onRoute(RoadReport w, LatLng end, RouteResult route) {
  final a = projectOnLine(w.position, route.points, route.cumulative);
  final b = projectOnLine(end, route.points, route.cumulative);
  if (a.offset > detourClearance || b.offset > detourClearance || b.along <= a.along) return null;
  return (from: a.along, to: b.along);
}

/// The line to draw for roadworks: from the mark to their end; on [route] along it, else
/// the way that was driven. While their end is not known it goes as far as the car has
/// driven, which is [driven]. Without any of it nothing: a straight line would cut across
/// the map, the sign at the mark is enough.
List<LatLng> roadworksLine(RoadReport w, RouteResult? route, {List<LatLng> driven = const []}) {
  final way = w.way.isEmpty && w.open ? driven : w.way;
  final end = way.lastOrNull ?? w.end;
  final on = end == null || route == null ? null : _onRoute(w, end, route);
  return on == null ? way : routeSlice(route!, on.from, on.to);
}

/// The rest of the roadworks [w] for a [route] that begins in them, else null.
({double from, double to})? _within(RoadReport w, RouteResult route) {
  final lengths = cumulativeDistances(w.way), start = projectOnLine(route.points.first, w.way, lengths);
  final end = projectOnLine(w.way.last, route.points, route.cumulative), rest = lengths.last - start.along;
  if (start.offset > detourClearance || end.offset > detourClearance || end.along > rest * 1.2 + 100) return null;
  return (from: 0, to: end.along);
}

/// How much longer (seconds) [route] takes because of [works]: of those that were driven
/// from their mark to their end, with a limit. For a route that knows nothing of them.
double worksDelay(Iterable<RoadReport> works, RouteResult route) {
  var delay = 0.0;
  for (final w in works) {
    final kmh = w.kmh;
    if (w.kind != ReportKind.roadworks || kmh == null || kmh <= 0 || w.way.isEmpty) continue;
    final on = _onRoute(w, w.way.last, route) ?? _within(w, route);
    // The route leaves the road and comes back to it: another way.
    if (on == null || on.to - on.from > lineLength(w.way) * 1.2 + 100) continue;
    final slow = _pace(kmh);
    for (final (:from, :to, :pace) in _paces(route)) {
      final metres = (to < on.to ? to : on.to) - (from > on.from ? from : on.from);
      if (metres > 0 && pace > slow) delay += metres / slow - metres / pace;
    }
  }
  return delay;
}

/// Nobody drives all the way exactly at the limit: as the routes of the phone count it.
double _pace(int kmh) => kmh * 0.9 / 3.6;

/// The parts of [route] with the metres per second it counts with there.
Iterable<({double from, double to, double pace})> _paces(RouteResult route) sync* {
  if (route.steps.isEmpty) {
    if (route.duration > 0) yield (from: 0, to: route.lineLength, pace: route.lineLength / route.duration);
    return;
  }
  for (final s in route.steps) {
    if (s.duration <= 0 || s.distance <= 0) continue;
    yield (from: s.alongRoute, to: s.alongRoute + s.distance, pace: s.distance / s.duration);
  }
}
