import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/own_trail.dart';

/// A stretch of the route on which the driver set an own limit on an earlier
/// drive, from [start] to [end] metres along the route.
class RememberedStretch {
  final double start;
  final double end;
  final OwnTrail trail;

  const RememberedStretch(this.start, this.end, this.trail);

  bool contains(double along) => along >= start && along <= end;

  /// True if the limit holds at [t]: always, or inside its hours.
  bool holdsAt(DateTime t) => trail.window?.contains(t) ?? true;
}

/// How far a remembered start or end may lie from the route.
const rememberNear = 25.0;

/// The saved stretches that lie on this route in the direction of travel.
/// The start must be close to the route. A stretch with a recorded path lasts
/// as far as the route follows that path (but not past its end); one without
/// needs its end close to the route too. A stretch whose start is not known,
/// or that is shorter than [rememberNear] on this route, is left out. Newer
/// ones come first.
List<RememberedStretch> rememberedStretches(
    List<LatLng> points, List<double> cumulative, List<OwnTrail> trails) {
  final found = <RememberedStretch>[];
  for (final t in trails.reversed) {
    final from = t.from;
    if (from == null) continue;
    final a = projectOnLine(from, points, cumulative);
    if (a.offset > rememberNear) continue;
    final end = t.path.isEmpty
        ? _endByPoint(t.to, points, cumulative)
        : _endByPath(a.along, t, points, cumulative);
    if (end == null || end - a.along < rememberNear) continue; // other way round or too short
    if (t.exit && !_takesExit(t, points, cumulative)) continue;
    final length = t.length;
    found.add(RememberedStretch(a.along, length == null ? end : a.along + length, t));
  }
  return found;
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
double? _endByPath(
    double start, OwnTrail t, List<LatLng> points, List<double> cumulative) {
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
