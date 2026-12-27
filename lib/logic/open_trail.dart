import 'package:latlong2/latlong.dart';

import '../services/own_trail.dart';
import 'time_window.dart';
import '../services/road_class.dart';

/// A stretch with an own limit that has begun and not ended yet.
class OpenTrail {
  final int sign;
  final int kmh;
  final RoadClass roadClass;
  LatLng? from; // moved on the check page
  final DateTime startedAt;
  final path = <LatLng>[];
  TimeWindow? window;
  int? length;
  bool exit = false; // set on an exit, for the exit only

  OpenTrail(this.sign, this.kmh, this.roadClass, this.from, this.startedAt, [this.window]);

  void record(LatLng at) => addPathPoint(path, at);
}
