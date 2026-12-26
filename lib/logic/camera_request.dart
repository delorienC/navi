import 'package:latlong2/latlong.dart';

/// What the map camera should do; the screen carries it out.
enum CameraAction { follow, jumpToMe, showPlace, fitRoute, fitPlaces, north }

class CameraRequest {
  final CameraAction action;
  final LatLng? point;

  /// All to be seen at once ([CameraAction.fitPlaces]).
  final List<LatLng> places;

  const CameraRequest(this.action, [this.point, this.places = const []]);
}
