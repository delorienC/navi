import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'sun.dart';

const _rad = math.pi / 180;

/// The time that decides whether it is light enough to see something. A test
/// sets it: else it would depend on the hour it runs at.
DateTime Function() lightClock = DateTime.now;

/// Where the moon stands at [time] seen from [at]: [height] above the horizon
/// in degrees, and how much of it is [lit], 0 to 1. Calculated, without a
/// network; exact to about a degree (short series of the Astronomical Almanac).
({double height, double lit}) moonAt(DateTime time, LatLng at) {
  final d = time.toUtc().difference(DateTime.utc(2000, 1, 1, 12)).inMilliseconds / 86400000, t = d / 36525;
  double wave(double size, double start, double speed) => size * math.sin((start + speed * t) * _rad);
  final longitude =
      (218.32 +
          481267.881 * t +
          wave(6.29, 135.0, 477198.87) +
          wave(-1.27, 259.3, -413335.36) +
          wave(0.66, 235.7, 890534.22) +
          wave(0.21, 269.9, 954397.74) +
          wave(-0.19, 357.5, 35999.05) +
          wave(-0.11, 186.5, 966404.03)) *
      _rad;
  final latitude =
      (wave(5.13, 93.3, 483202.02) +
          wave(0.28, 228.2, 960400.89) +
          wave(-0.28, 318.3, 6003.15) +
          wave(-0.17, 217.6, -407332.21)) *
      _rad;
  final e = (23.439 - 0.00000036 * d) * _rad;
  final declination = math.asin(
    math.sin(latitude) * math.cos(e) + math.cos(latitude) * math.sin(e) * math.sin(longitude),
  );
  final ascension = math.atan2(
    math.sin(longitude) * math.cos(e) - math.tan(latitude) * math.sin(e),
    math.cos(longitude),
  );
  final hour = (280.46061837 + 360.98564736629 * d + at.longitude) * _rad - ascension;
  final lat = at.latitude * _rad;
  final height = math.asin(
    math.sin(lat) * math.sin(declination) + math.cos(lat) * math.cos(declination) * math.cos(hour),
  );
  final g = (357.529 + 0.98560028 * d) * _rad;
  final sun = (280.459 + 0.98564736 * d + 1.915 * math.sin(g) + 0.020 * math.sin(2 * g)) * _rad;
  return (height: height / _rad, lit: (1 - math.cos(latitude) * math.cos(longitude - sun)) / 2);
}

/// Bright moonlight: at least three quarters full and well above the hills.
/// Clouds are not known.
bool isMoonlit(DateTime time, LatLng at) {
  final moon = moonAt(time, at);
  return moon.lit >= 0.75 && moon.height >= 15;
}

/// Whether the land beside the road can be seen, by day or by the moon.
bool canSee(DateTime time, LatLng at) => isLight(time, at) || isMoonlit(time, at);
