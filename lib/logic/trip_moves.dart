import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/own_trail.dart';

const _distance = Distance();

/// The place [meters] from [at] towards [bearing] (negative: behind).
LatLng pointAhead(LatLng at, double bearing, double meters) =>
    _distance.offset(at, meters.abs(), (meters < 0 ? bearing + 180 : bearing) % 360);

/// A stretch that begins at [to]: on its own way the part before is cut off,
/// elsewhere (further back) the way is lengthened to reach [to].
OwnTrail movedStart(OwnTrail t, LatLng to) {
  if (t.path.isEmpty) return t.copyWith(from: to);
  var best = 0;
  for (var i = 1; i < t.path.length; i++) {
    if (distanceMeters(t.path[i], to) < distanceMeters(t.path[best], to)) best = i;
  }
  final behind =
      best == 0 &&
      (t.path.length < 2 ||
          angleBetween(bearingDegrees(t.path.first, to), bearingDegrees(t.path.first, t.path[1])) > 90);
  return t.copyWith(from: to, path: [to, ...t.path.skip(behind ? 0 : best + 1)]);
}
