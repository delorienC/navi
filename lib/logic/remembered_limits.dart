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
}

/// How far a remembered start or end may lie from the route.
const rememberNear = 25.0;

/// The saved stretches that lie on this route in the direction of travel:
/// start and end both close to the route, the start before the end. A stretch
/// whose start or end is not known is left out. Newer ones come first.
List<RememberedStretch> rememberedStretches(
    List<LatLng> points, List<double> cumulative, List<OwnTrail> trails) {
  final found = <RememberedStretch>[];
  for (final t in trails.reversed) {
    final from = t.from, to = t.to;
    if (from == null || to == null) continue;
    final a = projectOnLine(from, points, cumulative);
    final b = projectOnLine(to, points, cumulative);
    if (a.offset > rememberNear || b.offset > rememberNear) continue;
    if (b.along - a.along < rememberNear) continue; // other way round or too short
    found.add(RememberedStretch(a.along, b.along, t));
  }
  return found;
}
