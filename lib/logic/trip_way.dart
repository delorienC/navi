import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'trip_item.dart';
import 'trip_moves.dart';
import 'trip_track.dart';

/// The way the car drove past [item], to draw it; for an older entry a straight line in
/// its direction. Empty if nothing is known.
List<LatLng> drivenWay(TripItem item) {
  final e = item.entry, bearing = e.bearing;
  if (e.way.length > 1) return e.way;
  if (bearing == null || item.stale) return const [];
  return [pointAhead(e.at, bearing, -TripTrack.before), pointAhead(e.at, bearing, TripTrack.after)];
}

/// Where arrowheads stand on [way], [apart] metres from each other, the last one ([tip])
/// at its end, each with the direction driven there.
List<({LatLng at, double bearing, bool tip})> wayArrows(List<LatLng> way, double apart) {
  if (way.length < 2) return const [];
  final arrows = <({LatLng at, double bearing, bool tip})>[];
  var toNext = apart / 2, rest = cumulativeDistances(way).last, bearing = 0.0;
  for (var i = 1; i < way.length; i++) {
    final from = way[i - 1], length = distanceMeters(from, way[i]);
    if (length == 0) continue;
    bearing = bearingDegrees(from, way[i]);
    var on = toNext;
    // None so close before the tip that the two would touch.
    while (on <= length && rest - on > apart / 2) {
      arrows.add((at: pointAhead(from, bearing, on), bearing: bearing, tip: false));
      on += apart;
    }
    toNext = on - length;
    rest -= length;
  }
  return [...arrows, (at: way.last, bearing: bearing, tip: true)];
}
