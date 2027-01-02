import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'trip_item.dart';
import 'trip_moves.dart';

/// The way the car drove past [item], to draw it. Empty for an entry without one: a line
/// in its direction would show a way nobody drove.
List<LatLng> drivenWay(TripItem item) => item.entry.way.length > 1 ? item.entry.way : const [];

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
