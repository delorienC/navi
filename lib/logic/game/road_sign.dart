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

  /// How far the sign holds from its place on, in metres ("Wild 1,2 km").
  final int? length;

  /// What it tells of begins so far (m) behind it, as the driver added; null: unknown.
  final int? begins;

  const RoadSign({required this.id, required this.kind, required this.at, this.bearing, this.length, this.begins});

  RoadSign movedTo(LatLng to, [double? heading]) =>
      RoadSign(id: id, kind: kind, at: to, bearing: heading ?? bearing, length: length, begins: begins);

  RoadSign lasting(int meters) => withPlate(length: meters, begins: begins);

  /// The same with what the plate below it says.
  RoadSign withPlate({int? length, int? begins}) =>
      RoadSign(id: id, kind: kind, at: at, bearing: bearing, length: length, begins: begins);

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
    'length': ?length,
    'begins': ?begins,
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
        length: m['length'] as int?,
        begins: m['begins'] as int?,
      );
    } catch (_) {
      // a broken saved entry is left out
      return null;
    }
  }
}

/// The signs of one place as the column next to the speed shows them:
/// [signs] with the traffic light first, [meters] away, [behind] once passed.
/// [left] is set while a sign with a length holds: the metres still to go.
typedef SignSpot = ({List<RoadSign> signs, double meters, bool behind, double? left});
