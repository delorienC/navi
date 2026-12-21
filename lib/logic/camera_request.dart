import 'package:latlong2/latlong.dart';

/// What the map camera should do; the screen carries it out.
enum CameraAction { follow, jumpToMe, showPlace, fitRoute, north }

class CameraRequest {
  final CameraAction action;
  final LatLng? point;

  const CameraRequest(this.action, [this.point]);
}
