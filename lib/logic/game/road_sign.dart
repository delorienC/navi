import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../../services/geo_math.dart';
import 'sign_kind.dart';

/// A sign the driver reported: what, where and in which direction of travel.
/// Signs stay on the phone.
class RoadSign {
  final int id;
  final SignKind kind;
  final LatLng at;

  /// Direction of travel in degrees, null if unknown.
  final double? bearing;

  const RoadSign({required this.id, required this.kind, required this.at, this.bearing});

  RoadSign movedTo(LatLng to) => RoadSign(id: id, kind: kind, at: to, bearing: bearing);

  /// True if [a] and [b] point the same way, or one direction is unknown.
  static bool sameWay(double? a, double? b, {double within = 60}) =>
      a == null || b == null || ((a - b + 540) % 360 - 180).abs() <= within;

  /// The same sign seen again: close by, same direction.
  bool isAt(LatLng pos, double? heading, {required double within}) =>
      distanceMeters(at, pos) <= within && sameWay(bearing, heading);

  String encode() => jsonEncode({
        'id': id,
        'kind': kind.name,
        'lat': at.latitude,
        'lon': at.longitude,
        'bearing': ?bearing,
      });

  /// Null for a broken entry or a kind this version does not know.
  static RoadSign? decode(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final kind = SignKind.values.asNameMap()[m['kind']];
      if (kind == null) return null;
      return RoadSign(
        id: m['id'] as int,
        kind: kind,
        at: LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()),
        bearing: (m['bearing'] as num?)?.toDouble(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// The signs of one place as the column next to the speed shows them:
/// [signs] with the traffic light first, [meters] away, [behind] once passed.
typedef SignSpot = ({List<RoadSign> signs, double meters, bool behind});
