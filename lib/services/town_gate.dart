import 'dart:convert';

import 'package:latlong2/latlong.dart';

import 'geo_math.dart';

/// A town border the driver marked with "Ortschaft" or "Ortschaft Ende": the
/// place and the direction INTO the town (bearing in degrees). Driving that
/// way through the place begins the town, the other way ends it.
class TownGate {
  /// A new border closer than this (m) to an old one on the same road
  /// replaces it.
  static const sameSpot = 50.0;

  /// Roads this close in direction (degrees, any way round) count as one road.
  static const sameAxis = 45.0;

  final LatLng at;
  final double inward;

  const TownGate(this.at, this.inward);

  /// Does the car heading [heading] go into the town? Unknown counts as yes.
  bool entering(double? heading) => heading == null || angleBetween(heading, inward) <= 90;

  /// The same road at the same place: the newer border replaces this one.
  bool sameAs(TownGate other) {
    if (distanceMeters(at, other.at) > sameSpot) return false;
    final d = angleBetween(inward, other.inward);
    return d <= sameAxis || d >= 180 - sameAxis;
  }

  String get key => '${at.latitude.toStringAsFixed(5)},${at.longitude.toStringAsFixed(5)}';

  String encode() => jsonEncode({'lat': at.latitude, 'lon': at.longitude, 'in': inward});

  static TownGate? decode(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return TownGate(
        LatLng((j['lat'] as num).toDouble(), (j['lon'] as num).toDouble()),
        (j['in'] as num).toDouble() % 360,
      );
    } catch (_) {
      // a broken saved entry is left out
      return null;
    }
  }
}

/// [gates] with [gate] added; an old border of the same road at the same
/// place goes. At most [max] are kept, the newest last.
List<TownGate> withGate(List<TownGate> gates, TownGate gate, {int max = 500}) {
  final kept = [
    for (final g in gates)
      if (!g.sameAs(gate)) g,
    gate,
  ];
  return kept.length > max ? kept.sublist(kept.length - max) : kept;
}
