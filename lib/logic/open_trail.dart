import 'package:latlong2/latlong.dart';

import '../services/own_trail.dart';
import '../services/road_class.dart';

/// A stretch with an own limit that has begun and not ended yet.
class OpenTrail {
  final int sign;
  final int kmh;
  final RoadClass roadClass;
  final LatLng? from;
  final DateTime startedAt;
  final path = <LatLng>[];

  OpenTrail(this.sign, this.kmh, this.roadClass, this.from, this.startedAt);

  void record(LatLng at) => addPathPoint(path, at);
}
