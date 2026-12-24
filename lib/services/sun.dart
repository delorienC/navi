import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const _rad = math.pi / 180;

/// Where the sun stands at [time] seen from [at]: [height] above the horizon
/// and [azimuth] from north, in degrees. Calculated, without a network; exact
/// to about a tenth of a degree.
({double height, double azimuth}) sunAt(DateTime time, LatLng at) {
  final d = time.toUtc().difference(DateTime.utc(2000, 1, 1, 12)).inMilliseconds / 86400000;
  final g = (357.529 + 0.98560028 * d) * _rad;
  final l = (280.459 + 0.98564736 * d + 1.915 * math.sin(g) + 0.020 * math.sin(2 * g)) * _rad;
  final e = (23.439 - 0.00000036 * d) * _rad;
  final declination = math.asin(math.sin(e) * math.sin(l));
  final ascension = math.atan2(math.cos(e) * math.sin(l), math.cos(l));
  final sidereal = (280.46061837 + 360.98564736629 * d + at.longitude) * _rad;
  final hour = sidereal - ascension, lat = at.latitude * _rad;
  final height = math.asin(
      math.sin(lat) * math.sin(declination) + math.cos(lat) * math.cos(declination) * math.cos(hour));
  final azimuth = math.atan2(
      -math.sin(hour), math.tan(declination) * math.cos(lat) - math.sin(lat) * math.cos(hour));
  return (height: height / _rad, azimuth: (azimuth / _rad + 360) % 360);
}

/// The sun's upper edge touches the horizon at this height of its middle.
const sunEdge = -0.833;

/// Light enough to see the land: half an hour or so beyond sunset.
bool isLight(DateTime time, LatLng at) => sunAt(time, at).height > -4;

/// The next sunrise or sunset at [at] between [from] and [until]; null if none.
({bool rise, DateTime at})? nextSun(DateTime from, DateTime until, LatLng at) {
  const step = Duration(minutes: 5);
  bool up(DateTime t) => sunAt(t, at).height > sunEdge;
  var a = from;
  while (a.isBefore(until)) {
    var b = a.add(step);
    if (up(a) != up(b)) {
      final rise = up(b);
      while (b.difference(a).inSeconds > 5) {
        final middle = a.add(b.difference(a) ~/ 2);
        up(middle) == rise ? b = middle : a = middle;
      }
      return b.isAfter(until) ? null : (rise: rise, at: b);
    }
    a = b;
  }
  return null;
}
