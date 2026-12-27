import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/own_trail.dart';
import 'time_window.dart';

/// Two limits of the same value closer than this (m) count as one mark.
const markSameSpot = 30.0;

/// An own speed limit shown as a sign on the map, at the start of its stretch.
/// [kmh] is -1 for a lifted limit; [current] is true for the one in force now.
class OwnMark {
  final LatLng at;
  final int kmh;
  final bool current;

  /// The hours in which the limit holds; null: at all times.
  final TimeWindow? window;

  /// The direction in which it was driven, null if unknown.
  final double? bearing;

  const OwnMark(this.at, this.kmh, {this.current = false, this.window, this.bearing});
}

/// The marks for the saved [trails] and the limit in force now, if it began at
/// [currentFrom]. Stretches without a start are left out; the same limit at
/// the same place shows once, the one in force winning.
List<OwnMark> ownMarks(List<OwnTrail> trails, {LatLng? currentFrom, int? currentKmh, TimeWindow? currentWindow}) {
  final marks = <OwnMark>[];
  if (currentFrom != null && currentKmh != null) {
    marks.add(OwnMark(currentFrom, currentKmh, current: true, window: currentWindow));
  }
  for (final t in trails.reversed) {
    final from = t.from;
    if (from == null) continue;
    final twin = marks.any((m) => m.kmh == t.kmh && distanceMeters(m.at, from) <= markSameSpot);
    if (!twin) marks.add(OwnMark(from, t.kmh, window: t.window, bearing: _bearing(t)));
  }
  return marks;
}

double? _bearing(OwnTrail t) {
  for (final p in [...t.path, ?t.to]) {
    if (distanceMeters(t.from!, p) >= 20) return bearingDegrees(t.from!, p);
  }
  return null;
}
