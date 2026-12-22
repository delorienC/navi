import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'game/sign_kind.dart';

/// What "minus ... Meter" has just put behind the car, for the board on the
/// screen: signs ([kinds]) or a limit ([kmh]) or the town.
class PlacedEntry {
  /// Counts up, so the same entry twice is shown twice.
  final int id;
  final String name;
  final LatLng at;

  /// The metres the driver said.
  final int meters;
  final List<SignKind> kinds;
  final int? kmh;

  const PlacedEntry(this.id, this.name, this.at, this.meters, {this.kinds = const [], this.kmh});

  /// How far behind the car it lies now.
  double behind(LatLng me) => distanceMeters(me, at);
}
