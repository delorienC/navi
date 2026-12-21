import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/overpass_service.dart';
import '../services/route_speed_limits.dart';
import '../services/speed_limit.dart';

/// Is the own speed above the limit? A margin of 3 km/h switches it on and
/// only 1 km/h above the limit switches it off again, so it does not flicker.
bool isOverLimit({required double kmh, required int limit, required bool wasOver}) =>
    wasOver ? kmh > limit + 1 : kmh > limit + 3;

/// The speed limit of the road, for the display while driving by car.
class SpeedWatch {
  final OverpassService _service;
  RouteSpeedLimits? _limits;
  SpeedLimit _limit = SpeedLimit.unknown;
  bool _over = false;

  SpeedWatch(this._service);

  /// Limit in km/h to show, null shows nothing (unknown, none, conditional).
  int? get shownLimit => _limit.kind == SpeedLimitKind.value && _limit.showable ? _limit.kmh : null;

  bool get over => _over;

  /// Starts loading for [route]; limits of OpenStreetMap only fit cars.
  void start(RouteResult route) {
    stop();
    if (route.mode != TravelMode.car) return;
    final limits = RouteSpeedLimits(route.points, service: _service);
    _limits = limits;
    unawaited(limits.load());
  }

  /// [heading] must be null when standing still.
  void update(LatLng position, double? heading, double speedMs) {
    final limits = _limits;
    if (limits == null) return;
    _limit = limits.update(position, heading);
    final shown = shownLimit;
    _over = shown != null && isOverLimit(kmh: speedMs * 3.6, limit: shown, wasOver: _over);
  }

  void stop() {
    _limits?.cancel();
    _limits = null;
    _limit = SpeedLimit.unknown;
    _over = false;
  }
}
