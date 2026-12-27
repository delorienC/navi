import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';

/// Where the car is shown: place, direction (degrees) and zoom of the map.
typedef CarPose = ({LatLng at, double bearing, double zoom});

/// The GPS says once a second where the car is. Between two fixes this carries
/// the car on at its speed, along the route or straight on, and lets what the
/// next fix corrects fade away, so the map glides instead of jumping.
class CarGlide {
  /// So long a fix is carried on (s); then the car waits for the next one.
  static const carry = 1.5;

  /// How fast a correction fades (s): place and direction, zoom.
  static const _fade = 0.35, _zoomFade = 0.6;

  /// A correction bigger than this (m) is a jump, not a drive.
  static const _jump = 80.0;

  LatLng? _at;
  double _bearing = 0, _speed = 0, _zoom = 0, _along = 0;
  RouteResult? _route;
  Duration _since = Duration.zero;

  // What the shown pose was off when the last fix came.
  double _offLat = 0, _offLon = 0, _offBearing = 0, _offZoom = 0;

  bool get hasFix => _at != null;
  void clear() => _at = null;

  /// A new fix at [now]. On a route the car is at [along] metres of it.
  void fix(
    Duration now,
    LatLng at, {
    required double bearing,
    required double speed,
    required double zoom,
    RouteResult? route,
    double along = 0,
    bool jump = false,
  }) {
    final shown = pose(now);
    _at = at;
    _bearing = bearing;
    _speed = speed < 0.5 ? 0 : speed;
    _zoom = zoom;
    _route = route;
    _along = along;
    _since = now;
    if (shown == null || jump || distanceMeters(shown.at, at) > _jump) {
      _offLat = _offLon = _offBearing = _offZoom = 0;
      return;
    }
    _offLat = shown.at.latitude - at.latitude;
    _offLon = shown.at.longitude - at.longitude;
    _offBearing = (shown.bearing - bearing + 540) % 360 - 180;
    _offZoom = shown.zoom - zoom;
  }

  /// The pose at [now]; null before the first fix.
  CarPose? pose(Duration now) {
    final at = _at;
    if (at == null) return null;
    final dt = _seconds(now);
    final ahead = _speed * math.min(dt, carry);
    final route = _route;
    final LatLng p;
    if (ahead == 0) {
      p = at;
    } else if (route != null) {
      p = pointAlong(route.points, route.cumulative, _along + ahead);
    } else {
      final b = _bearing * math.pi / 180;
      p = LatLng(
        at.latitude + ahead * math.cos(b) / 111195,
        at.longitude + ahead * math.sin(b) / (111195 * math.cos(at.latitude * math.pi / 180)),
      );
    }
    final left = math.exp(-dt / _fade);
    return (
      at: LatLng(p.latitude + _offLat * left, p.longitude + _offLon * left),
      bearing: (_bearing + _offBearing * left + 360) % 360,
      zoom: _zoom + _offZoom * math.exp(-dt / _zoomFade),
    );
  }

  /// Nothing moves any more until the next fix.
  bool still(Duration now) => _at == null || _seconds(now) > (_speed == 0 && _settled ? 0 : 2.5);

  bool get _settled => _offLat == 0 && _offLon == 0 && _offBearing == 0 && _offZoom == 0;

  double _seconds(Duration now) => (now - _since).inMicroseconds / 1e6;
}
