import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/own_trail.dart';
import 'limit_turn.dart';

/// A stretch of the route on which the driver set an own limit on an earlier
/// drive, from [start] to [end] metres along the route.
class RememberedStretch {
  final double start;
  final double end;
  final OwnTrail trail;

  /// Up to here the route follows the way driven then: a turn before it was
  /// part of that drive and does not end the limit.
  final double followed;

  const RememberedStretch(this.start, this.end, this.trail, {double? followed}) : followed = followed ?? end;

  bool contains(double along) => along >= start && along <= end;

  /// True if the limit holds at [t]: always, or inside its hours.
  bool holdsAt(DateTime t) => trail.window?.contains(t) ?? true;
}

/// How far a remembered start or end may lie from the route.
const rememberNear = 25.0;

/// A limit that a turn ended within this way (m) was said for the turn ahead.
const beforeTurn = 80.0;

/// True if [t] was over so soon that it was not a limit of the road it began
/// on: said just before an exit or a turn, which then ended it. If another
/// limit took its place there ([all]), or if the drive was over, it was one.
bool saidForTurn(OwnTrail t, Iterable<OwnTrail> all) {
  final from = t.from, to = t.to;
  if (from == null || to == null || t.length != null || t.exit || t.turned == false) return false;
  // The way recorded runs on a little past the turn at [to].
  final line = [from, ...t.path], end = line.length < 2 ? null : projectOnLine(to, line, cumulativeDistances(line));
  final driven = end == null ? distanceMeters(from, to) : end.along + end.offset;
  if (driven >= beforeTurn) return false;
  // Saved before it was noted what ended it: only the way driven can tell.
  if (t.turned == null && driven >= rememberNear && !_ledAway(line, end?.along ?? 0)) return false;
  return !all.any(
    (o) =>
        !identical(o, t) &&
        o.from != null &&
        distanceMeters(o.from!, to) <= 30 &&
        o.startedAt.difference(t.endedAt).abs() < const Duration(minutes: 2),
  );
}

/// True if the way driven shows a turn: it goes on past the end of the limit
/// at [end] metres, where the turn was, or it bends off.
bool _ledAway(List<LatLng> line, double end) {
  final way = [line.first];
  for (final p in line.skip(1)) {
    if (distanceMeters(way.last, p) >= 3) way.add(p); // closer ones have no direction
  }
  if (way.length < 2) return false;
  if (cumulativeDistances(way).last > end + 5) return true;
  return angleBetween(bearingDegrees(way[0], way[1]), bearingDegrees(way[way.length - 2], way.last)) > 40;
}

/// True if the route leaves the road at [at].
bool _turnsAt(LatLng at, List<RouteStep> steps) =>
    steps.any((s) => endsLimit(s.maneuver) && distanceMeters(s.maneuver.location, at) <= 30);

/// The saved stretches that lie on this route in the direction of travel.
/// The start must be close to the route. A stretch with a recorded path lasts
/// as far as the route follows that path (but not past its end); one without
/// needs its end close to the route too. A stretch whose start is not known,
/// or that is shorter than [rememberNear] on this route, is left out. Newer
/// ones come first. One said for a turn ([saidForTurn]) counts only if the
/// route ([steps]) turns off there too.
List<RememberedStretch> rememberedStretches(
  List<LatLng> points,
  List<double> cumulative,
  List<OwnTrail> trails, {
  List<RouteStep> steps = const [],
}) {
  final found = <RememberedStretch>[];
  for (final t in trails.reversed) {
    final from = t.from;
    if (from == null || (saidForTurn(t, trails) && !_turnsAt(t.to!, steps))) continue;
    final a = projectOnLine(from, points, cumulative);
    if (a.offset > rememberNear) continue;
    final end = t.path.isEmpty ? _endByPoint(t.to, points, cumulative) : _endByPath(a.along, t, points, cumulative);
    if (end == null || end - a.along < rememberNear) continue; // other way round or too short
    if (t.exit && !_takesExit(t, points, cumulative)) continue;
    final length = t.length;
    found.add(RememberedStretch(a.along, length == null ? end : a.along + length, t, followed: end));
  }
  return found;
}

/// The rest of the stretch [t], in force while a new route begins on it: up to
/// where the route follows the way driven then. Null if the route begins off it.
RememberedStretch? restOfStretch(OwnTrail t, List<LatLng> points, List<double> cumulative) {
  final line = [?t.from, ...t.path];
  if (line.length < 2 || points.isEmpty) return null;
  final lengths = cumulativeDistances(line), here = projectOnLine(points.first, line, lengths);
  if (here.offset > rememberNear) return null;
  final ahead = [
    for (var i = 0; i < line.length; i++)
      if (lengths[i] > here.along) line[i],
  ];
  final end = _endByPath(0, t.copyWith(path: ahead), points, cumulative);
  if (end == null || end <= 0) return null;
  return RememberedStretch(0, t.length == null ? end : double.infinity, t, followed: end); // a length is counted
}

/// True if the route follows the way driven down the exit, not only its
/// beginning beside the road.
bool _takesExit(OwnTrail t, List<LatLng> points, List<double> cumulative) {
  var driven = 0.0;
  for (var i = 1; i < t.path.length && driven < 400; i++) {
    driven += distanceMeters(t.path[i - 1], t.path[i]);
    if (projectOnLine(t.path[i], points, cumulative).offset > rememberNear) return false;
  }
  return true;
}

double? _endByPoint(LatLng? to, List<LatLng> points, List<double> cumulative) {
  if (to == null) return null;
  final b = projectOnLine(to, points, cumulative);
  return b.offset > rememberNear ? null : b.along;
}

/// Follows the driven path along the route while it stays close and moves
/// forward; the stretch ends where the route leaves it.
double? _endByPath(double start, OwnTrail t, List<LatLng> points, List<double> cumulative) {
  var end = start;
  for (final p in t.path) {
    final q = projectOnLine(p, points, cumulative);
    if (q.offset > rememberNear || q.along < end - rememberNear) break;
    if (q.along > end) end = q.along;
  }
  final to = t.to;
  if (to != null) {
    final b = projectOnLine(to, points, cumulative);
    if (b.offset <= rememberNear && b.along < end) end = b.along;
  }
  return end;
}
