import 'dart:convert';

import 'package:latlong2/latlong.dart';

import 'geo_math.dart';
import 'road_class.dart';

/// One stretch on which the driver had set an own speed limit: the value, the
/// road class, where and when it was set and where and when it ended. A
/// position is null if no fix was known at that moment.
class OwnTrail {
  /// The tapped sign (0 is lifting) and the limit in km/h (-1 is no limit).
  final int sign;
  final int kmh;
  final RoadClass roadClass;
  final LatLng? from;
  final LatLng? to;
  final DateTime startedAt;
  final DateTime endedAt;

  const OwnTrail({
    required this.sign,
    required this.kmh,
    required this.roadClass,
    required this.from,
    required this.to,
    required this.startedAt,
    required this.endedAt,
  });

  String encode() => jsonEncode({
        'sign': sign,
        'kmh': kmh,
        'road': roadClass.name,
        'from': _point(from),
        'to': _point(to),
        'start': startedAt.millisecondsSinceEpoch,
        'end': endedAt.millisecondsSinceEpoch,
      });

  /// Reads a saved stretch; null if it is broken.
  static OwnTrail? decode(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return OwnTrail(
        sign: j['sign'] as int,
        kmh: j['kmh'] as int,
        roadClass: RoadClass.values.byName(j['road'] as String),
        from: _read(j['from']),
        to: _read(j['to']),
        startedAt: DateTime.fromMillisecondsSinceEpoch(j['start'] as int),
        endedAt: DateTime.fromMillisecondsSinceEpoch(j['end'] as int),
      );
    } catch (_) {
      return null;
    }
  }

  static List<double>? _point(LatLng? p) => p == null ? null : [p.latitude, p.longitude];

  static LatLng? _read(Object? v) =>
      v is List ? LatLng((v[0] as num).toDouble(), (v[1] as num).toDouble()) : null;
}

/// Two stretches count as the same if both ends are within 30 m.
bool sameStretch(OwnTrail a, OwnTrail b) {
  bool near(LatLng? p, LatLng? q) => p != null && q != null && distanceMeters(p, q) <= 30;
  return near(a.from, b.from) && near(a.to, b.to);
}
