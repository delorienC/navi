import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';

/// Drives along a route at a fixed speed, to try the app without driving.
class Simulation {
  final RouteResult route;
  final void Function(LatLng position, double? heading, double speed) onPosition;
  final Duration tick;

  Timer? _timer;
  double _along = 0;

  Simulation(this.route,
      {required this.onPosition, this.tick = const Duration(milliseconds: 500)});

  double get speed => switch (route.mode) {
        TravelMode.car || TravelMode.motorbike => 14.0, // about 50 km/h
        TravelMode.bike => 5.0,
        TravelMode.foot => 1.5,
      };

  void start() {
    _timer?.cancel();
    _along = 0;
    _timer = Timer.periodic(tick, (_) => _step());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _step() {
    final seconds = tick.inMilliseconds / 1000;
    _along = math.min(route.lineLength, _along + speed * seconds);
    final here = pointAlong(route.points, route.cumulative, _along);
    final ahead =
        pointAlong(route.points, route.cumulative, math.min(route.lineLength, _along + 10));
    onPosition(here, here == ahead ? null : bearingDegrees(here, ahead), speed);
    if (_along >= route.lineLength) stop();
  }
}
